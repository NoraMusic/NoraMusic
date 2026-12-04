import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/data/cloud/sync_queue.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/together/application/room_hub_providers.dart';
import 'package:noramusic/features/together/application/room_session.dart';
import 'package:noramusic/features/together/application/together_notification_service.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:path_provider/path_provider.dart';

/// 一起听视图模型。真实状态来自 Go 服务端（backend/internal/server/rooms.go），
/// 点歌与播放使用真实平台歌曲的安全快照。

/// 房间歌曲视图模型：服务端曲目与 UI 展示之间的转换载体。
@immutable
class RoomTrackView {
  /// 直接指定展示字段；服务端曲目请用 [RoomTrackView.fromWire] 构造。
  const RoomTrackView(
    this.id,
    this.title,
    this.artist, {
    required this.album,
    required this.durationSeconds,
    this.assetPath,
  });

  /// 由服务端线路曲目生成视图：多艺人合并显示，时长毫秒转秒。
  factory RoomTrackView.fromWire(RoomTrack track) => RoomTrackView(
    track.key,
    track.title,
    track.artistNames.join(' / '),
    album: track.albumTitle ?? '默认专辑',
    durationSeconds: ((track.durationMs ?? 0) / 1000).round(),
  );

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationSeconds;

  /// 本地演示歌曲的封面资源；服务端曲目无本地图时为 null（显示占位）。
  final String? assetPath;

  /// 转回线路曲目发往服务端（时长秒转毫秒）。
  RoomTrack toWire() => RoomTrack(
    key: id,
    title: title,
    artistNames: [artist],
    albumTitle: album,
    durationMs: durationSeconds * 1000,
  );
}

/// 队列条目：一首已点歌曲及其点歌人。
@immutable
class RoomQueueEntry {
  /// id：播放队列用服务端 roomItemId，审批请求用 requestId。
  const RoomQueueEntry(
    this.id,
    this.track,
    this.requestedBy, {
    this.requestedByMe = false,
  });
  final String id;
  final RoomTrackView track;
  final String requestedBy;
  final bool requestedByMe;
}

/// 成员视图：昵称、角色与头像配色。
@immutable
class RoomMemberView {
  /// color 由 [memberPalette] 按 userId 哈希分配，仅用于 UI 区分成员。
  const RoomMemberView(
    this.name, {
    this.userId = '',
    required this.role,
    required this.color,
    this.online = true,
  });

  final String name;
  final String userId;

  /// 展示角色：房主 / 管理员 / 成员。
  final String role;
  final Color color;
  final bool online;
}

/// 房间聊天消息视图；[system] 为 true 时是系统提示而非成员发言。
@immutable
class RoomMessage {
  /// 本地构造的消息默认作者为「我」；服务端消息会用真实昵称重建。
  const RoomMessage(
    this.id,
    this.text, {
    this.system = false,
    this.author = '我',
    this.fromMe = false,
  });

  final String id;
  final String text;
  final bool system;
  final String author;
  final bool fromMe;
}

/// 成员头像配色表：按 userId 哈希取色，保证同一成员颜色稳定。
const List<Color> memberPalette = [
  Color(0xFF3B82F6),
  Color(0xFF22D3EE),
  Color(0xFFF59E0B),
  Color(0xFF34D399),
  Color(0xFFF472B6),
  Color(0xFF8B5CF6),
  Color(0xFFEF4444),
  Color(0xFF14B8A6),
];

/// 房间视图模型：由服务端快照 + 本地连接状态合成。
@immutable
class LiveRoom {
  /// 由 [RoomHubNotifier.buildRoomView] 从服务端快照合成，UI 侧只读。
  const LiveRoom({
    required this.id,
    required this.code,
    required this.name,
    required this.isDuo,
    required this.isOwner,
    required this.owner,
    required this.needApproval,
    required this.allowInvite,
    required this.members,
    required this.queue,
    required this.requests,
    required this.messages,
    required this.playing,
    required this.progressSeconds,
    required this.onlineCount,
    required this.durationSeconds,
    required this.connection,
    required this.roomClosed,
    required this.lastErrorCode,
    required this.canControlPlayback,
    required this.currentItemId,
  });

  final String id;

  /// 加入凭据展示：服务端 roomId 即口令（无 6 位短码）。
  final String code;
  final String name;
  final bool isDuo;
  final bool isOwner;
  final String owner;

