import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/features/profile/application/user_avatar_presets.dart';

/// 头像与云端的同步状态。
enum UserAvatarSyncState {
  /// 未登录或使用默认随机头像（仅本机）。
  localOnly,

  /// 已与云端保持一致。
  synced,

  /// 正在上传或从云端拉取头像。
  syncing,

  /// 本地已更新，尚未收到云端确认。
  pendingUpload,

  /// 最近一次上传/拉取失败。
  error,
}

/// 当前用户头像展示与同步状态快照。
@immutable
class UserAvatarState {
  const UserAvatarState({
    required this.presetId,
    this.isExplicitPreset = false,
    this.customHash,
    this.customBytes,
    this.busy = false,
    this.syncState = UserAvatarSyncState.localOnly,
    this.errorMessage,
  });

  /// 当前生效或兜底的内置头像 ID（始终非空，确保头像不会空白）。
  final String presetId;

  /// 是否为用户显式选择过的内置头像（false 表示系统随机分配的默认头像）。
  final bool isExplicitPreset;

  /// 自定义头像内容的 SHA-256 摘要。
  final String? customHash;

  /// 自定义头像图片字节（内存中可直接渲染，避免闪烁）。
  final Uint8List? customBytes;

  /// 是否正在上传或下载。
  final bool busy;

  /// 云同步状态。
  final UserAvatarSyncState syncState;

  /// 最近一次操作失败的可展示中文文案。
  final String? errorMessage;

  bool get isCustom => customBytes != null && customHash != null;

  UserAvatarPreset get resolvedPreset =>
      findUserAvatarPreset(presetId) ?? kBuiltInUserAvatars.first;