  /// 当前用户点歌是否进入审批流（服务端：非 owner/admin 只能 request-song）。
  final bool needApproval;
  final bool allowInvite;
  final List<RoomMemberView> members;
  final List<RoomQueueEntry> queue;
  final List<RoomQueueEntry> requests;
  final List<RoomMessage> messages;
  final bool playing;
  final int progressSeconds;
  final int durationSeconds;
  final int onlineCount;
  final RoomConnectionStatus connection;
  final bool roomClosed;
  final String? lastErrorCode;

  /// owner/admin 才有播放控制权限（服务端最终裁决，这里只用于 UI 提示）。
  final bool canControlPlayback;
  final String? currentItemId;

  /// 当前播放条目；currentItemId 不在队列中（如已播完出队）时为 null。
  RoomQueueEntry? get currentItem {
    final id = currentItemId;
    if (id == null || id.isEmpty) return null;
    for (final entry in queue) {
      if (entry.id == id) return entry;
    }
    return null;
  }
}

/// 最近房间本地记录（服务端没有房间列表接口，加入凭据只能本地保存）。
class RecentRoomRef {
  /// accessCode 为 null 表示 open 房间（服务端不校验口令）。
  const RecentRoomRef({
    required this.roomId,
    required this.name,
    this.accessCode,
    required this.lastSeenAt,
    this.partition,
  });

  final String roomId;
  final String name;

  /// code_required 房间的口令（仅创建者/加入者本机保留，服务端不回传）。
  final String? accessCode;
  final DateTime lastSeenAt;
  final String? partition;

  /// 序列化为本地 JSON；accessCode 为 null 时省略该键。
  Map<String, dynamic> toJson() => {
    'roomId': roomId,
    'name': name,
    if (accessCode != null) 'accessCode': accessCode,
    'lastSeenAt': lastSeenAt.toIso8601String(),
    'partition': partition,
  };

  /// 从本地 JSON 还原；lastSeenAt 解析失败时回退为当前时间。
  factory RecentRoomRef.fromJson(Map<String, dynamic> json) => RecentRoomRef(
    roomId: json['roomId'] as String,
    name: json['name'] as String? ?? '',
    accessCode: json['accessCode'] as String?,
    partition: json['partition'] as String?,
    lastSeenAt:
        DateTime.tryParse(json['lastSeenAt'] as String? ?? '') ??
        DateTime.now(),
  );
}

/// 最近房间的本地持久化接口（测试可注入内存实现替换文件存储）。
abstract interface class RoomHubStore {
  /// 全量覆盖保存最近房间列表。
  Future<void> saveRecents(List<RecentRoomRef> refs);
  /// 读取已保存的最近房间；无记录时返回空列表。
  Future<List<RecentRoomRef>> loadRecents();
}

/// 基于应用文档目录 JSON 文件的默认存储实现。
class FileRoomHubStore implements RoomHubStore {
  /// fileName 为文档目录下的存储文件名。
  FileRoomHubStore(this.fileName);

  final String fileName;

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$fileName');
  }

  /// 先写入 .tmp 再 rename，近似原子替换，避免写入中断损坏既有记录。
  @override
  Future<void> saveRecents(List<RecentRoomRef> refs) async {
    final file = await _file();
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode([for (final ref in refs) ref.toJson()]),
      flush: true,
    );
    await temporary.rename(file.path);
  }

  /// 文件缺失或内容异常时静默返回空列表，不让本地缓存问题阻塞进入房间。
  @override
  Future<List<RecentRoomRef>> loadRecents() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return const [];
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map<String, dynamic>) RecentRoomRef.fromJson(item),
      ];
    } catch (_) {
      return const [];
    }
  }
}

/// 房间 Hub 的不可变状态：房间视图模型 + 最近房间 + 会话表。
@immutable
class RoomHubState {
  /// 未加载完成前各项为空；storageError 仅在后台保存失败时非空。
  const RoomHubState({
    this.rooms = const {},
    this.recentRefs = const [],
    this.sessions = const {},
    this.currentId,
    this.busy = false,
    this.storageError,
  });

  final Map<String, LiveRoom> rooms;
  final List<RecentRoomRef> recentRefs;

  /// 打开的房间会话（roomId → session）；页面通过 session 监听实时状态。
  final Map<String, RoomSession> sessions;
  final String? currentId;

  /// 创建 / 加入请求进行中（防重复提交）。
  final bool busy;
  final String? storageError;