  UserAvatarState copyWith({
    String? presetId,
    bool? isExplicitPreset,
    String? customHash,
    bool clearCustom = false,
    Uint8List? customBytes,
    bool? busy,
    UserAvatarSyncState? syncState,
    String? errorMessage,
    bool clearError = false,
  }) => UserAvatarState(
    presetId: presetId ?? this.presetId,
    isExplicitPreset: isExplicitPreset ?? this.isExplicitPreset,
    customHash: clearCustom ? null : (customHash ?? this.customHash),
    customBytes: clearCustom ? null : (customBytes ?? this.customBytes),
    busy: busy ?? this.busy,
    syncState: syncState ?? this.syncState,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

/// 全局用户头像状态 provider：管理随机默认头像、内置头像切换、自定义图片上传、
/// 本地磁盘缓存及跨设备云端同步。
final userAvatarProvider =
    NotifierProvider<UserAvatarNotifier, UserAvatarState>(
      UserAvatarNotifier.new,
    );

class UserAvatarNotifier extends Notifier<UserAvatarState> {
  static const _bucket = 'user-avatar';
  static const _guestKey = 'guest';
  static const _guestDefaultKey = 'guest-default';
  static const _maxRawInputBytes = 16 * 1024 * 1024;
  static const _maxUploadBytes = 4 * 1024 * 1024;
  static const _targetDimension = 512;

  late final CloudRepository _cloud;
  bool _disposed = false;
  String? _lastPartition;
  late int _lastGeneration;
  String? _lastRemoteSignature;
  ServiceCall? _accountCall;
  int _opToken = 0;

  @override
  UserAvatarState build() {
    _cloud = ref.read(cloudRepositoryProvider);
    _cloud.addListener(_onCloudChanged);
    ref.onDispose(() {
      _disposed = true;
      _accountCall?.cancel();
      _cloud.removeListener(_onCloudChanged);
    });
    _lastPartition = _cloud.partition;
    _lastGeneration = _cloud.generation;
    _lastRemoteSignature = _remoteAvatarSignature();
    final initial = _initialSyncState();
    unawaited(_hydrate(refreshRemote: _cloud.loggedIn));
    return initial;
  }

  UserAvatarState _initialSyncState() {
    if (_cloud.loggedIn) {
      final remote = _readRemoteAvatar();
      final fallback = _defaultPresetForCurrentUser().id;
      if (remote != null &&
          remote.kind == 'preset' &&
          remote.presetId != null) {
        return UserAvatarState(
          presetId: findUserAvatarPreset(remote.presetId)?.id ?? fallback,
          isExplicitPreset: true,
          syncState: UserAvatarSyncState.synced,
        );
      }
      if (remote != null && remote.kind == 'custom' && remote.hash != null) {
        return UserAvatarState(
          presetId: fallback,
          customHash: remote.hash,
          syncState: UserAvatarSyncState.syncing,
        );
      }
      return UserAvatarState(
        presetId: fallback,
        syncState: UserAvatarSyncState.localOnly,
      );
    }
    return UserAvatarState(
      presetId: kBuiltInUserAvatars.first.id,
      syncState: UserAvatarSyncState.localOnly,
    );
  }

  void _onCloudChanged() {
    if (_disposed) return;
    final currentPartition = _cloud.partition;
    final generation = _cloud.generation;
    final accountChanged =
        currentPartition != _lastPartition || generation != _lastGeneration;
    final signature = _remoteAvatarSignature();
    // 头像请求完成前仓库会发出账号通知。由在途操作处理回执及待上传标记。
    if (!accountChanged &&
        (_accountCall != null || signature == _lastRemoteSignature)) {
      return;
    }
    _lastPartition = currentPartition;
    _lastGeneration = generation;
    _lastRemoteSignature = signature;
    unawaited(_hydrate(refreshRemote: accountChanged && _cloud.loggedIn));
  }

  int _beginOperation() {
    // 避免迟到的账号请求覆盖刚更新的头像。
    _accountCall?.cancel();
    _accountCall = null;
    return ++_opToken;
  }

  ServiceCall _startAccountCall(Duration timeout) {
    final call = ServiceCall(timeout: timeout);
    _accountCall = call;
    return call;
  }

  void _finishAccountCall(ServiceCall call) {
    if (identical(_accountCall, call)) _accountCall = null;
    call.finish();
  }

  String _storeKey() => _cloud.partition ?? _guestKey;

  UserAvatarPreset _defaultPresetForCurrentUser() {
    final uid = _cloud.account?['id'];
    if (uid is String && uid.isNotEmpty) {
      return stableDefaultAvatarPreset(uid);
    }
    final email = _cloud.account?['email'];
    if (email is String && email.isNotEmpty) {
      return stableDefaultAvatarPreset(email);
    }
    return kBuiltInUserAvatars.first;
  }

  String? _remoteAvatarSignature() {
    final remote = _readRemoteAvatar();
    if (remote == null) return null;
    return '${remote.kind}:${remote.presetId ?? ''}:${remote.hash ?? ''}:${remote.updatedAt}';
  }

  _RemoteAvatarMeta? _readRemoteAvatar() =>
      _RemoteAvatarMeta.fromJson(_cloud.account?['avatar']);

  int _nextAvatarUpdatedAt() => math.max(
    DateTime.now().millisecondsSinceEpoch,
    (_readRemoteAvatar()?.updatedAt ?? 0) + 1,
  );

  Future<String> _resolveGuestDefaultPreset() async {
    try {
      final saved = await _cloud.store.get(_bucket, _guestDefaultKey);
      final savedId = saved?['presetId'] as String?;
      if (findUserAvatarPreset(savedId) != null) {
        return savedId!;
      }
      final picked = randomUserAvatarPreset();
      await _cloud.store.put(_bucket, _guestDefaultKey, {
        'presetId': picked.id,
      });
      return picked.id;
    } catch (_) {
      return randomUserAvatarPreset().id;
    }
  }

  /// 初始化或账号切换后恢复本地缓存并与云端对账。
  Future<void> _hydrate({required bool refreshRemote}) async {
    final token = _beginOperation();
    try {
      await _cloud.ready;
    } catch (_) {
      // 忽略启动未就绪异常，继续使用本地状态。
    }
    if (_disposed || token != _opToken) return;

    final key = _storeKey();
    final fallbackPreset = _cloud.loggedIn
        ? _defaultPresetForCurrentUser().id
        : await _resolveGuestDefaultPreset();
    if (_disposed || token != _opToken) return;

    Map<String, dynamic>? localRecord;
    try {
      localRecord = await _cloud.store.get(_bucket, key);
    } catch (_) {
      localRecord = null;
    }
    if (_disposed || token != _opToken) return;

    // 1. 先按本地记录快速渲染，避免白屏或闪烁。
    await _applyLocalRecord(
      localRecord,
      fallbackPreset: fallbackPreset,
      token: token,
    );
    if (_disposed || token != _opToken) return;

    // 2. 未登录直接结束（保留本地头像与随机默认头像）。
    if (!_cloud.loggedIn) return;

    final pending = localRecord?['pendingUpload'] == true ? localRecord : null;
    if (pending == null) {
      await _reconcileRemoteAvatar(
        _readRemoteAvatar(),
        fallbackPreset: fallbackPreset,
        token: token,
      );
      if (!refreshRemote || _disposed || token != _opToken) return;
    }

    // 重试前读最新的账号快照。旧服务端也能避免已知的旧头像覆盖云端。
    if (refreshRemote) {
      if (pending != null) _markSyncing();
      final call = _startAccountCall(const Duration(seconds: 12));
      try {
        await _cloud.fetchAccount(call);
        if (_disposed || token != _opToken) return;
        _lastRemoteSignature = _remoteAvatarSignature();
      } catch (error) {
        if (pending != null && !_disposed && token == _opToken) {
          _markUploadPending(error);
        }
        return;
      } finally {
        _finishAccountCall(call);
      }
    }

    final remote = _readRemoteAvatar();
    if (pending != null &&
        (remote == null ||
            remote.updatedAt == 0 ||
            remote.updatedAt < _avatarUpdatedAt(pending['updatedAt']))) {
      await _pushPendingLocalRecord(pending, token: token);
      return;
    }
    await _reconcileRemoteAvatar(
      remote,
      fallbackPreset: fallbackPreset,
      token: token,
    );
  }

  Future<void> _applyLocalRecord(
    Map<String, dynamic>? record, {
    required String fallbackPreset,
    required int token,
  }) async {
    if (record == null) {
      state = UserAvatarState(
        presetId: fallbackPreset,
        syncState: UserAvatarSyncState.localOnly,
      );
      return;
    }
    final kind = record['kind'] as String? ?? 'none';
    final pending = record['pendingUpload'] == true;
    final syncState = !_cloud.loggedIn
        ? UserAvatarSyncState.localOnly
        : pending
        ? UserAvatarSyncState.pendingUpload
        : UserAvatarSyncState.synced;

    if (kind == 'preset') {
      final id = record['presetId'] as String?;
      final valid = findUserAvatarPreset(id)?.id ?? fallbackPreset;
      state = UserAvatarState(
        presetId: valid,
        isExplicitPreset: true,
        syncState: syncState,
      );
      return;
    }

    if (kind == 'custom') {
      final hash = record['hash'] as String?;
      if (hash != null && hash.isNotEmpty) {
        final cached = await _readCachedAvatarBytes(hash);
        if (_disposed || token != _opToken) return;
        if (cached != null) {
          state = UserAvatarState(
            presetId: fallbackPreset,
            customHash: hash,
            customBytes: cached,
            syncState: syncState,
          );
          return;
        }
      }
    }

    state = UserAvatarState(
      presetId: fallbackPreset,
      syncState: UserAvatarSyncState.localOnly,
    );
  }

  Future<void> _reconcileRemoteAvatar(
    _RemoteAvatarMeta? remote, {
    required String fallbackPreset,
    required int token,
  }) async {
    if (remote == null || (remote.kind == 'none' && remote.updatedAt == 0)) {
      if (!state.isExplicitPreset && !state.isCustom) {
        state = state.copyWith(
          presetId: fallbackPreset,
          syncState: UserAvatarSyncState.localOnly,
          clearError: true,
        );
      }
      return;
    }

    if (remote.kind == 'none') {
      // 显式清空也有修改时间，旧的离线选择不能将其恢复。
      await _saveLocalRecord({
        'kind': 'none',
        'updatedAt': remote.updatedAt,
        'pendingUpload': false,
      });
      if (_disposed || token != _opToken) return;
      state = UserAvatarState(presetId: fallbackPreset);
      return;
    }

    if (remote.kind == 'preset') {
      final validId =
          findUserAvatarPreset(remote.presetId)?.id ?? fallbackPreset;
      await _saveLocalRecord({
        'kind': 'preset',
        'presetId': validId,
        'updatedAt': remote.updatedAt,
        'pendingUpload': false,
      });
      if (_disposed || token != _opToken) return;
      state = UserAvatarState(
        presetId: validId,
        isExplicitPreset: true,
        syncState: UserAvatarSyncState.synced,
      );
      return;
    }

    final hash = remote.hash;
    if (hash == null) return;
    // 云端版本已确定，即使图片暂时下载失败也不再重传旧头像。
    await _saveLocalRecord({
      'kind': 'custom',
      'hash': hash,
      'updatedAt': remote.updatedAt,
      'pendingUpload': false,
    });
    if (_disposed || token != _opToken) return;

    final inMemory = state.customHash == hash ? state.customBytes : null;
    var bytes = inMemory ?? await _readCachedAvatarBytes(hash);
    if (_disposed || token != _opToken) return;

    if (bytes == null) {
      // 换手机后本地没有缓存：自动从云端下载自定义头像并落盘缓存。
      _markSyncing();
      final call = ServiceCall(timeout: const Duration(seconds: 20));
      try {
        final downloaded = await _cloud.downloadCustomAvatar(call);
        if (_disposed || token != _opToken) return;
        // 账号可能在读取元数据和图片之间又修改了头像。
        if (sha256.convert(downloaded).toString() != hash) {
          throw const ServiceFailure('INVALID_RESPONSE');
        }
        await _writeCachedAvatarBytes(hash, downloaded);
        bytes = downloaded;
      } catch (_) {
        if (_disposed || token != _opToken) return;
        state = state.copyWith(
          busy: false,
          syncState: UserAvatarSyncState.error,
          errorMessage: '云端头像下载失败，稍后可重试',
        );
        return;
      } finally {
        call.finish();
      }
    }
    if (_disposed || token != _opToken) return;
    state = UserAvatarState(
      presetId: fallbackPreset,
      customHash: hash,
      customBytes: bytes,
      syncState: UserAvatarSyncState.synced,
    );
  }

  Future<void> _pushPendingLocalRecord(
    Map<String, dynamic> record, {
    required int token,
  }) async {
    final updatedAt = _avatarUpdatedAt(record['updatedAt']);
    switch (record) {
      case {'kind': 'preset', 'presetId': final String id}
          when findUserAvatarPreset(id) != null:
        await _syncPresetToCloud(id, updatedAt, token: token);
        return;
      case {'kind': 'custom', 'hash': final String hash}:
        final bytes = await _readCachedAvatarBytes(hash);
        if (_disposed || token != _opToken) return;
        if (bytes != null) {
          await _syncCustomBytesToCloud(bytes, updatedAt, token: token);
          return;
        }
    }
    state = state.copyWith(
      busy: false,
      syncState: UserAvatarSyncState.pendingUpload,
      errorMessage: '无法读取本机头像，请重新选择',
    );
  }

  /// 选择一个内置头像，立即生效；已登录时同步到云端。
  Future<void> selectPreset(String presetId) async {
    final preset = findUserAvatarPreset(presetId);
    if (preset == null) return;
    final token = _beginOperation();
    final updatedAt = _nextAvatarUpdatedAt();

    final loggedIn = _cloud.loggedIn;
    state = UserAvatarState(
      presetId: preset.id,
      isExplicitPreset: true,
      busy: loggedIn,
      syncState: loggedIn
          ? UserAvatarSyncState.syncing
          : UserAvatarSyncState.localOnly,
    );

    await _saveLocalRecord({
      'kind': 'preset',
      'presetId': preset.id,
      'updatedAt': updatedAt,
      'pendingUpload': loggedIn,
    });
    if (_disposed || token != _opToken || !loggedIn) return;

    await _syncPresetToCloud(preset.id, updatedAt, token: token);
  }

  /// 随机换一个与当前不同的内置头像。
  Future<void> randomizePreset() async {
    final next = randomUserAvatarPreset(
      excludeId: state.isCustom ? null : state.presetId,
    );
    await selectPreset(next.id);
  }

  /// 处理用户手动选择的图片字节：解码居中裁切为 512×512 PNG，本地缓存并同步云端。
  Future<void> uploadAvatarBytes(Uint8List rawBytes) async {
    if (rawBytes.isEmpty) {
      state = state.copyWith(errorMessage: '未读取到图片内容');
      return;
    }
    if (rawBytes.length > _maxRawInputBytes) {
      state = state.copyWith(errorMessage: '图片体积过大，请选择 16 MB 以内的图片');
      return;
    }
    final token = _beginOperation();
    final updatedAt = _nextAvatarUpdatedAt();
    state = state.copyWith(
      busy: true,
      syncState: _cloud.loggedIn
          ? UserAvatarSyncState.syncing
          : UserAvatarSyncState.localOnly,
      clearError: true,
    );

    Uint8List processed;
    try {
      processed = await _normalizeAvatarImage(rawBytes);
    } catch (_) {
      if (_disposed || token != _opToken) return;
      state = state.copyWith(
        busy: false,
        syncState: UserAvatarSyncState.error,
        errorMessage: '无法识别该图片格式，请选择 PNG、JPG 或 WebP',
      );
      return;
    }
    if (_disposed || token != _opToken) return;

    if (processed.length > _maxUploadBytes) {
      state = state.copyWith(
        busy: false,
        syncState: UserAvatarSyncState.error,
        errorMessage: '处理后的图片超过 4 MB 上限，请换一张图片',
      );
      return;
    }

    final hash = sha256.convert(processed).toString();
    await _writeCachedAvatarBytes(hash, processed);
    if (_disposed || token != _opToken) return;
    final loggedIn = _cloud.loggedIn;
    await _saveLocalRecord({
      'kind': 'custom',
      'hash': hash,
      'updatedAt': updatedAt,
      'pendingUpload': loggedIn,
    });
    if (_disposed || token != _opToken) return;

    state = state.copyWith(
      customHash: hash,
      customBytes: processed,
      isExplicitPreset: false,
      busy: loggedIn,
      syncState: loggedIn
          ? UserAvatarSyncState.syncing
          : UserAvatarSyncState.localOnly,
      clearError: true,
    );

    if (!loggedIn) return;
    await _syncCustomBytesToCloud(processed, updatedAt, token: token);
  }

  /// 重试同步（用于网络失败后的手动重试）。
  Future<void> retrySync() async {
    if (!_cloud.loggedIn || state.busy) return;
    await _hydrate(refreshRemote: true);
  }

  Future<void> _syncPresetToCloud(
    String presetId,
    int updatedAt, {
    required int token,
  }) => _syncAvatarToCloud(
    (call) => _cloud.updateAvatarPreset(presetId, call, updatedAt: updatedAt),
    timeout: const Duration(seconds: 15),
    token: token,
  );

  Future<void> _syncCustomBytesToCloud(
    Uint8List bytes,
    int updatedAt, {
    required int token,
  }) => _syncAvatarToCloud(
    (call) => _cloud.uploadCustomAvatar(
      bytes,
      'avatar.png',
      call,
      updatedAt: updatedAt,
    ),
    timeout: const Duration(seconds: 25),
    token: token,
  );

  Future<void> _syncAvatarToCloud(
    Future<Map<String, dynamic>> Function(ServiceCall) upload, {
    required Duration timeout,
    required int token,
  }) async {
    _markSyncing();
    final call = _startAccountCall(timeout);
    final _RemoteAvatarMeta winner;
    try {
      final result = await upload(call);
      if (_disposed || token != _opToken) return;
      final confirmed = _RemoteAvatarMeta.fromJson(result);
      if (confirmed == null) throw const ServiceFailure('INVALID_RESPONSE');
      _lastRemoteSignature = _remoteAvatarSignature();
      final cached = _readRemoteAvatar();
      winner = cached != null && cached.updatedAt > confirmed.updatedAt
          ? cached
          : confirmed;
    } catch (error) {
      if (!_disposed && token == _opToken) _markUploadPending(error);
      return;
    } finally {
      _finishAccountCall(call);
    }
    await _reconcileRemoteAvatar(
      winner,
      fallbackPreset: _defaultPresetForCurrentUser().id,
      token: token,
    );
  }

  void _markSyncing() {
    state = state.copyWith(
      busy: true,
      syncState: UserAvatarSyncState.syncing,
      clearError: true,
    );
  }

  void _markUploadPending(Object error) {
    state = state.copyWith(
      busy: false,
      syncState: UserAvatarSyncState.pendingUpload,
      errorMessage: _describeError(error),
    );
  }

  String _describeError(Object error) {
    if (error is ServiceFailure) {
      return switch (error.code) {
        'AVATAR_SIZE_LIMIT' => '头像超过 4 MB 上限',
        'INVALID_AVATAR_FILE' => '服务端不支持该图片格式',
        'INVALID_AVATAR_UPDATED_AT' => '头像修改时间无效，请校准设备时间后重新选择头像',
        'AUTH_EXPIRED' || 'NEEDS_LOGIN' => '登录已过期，请重新登录后同步',
        'NETWORK_UNAVAILABLE' || 'OFFLINE' || 'TIMEOUT' => '云端连接失败，头像已保存在本机',
        _ => '云同步失败（${error.code}），头像已保存在本机',
      };
    }
    return '云同步失败，头像已保存在本机';
  }

  Future<void> _saveLocalRecord(Map<String, dynamic> value) async {
    try {
      await _cloud.store.put(_bucket, _storeKey(), value);
    } catch (_) {
      // 存储异常不阻塞界面更新。
    }
  }

  Future<Directory?> _avatarCacheDir() async {
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory(p.join(support.path, 'user_avatars'));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _readCachedAvatarBytes(String hash) async {
    final dir = await _avatarCacheDir();
    if (dir == null) return null;
    final file = File(p.join(dir.path, '$hash.bin'));
    if (!await file.exists()) return null;
    try {
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCachedAvatarBytes(String hash, Uint8List bytes) async {
    final dir = await _avatarCacheDir();
    if (dir == null) return;
    try {
      final file = File(p.join(dir.path, '$hash.bin'));
      await file.writeAsBytes(bytes, flush: true);
    } catch (_) {
      // 忽略缓存写入失败。
    }
  }

  /// 将任意尺寸的图片居中裁切为正方形并缩放到 512×512 PNG。
  static Future<Uint8List> _normalizeAvatarImage(Uint8List rawBytes) async {
    final codec = await ui.instantiateImageCodec(rawBytes);
    final frame = await codec.getNextFrame();
    final source = frame.image;
    try {
      final srcW = source.width.toDouble();
      final srcH = source.height.toDouble();
      final side = srcW < srcH ? srcW : srcH;
      final srcRect = ui.Rect.fromLTWH(
        (srcW - side) / 2,
        (srcH - side) / 2,
        side,
        side,
      );
      final target = side < _targetDimension
          ? side.round().clamp(64, _targetDimension)
          : _targetDimension;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final dstRect = ui.Rect.fromLTWH(
        0,
        0,
        target.toDouble(),
        target.toDouble(),
      );
      canvas.drawImageRect(
        source,
        srcRect,
        dstRect,
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final rendered = await picture.toImage(target, target);
      try {
        final byteData = await rendered.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (byteData == null) {
          throw const FormatException('Failed to encode PNG');
        }
        return byteData.buffer.asUint8List();
      } finally {
        rendered.dispose();
        picture.dispose();
      }
    } finally {
      source.dispose();
      codec.dispose();
    }
  }
}

class _RemoteAvatarMeta {
  const _RemoteAvatarMeta({
    required this.kind,
    this.presetId,
    this.hash,
    required this.updatedAt,
  });

  final String kind;
  final String? presetId;
  final String? hash;
  final int updatedAt;

  static _RemoteAvatarMeta? fromJson(Object? value) {
    if (value is! Map) return null;
    final updatedAt = _avatarUpdatedAt(value['updatedAt']);
    return switch (value) {
      {'kind': 'preset', 'presetId': final String id} when id.isNotEmpty =>
        _RemoteAvatarMeta(kind: 'preset', presetId: id, updatedAt: updatedAt),
      {'kind': 'custom', 'hash': final String hash} when hash.isNotEmpty =>
        _RemoteAvatarMeta(kind: 'custom', hash: hash, updatedAt: updatedAt),
      {'kind': 'none'} => _RemoteAvatarMeta(kind: 'none', updatedAt: updatedAt),
      _ => null,
    };
  }
}

int _avatarUpdatedAt(Object? value) =>
    value is num && value.isFinite && value > 0 ? value.toInt() : 0;