  /// 最近房间 id 列表，新加入的在前。
  List<String> get recentIds => [for (final ref in recentRefs) ref.roomId];

  /// 按房间 id 查询视图模型。
  LiveRoom? room(String id) => rooms[id];
  /// 当前页面正在展示的房间视图。
  LiveRoom? get current => currentId == null ? null : room(currentId!);
  /// 按房间 id 查询已打开的会话。
  RoomSession? session(String id) => sessions[id];
}

/// 房间信令中枢：桥接 REST 与房间会话和 UI 状态，负责最近房间持久化、
/// 账号切换时的会话清理，以及房间事件到系统通知的转换。
class RoomHubNotifier extends Notifier<RoomHubState> {
  static final RegExp _roomIdPattern = RegExp(r'^room_[A-Za-z0-9]{16,64}$');
  static final RegExp _accessCodePattern = RegExp(r'^[A-Za-z0-9_-]{6,64}$');

  late final RoomHubStore _store = ref.read(roomHubStoreProvider);
  late final RoomsRestClient _rest = ref.read(roomsRestClientProvider);
  late final RoomSocketConnector _connectSocket = ref.read(
    roomSocketConnectorProvider,
  );
  late final CloudSessionClient _sessionClient = ref.read(cloudSessionProvider);
  final OperationIdGenerator _opIds = OperationIdGenerator();
  final Random _random = Random();
  bool _recentsLoaded = false;
  final Completer<void> _recentsReady = Completer<void>();

  /// 已打开会话的镜像；onDispose 里禁止读 [state]，用此集合兜底释放。
  final Set<RoomSession> _openSessions = {};
  String? _partition;
  int _identityGeneration = 0;
  List<RecentRoomRef> _allRecents = [];
  Future<void> _saveTail = Future.value();
  String? _retryCreateBody;
  String? _retryCreateId;

  /// 最近房间本地记录加载完成（供深链进房前等待，避免误判 NOT_MEMBER）。
  Future<void> get recentsReady => _recentsReady.future;

  /// 初始化：监听账号会话、异步加载最近房间；provider 释放时兜底关闭全部会话。
  @override
  RoomHubState build() {
    _partition = _sessionClient.partition;
    _sessionClient.addListener(_identityChanged);
    ref.onDispose(() {
      _sessionClient.removeListener(_identityChanged);
      for (final session in _openSessions.toList()) {
        session.dispose();
      }
      _openSessions.clear();
    });
    unawaited(_loadRecents());
    return const RoomHubState();
  }

  /// 等待账号就绪后读取本地记录，按当前 partition 过滤展示；
  /// 失败或超时视为无记录但仍完成 recentsReady，避免深链进房被卡死。
  Future<void> _loadRecents() async {
    List<RecentRoomRef> refs;
    try {
      await _sessionClient.ready.timeout(const Duration(seconds: 15));
      refs = await _store.loadRecents().timeout(const Duration(seconds: 10));
    } catch (_) {
      if (!_recentsReady.isCompleted) _recentsReady.complete();
      return;
    }
    if (!ref.mounted) return;
    _partition = _sessionClient.partition;
    _allRecents = refs;
    if (!_recentsLoaded) {
      _recentsLoaded = true;
      state = RoomHubState(
        rooms: state.rooms,
        recentRefs: refs
            .where((item) => _partition != null && item.partition == _partition)
            .toList(),
        sessions: state.sessions,
        currentId: state.currentId,
      );
    }
    if (!_recentsReady.isCompleted) _recentsReady.complete();
  }

  /// 账号（partition）切换：旧账号的会话与在途创建重试全部作废，防止跨账号串房。
  void _identityChanged() {
    if (!ref.mounted || _partition == _sessionClient.partition) return;
    _partition = _sessionClient.partition;
    _identityGeneration++;
    for (final session in _openSessions) {
      session.dispose();
    }
    _openSessions.clear();
    _retryCreateBody = null;
    _retryCreateId = null;
    state = RoomHubState(
      recentRefs: [
        for (final item in _allRecents)
          if (_partition != null && item.partition == _partition) item,
      ],
    );
  }

  /// 串行落盘：用 _saveTail 链排队防并发覆盖；只替换当前 partition 的记录。
  Future<void> _saveRecents(List<RecentRoomRef> refs) {
    final previous = _allRecents
        .where((item) => _partition != null && item.partition == _partition)
        .map((item) => item.toJson())
        .toList();
    _allRecents = [
      ..._allRecents.where((item) => item.partition != _partition),
      ...refs,
    ];
    final snapshot = List<RecentRoomRef>.of(_allRecents);
    final next = _saveTail.then((_) => _store.saveRecents(snapshot));
    _saveTail = next.catchError((Object _) {});
    final syncRefs = snapshot
        .where((item) => _partition != null && item.partition == _partition)
        .toList();
    unawaited(
      ref
          .read(cloudSyncQueueProvider)
          .recentsChanged(
            previous,
            syncRefs.map((item) => item.toJson()).toList(),
          )
          .catchError((Object _) {}),
    );
    return next;
  }

  /// 应用另一台设备同步来的最近一起听记录，不经过 [_saveRecents]，
  /// 避免远端回灌再次生成同步操作。
  Future<void> applyRemoteRecents(Map<String, dynamic> payload, {VoidCallback? check}) async {
    await recentsReady;
    if (!ref.mounted) return;
    check?.call();
    final partition = _partition;
    final generation = _identityGeneration;
    final original = List<RecentRoomRef>.of(state.recentRefs);
    final raw = payload['refs'];
    if (raw is! List) throw const FormatException('Invalid room recents');
    final refs = <RecentRoomRef>[];
    for (final item in raw) {
      if (item is! Map) throw const FormatException('Invalid room recent');
      final parsed = RecentRoomRef.fromJson(Map<String, dynamic>.from(item));
      if (parsed.partition == null || parsed.partition == partition) {
        refs.add(
          RecentRoomRef(
            roomId: parsed.roomId,
            name: parsed.name,
            accessCode: original
                .where((item) => item.roomId == parsed.roomId)
                .firstOrNull
                ?.accessCode,
            lastSeenAt: parsed.lastSeenAt,
            partition: partition,
          ),
        );
      }
    }
    refs.sort((a, b) => b.lastSeenAt.compareTo(a.lastSeenAt));
    final limited = refs.take(20).toList();
    final next = _saveTail.then((_) async {
      check?.call();
      if (!ref.mounted || generation != _identityGeneration ||
          !listEquals(original, state.recentRefs)) {
        throw const FormatException('Room recents changed during sync');
      }
      final all = [
        ..._allRecents.where((item) => item.partition != partition),
        ...limited,
      ];
      await _store.saveRecents(all);
      _allRecents = all;
    });
    _saveTail = next.catchError((Object _) {});
    await next;
    if (!ref.mounted) return;
    check?.call();
    if (generation != _identityGeneration || !listEquals(original, state.recentRefs)) return;
    state = RoomHubState(
      rooms: state.rooms,
      recentRefs: limited,
      sessions: state.sessions,
      currentId: state.currentId,
      busy: state.busy,
      storageError: state.storageError,
    );
  }

  /// 后台保存；失败且身份代际未变时置 storageError，供 UI 提示重试。
  void _persistInBackground(List<RecentRoomRef> refs) {
    final generation = _identityGeneration;
    unawaited(
      _saveRecents(refs).catchError((Object _) {
        if (!ref.mounted || generation != _identityGeneration) return;
        state = RoomHubState(
          rooms: state.rooms,
          recentRefs: state.recentRefs,
          sessions: state.sessions,
          currentId: state.currentId,
          busy: state.busy,
          storageError: '最近房间保存失败，请重试',
        );
      }),
    );
  }

  /// 手动重试保存最近房间；通过重建状态清除 storageError 提示。
  Future<void> retryRecentSave() async {
    await _saveRecents(state.recentRefs);
    if (ref.mounted) _setBusy(state.busy);
  }

  /// 当前登录用户 id（未登录为 null）。
  String? get myUserId => _sessionClient.data.account?.id;

  /// 是否已登录；未登录不能创建或加入房间。
  bool get loggedIn => _sessionClient.loggedIn;

  /// 取消进行中的创建/加入：推进身份代际使在途结果作废，并取消 REST 请求。
  void cancelEntry() {
    if (!ref.mounted || !state.busy) return;
    _identityGeneration++;
    _sessionClient.cancelRequests();
    _setBusy(false);
  }

  /// 生成 6 位数字口令；跳过当前已打开房间中重复的口令值。
  String nextAccessCode() {
    String code;
    do {
      code = (100000 + _random.nextInt(900000)).toString();
    } while (state.rooms.values.any((room) => room.code == code));
    return code;
  }

  /// 创建房间：POST /rooms → 打开会话 → 记录最近房间。
  /// 返回错误码（null = 成功，此时 currentId 已指向新房）。
  Future<String?> createRoom({
    required String name,
    required bool duo,
    required String accessCode,
    required bool allowInvite,
    String playbackPermission = 'owner_admin',
    String songRequestPolicy = 'approval',
  }) async {
    await recentsReady;
    if (!ref.mounted) return 'SESSION_CLOSED';
    if (state.busy) return 'BUSY';
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.runes.length > 30) return 'INVALID_ROOM';
    if (!_sessionClient.loggedIn) return 'NOT_LOGGED_IN';
    if (accessCode.isNotEmpty && !_accessCodePattern.hasMatch(accessCode)) {
      return 'INVALID_ROOM';
    }
    _setBusy(true);
    final generation = _identityGeneration;
    try {
      final body = jsonEncode([
        trimmed,
        duo,
        accessCode,
        playbackPermission,
        songRequestPolicy,
      ]);
      if (_retryCreateBody != body) {
        _retryCreateBody = body;
        _retryCreateId = _opIds.next();
      }
      final created = await _rest.createRoom(
        operationId: _retryCreateId!,
        name: trimmed,
        duo: duo,
        playbackPermission: playbackPermission,
        songRequestPolicy: songRequestPolicy,
        accessCode: accessCode.isEmpty ? null : accessCode,
      );
      if (!ref.mounted || generation != _identityGeneration) {
        return 'SESSION_CLOSED';
      }
      final session = _openSession(
        roomId: created.roomId,
        name: created.name,
        accessCode: accessCode.isEmpty ? null : accessCode,
      );
      session.accessCode = accessCode.isEmpty ? null : accessCode;
      await _pushRecent(
        RecentRoomRef(
          roomId: created.roomId,
          name: created.name,
          accessCode: accessCode.isEmpty ? null : accessCode,
          lastSeenAt: DateTime.now(),
          partition: _partition,
        ),
      );
      _retryCreateBody = null;
      return null;
    } on CloudHttpException catch (error) {
      return error.code;
    } on CloudTransportException catch (error) {
      return error.message;
    } catch (_) {
      return 'LOCAL_OPERATION_FAILED';
    } finally {
      if (ref.mounted && generation == _identityGeneration) _setBusy(false);
    }
  }

  /// 加入房间：POST /rooms/join → 打开会话 → 记录最近房间。
  Future<String?> joinRoom({
    required String roomId,
    String accessCode = '',
  }) async {
    await recentsReady;
    if (!ref.mounted) return 'SESSION_CLOSED';
    if (state.busy) return 'BUSY';
    final id = roomId.trim();
    if (!_roomIdPattern.hasMatch(id)) return 'INVALID_ROOM_ID';
    if (!_sessionClient.loggedIn) return 'NOT_LOGGED_IN';
    _setBusy(true);
    final generation = _identityGeneration;
    try {
      final snapshot = await _rest.joinRoom(
        operationId: _opIds.next(),
        roomId: id,
        accessCode: accessCode.isEmpty ? null : accessCode,
      );
      if (!ref.mounted || generation != _identityGeneration) {
        return 'SESSION_CLOSED';
      }
      final session = _openSession(
        roomId: snapshot.roomId,
        name: snapshot.name,
        accessCode: accessCode.isEmpty ? null : accessCode,
      );
      session.accessCode = accessCode.isEmpty ? null : accessCode;
      await _pushRecent(
        RecentRoomRef(
          roomId: snapshot.roomId,
          name: snapshot.name,
          accessCode: accessCode.isEmpty ? null : accessCode,
          lastSeenAt: DateTime.now(),
          partition: _partition,
        ),
      );
      return null;
    } on CloudHttpException catch (error) {
      return error.code;
    } on CloudTransportException catch (error) {
      return error.message;
    } catch (_) {
      return 'LOCAL_OPERATION_FAILED';
    } finally {
      if (ref.mounted && generation == _identityGeneration) _setBusy(false);
    }
  }

  /// 从最近房间重新进入：会话仍存活时直接返回，否则用最近记录里的访问码
  /// 重新走 joinRoom（REST join 复活成员关系后再建 WS 会话）。
  Future<String?> rejoinRecent(String roomId) async {
    await recentsReady;
    final existing = state.sessions[roomId];
    if (existing != null && !_isSessionDead(existing)) return null;
    final known = state.recentRefs
        .where((ref) => ref.roomId == roomId)
        .firstOrNull;
    return joinRoom(roomId: roomId, accessCode: known?.accessCode ?? '');
  }

  static bool _isSessionDead(RoomSession session) =>
      session.state.connection == RoomConnectionStatus.closed;

  /// 打开房间会话：同一时刻只保留一个会话（旧会话先丢弃），挂接视图同步
  /// 与通知回调后立即建立 WS 连接。
  RoomSession _openSession({
    required String roomId,
    required String name,
    String? accessCode,
  }) {
    for (final old in state.sessions.keys.toList()) {
      _dropSession(old, removeRecent: false);
    }
    final session = RoomSession(
      roomId: roomId,
      rest: _rest,
      connectSocket: _connectSocket,
      sessionClient: _sessionClient,
      accessCode: accessCode,
      localName: name,
      opIds: _opIds,
    );
    session.addListener(() => _syncRoom(roomId));
    session.addEventListener((event) => _handleRoomEvent(session, event));
    _openSessions.add(session);
    unawaited(session.connect());
    state = RoomHubState(
      rooms: state.rooms,
      recentRefs: state.recentRefs,
      sessions: {...state.sessions, roomId: session},
      currentId: roomId,
      busy: state.busy,
    );
    _syncRoom(roomId);
    return session;
  }

  /// 房间事件 → 系统通知：审批类与聊天类分别受设置开关控制，
  /// 并按本人在房间中的角色（owner/admin/成员）决定通知内容。
  void _handleRoomEvent(RoomSession session, RoomEnvelope event) {
    if (!ref.mounted) return;
    final settings = ref.read(settingsProvider);
    final approvalEvent =
        event.type == 'room.request-song' ||
        event.type == 'room.request-review';
    final enabled = approvalEvent
        ? settings.togetherApprovalNotifications
        : event.type == 'room.chat.send'
        ? settings.togetherChatNotifications
        : false;
    if (!enabled) return;

    final me = _sessionClient.data.account?.id ?? '';
    final snapshot = session.snapshot;
    var role = '';
    if (snapshot != null) {
      role = snapshot.ownerId == me
          ? 'owner'
          : snapshot.members
                    .where((member) => member.userId == me)
                    .map((member) => member.role)
                    .firstOrNull ??
                '';
    }
    final memberNicknames = <String, String>{
      if (snapshot != null)
        for (final member in snapshot.members)
          if (member.nickname != null && member.nickname!.trim().isNotEmpty)
            member.userId: member.nickname!.trim(),
    };
    final notification = notificationForRoomEvent(
      event: event,
      roomName: snapshot?.name ?? session.localName ?? '一起听',
      currentUserId: me,
      currentRole: role,
      enabled: true,
      memberNicknames: memberNicknames,
    );
    if (notification != null) {
      unawaited(const TogetherNotificationService().show(notification));
    }
  }

  /// 页面导航前置：仅标记当前房间（会话不存在时由页面触发 rejoinRecent）。
  void enter(String id) {
    if (state.currentId == id) return;
    state = RoomHubState(
      rooms: state.rooms,
      recentRefs: state.recentRefs,
      sessions: state.sessions,
      currentId: id,
      busy: state.busy,
    );
  }

  /// 退出房间并移除本地会话；服务端会回收成员和连接。
  Future<void> dissolve(String roomId) async {
    final session = state.sessions[roomId];
    if (session != null) {
      await session.leaveAndClose();
    }
    _dropSession(roomId, removeRecent: true);
  }

  /// 成员主动退出：发送 room.leave 标记离开。
  Future<void> leaveRoom(String roomId) async {
    final session = state.sessions[roomId];
    if (session != null) {
      await session.leaveAndClose();
    }
    _dropSession(roomId, removeRecent: false);
  }

  /// 转让房主：经会话提交 room.owner.transfer，权限最终由服务端裁决。
  Future<void> transferOwner(String roomId, String targetUserId) async {
    final session = state.sessions[roomId];
    if (session == null) throw const RoomOpException('SESSION_CLOSED');
    await session.submit('room.owner.transfer', {'targetUserId': targetUserId});
  }

  /// 返回上级页面：尽力发送退出事件后立即断开本地连接。
  Future<void> exitSession(String roomId) async {
    final session = state.sessions[roomId];
    if (session != null) {
      await session.leaveAndClose(awaitReceipt: false);
    }
    _dropSession(roomId, removeRecent: false);
  }

  /// 兼容旧调用方；新页面应等待 [exitSession] 完成。
  void closeSession(String roomId) {
    unawaited(exitSession(roomId));
  }

  /// 释放会话并从状态移除；removeRecent=true 时同步删除本地最近记录（退房用）。
  void _dropSession(String roomId, {required bool removeRecent}) {
    final session = state.sessions[roomId];
    if (session != null) _openSessions.remove(session);
    session?.dispose();
    final sessions = {...state.sessions}..remove(roomId);
    final rooms = {...state.rooms}..remove(roomId);
    var refs = state.recentRefs;
    if (removeRecent) {
      refs = refs.where((ref) => ref.roomId != roomId).toList();
      _persistInBackground(refs);
    }
    state = RoomHubState(
      rooms: rooms,
      recentRefs: refs,
      sessions: sessions,
      currentId: state.currentId == roomId ? null : state.currentId,
      busy: state.busy,
    );
  }

  /// 从最近列表删除一条记录并落盘（不影响已打开的会话）。
  void removeRecent(String id) {
    final refs = state.recentRefs.where((ref) => ref.roomId != id).toList();
    state = RoomHubState(
      rooms: state.rooms,
      recentRefs: refs,
      sessions: state.sessions,
      currentId: state.currentId,
      busy: state.busy,
    );
    _persistInBackground(refs);
  }

  /// 清空最近房间列表并落盘。
  void clearRecent() {
    state = RoomHubState(
      rooms: state.rooms,
      sessions: state.sessions,
      currentId: state.currentId,
      busy: state.busy,
    );
    _persistInBackground(const []);
  }

  /// 置顶插入最近房间（同 id 去重），最多保留 20 条，随后持久化。
  Future<void> _pushRecent(RecentRoomRef ref) async {
    final refs = [
      ref,
      ...state.recentRefs.where((item) => item.roomId != ref.roomId),
    ].take(20).toList();
    state = RoomHubState(
      rooms: state.rooms,
      recentRefs: refs,
      sessions: state.sessions,
      currentId: state.currentId,
      busy: state.busy,
    );
    await _saveRecents(refs);
  }

  void _setBusy(bool busy) {
    state = RoomHubState(
      rooms: state.rooms,
      recentRefs: state.recentRefs,
      sessions: state.sessions,
      currentId: state.currentId,
      busy: busy,
    );
  }

  /// 会话状态变更时重建该房间的视图模型并写入 Hub 状态。
  void _syncRoom(String roomId) {
    final session = state.sessions[roomId];
    if (session == null) return;
    final account = _sessionClient.data.account;
    final view = buildRoomView(
      session,
      account?.id,
      myNickname: account?.nickname,
    );
    if (view == null) return;
    state = RoomHubState(
      rooms: {...state.rooms, roomId: view},
      recentRefs: state.recentRefs,
      sessions: state.sessions,
      currentId: state.currentId,
      busy: state.busy,
    );
  }

  /// 快照 + 会话状态 → 页面视图模型。
  @visibleForTesting
  static LiveRoom? buildRoomView(
    RoomSession session,
    String? myUserId, {
    String? myNickname,
  }) {
    final snapshot = session.snapshot;
    final state = session.state;
    if (snapshot == null) {
      return LiveRoom(
        id: session.roomId,
        code: session.roomId,
        name: session.localName ?? '房间',
        isDuo: false,
        isOwner: false,
        owner: '',
        needApproval: false,
        allowInvite: true,
        members: const [],
        queue: const [],
        requests: const [],
        messages: const [],
        playing: false,
        progressSeconds: 0,
        durationSeconds: 1,
        onlineCount: 0,
        connection: state.connection,
        roomClosed: state.roomClosed,
        lastErrorCode: state.lastError?.code,
        canControlPlayback: false,
        currentItemId: null,
      );
    }
    final me = myUserId ?? '';
    final myAccountNickname = myNickname?.trim();
    final nicknames = <String, String>{
      if (me.isNotEmpty &&
          myAccountNickname != null &&
          myAccountNickname.isNotEmpty)
        me: myAccountNickname,
      for (final member in snapshot.members)
        if (member.nickname != null && member.nickname!.trim().isNotEmpty)
          member.userId: member.nickname!.trim(),
    };
    if (snapshot.ownerNickname != null &&
        snapshot.ownerNickname!.trim().isNotEmpty) {
      nicknames.putIfAbsent(
        snapshot.ownerId,
        () => snapshot.ownerNickname!.trim(),
      );
    }
    final myRole = snapshot.members
        .where((member) => member.userId == me)
        .map((member) => member.role)
        .firstOrNull;
    final isOwner = snapshot.ownerId == me;
    final isPrivileged = isOwner || myRole == 'admin';
    final members = <RoomMemberView>[
      for (final member in snapshot.members)
        RoomMemberView(
          displayName(
            member.userId,
            me,
            nickname: member.nickname,
            nicknames: nicknames,
          ),
          userId: member.userId,
          role: roleLabel(member.role),
          color:
              memberPalette[member.userId.hashCode.abs() %
                  memberPalette.length],
          online: true,
        ),
    ];
    final playback = snapshot.playback;
    final elapsedMs = playback.elapsedMs(session.serverNowMs);
    final currentItemId = playback.currentItemId.isEmpty
        ? null
        : playback.currentItemId;
    final currentTrack = currentItemId == null
        ? null
        : snapshot.queue
              .where((item) => item.roomItemId == currentItemId)
              .firstOrNull;
    return LiveRoom(
      id: snapshot.roomId,
      code: snapshot.roomId,
      name: snapshot.name,
      isDuo: snapshot.isDuo,
      isOwner: isOwner,
      owner: displayName(
        snapshot.ownerId,
        me,
        nickname: snapshot.ownerNickname,
        nicknames: nicknames,
      ),
      needApproval: snapshot.songRequestPolicy == 'approval' && !isPrivileged,
      allowInvite: true,
      members: members,
      queue: [
        for (final item in snapshot.queue)
          RoomQueueEntry(
            item.roomItemId,
            RoomTrackView.fromWire(item.track),
            displayName(
              item.requestedBy,
              me,
              nickname: item.requestedByNickname,
              nicknames: nicknames,
            ),
            requestedByMe: item.requestedBy == me && me.isNotEmpty,
          ),
      ],
      requests: [
        for (final item in snapshot.requests)
          RoomQueueEntry(
            item.requestId,
            RoomTrackView.fromWire(item.track),
            displayName(
              item.requestedBy,
              me,
              nickname: item.requestedByNickname,
              nicknames: nicknames,
            ),
            requestedByMe: item.requestedBy == me && me.isNotEmpty,
          ),
      ],
      messages: [
        for (final message in snapshot.messages)
          RoomMessage(
            message.messageId,
            message.text,
            author: displayName(
              message.senderId,
              me,
              nickname: message.senderNickname,
              nicknames: nicknames,
            ),
            fromMe: message.senderId == me,
          ),
      ],
      playing: playback.isPlaying,
      progressSeconds: max(0, elapsedMs ~/ 1000),
      durationSeconds: max(
        1,
        ((currentTrack?.track.durationMs ?? 0) / 1000).round(),
      ),
      onlineCount: snapshot.members.length,
      connection: state.connection,
      roomClosed: state.roomClosed || snapshot.status == 'closed',
      lastErrorCode: state.lastError?.code,
      canControlPlayback:
          snapshot.playbackPermission == 'all_members' || isPrivileged,
      currentItemId: currentItemId,
    );
  }

  /// 服务端角色值转中文展示文案；未知角色按「成员」显示。
  static String roleLabel(String role) => switch (role) {
    'owner' => '房主',
    'admin' => '管理员',
    _ => '成员',
  };

  /// 优先展示服务端返回的昵称；缺失时自己显示「我」，他人取可读前缀。
  static String displayName(
    String userId,
    String me, {
    String? nickname,
    Map<String, String> nicknames = const {},
  }) {
    final direct = nickname?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final mapped = nicknames[userId]?.trim();
    if (mapped != null && mapped.isNotEmpty) return mapped;
    if (userId == me && userId.isNotEmpty) return '我';
    if (userId.contains('@')) return userId.split('@').first;
    if (userId.length > 12) return userId.substring(0, 10);
    return userId.isEmpty ? '成员' : userId;
  }
}

/// 房间 Hub：最近房间（本地持久化）+ 打开的会话 + 视图模型。
final roomHubProvider = NotifierProvider<RoomHubNotifier, RoomHubState>(
  RoomHubNotifier.new,
);
