import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/data/together/room_protocol.dart';

/// 房间实时通道的连接状态。
enum RoomConnectionStatus { connecting, online, reconnecting, closed }

/// 待确认的房间写操作：记录幂等 operationId、提交时的基准版本，
/// 收到广播回执（成功）或 room.error（失败）时通过 completer 完成。
class PendingRoomOp {
  /// 构造挂起操作；deadline 用于超时对账（超时不等于失败）。
  PendingRoomOp({
    required this.operationId,
    required this.type,
    required this.payload,
    required this.version,
  });

  final String operationId;
  final String type;
  final Map<String, dynamic> payload;
  final int version;
  final Completer<void> completer = Completer<void>();
  Timer? deadline;
}

/// 房间广播事件回调：事件已并入本地快照后才会投递给监听者。
typedef RoomSessionEventListener = void Function(RoomEnvelope event);

/// 房间会话的对外状态：权威快照、连接状态、最近错误与待确认操作数。
class RoomSessionState {
  /// 默认初始状态：连接中、尚无快照。
  const RoomSessionState({
    this.snapshot,
    this.connection = RoomConnectionStatus.connecting,
    this.lastError,
    this.roomClosed = false,
    this.pendingCount = 0,
  });

  final RoomSnapshot? snapshot;
  final RoomConnectionStatus connection;
  final RoomWireError? lastError;

  /// 服务端明确关闭房间或收到 410 ROOM_CLOSED。
  final bool roomClosed;
  final int pendingCount;

  /// 生成新状态副本；clearError 为 true 时清空 lastError，
  /// 未传字段沿用当前值（roomClosed/pendingCount 同理）。
  RoomSessionState copyWith({
    RoomSnapshot? snapshot,
    RoomConnectionStatus? connection,
    RoomWireError? lastError,
    bool clearError = false,
    bool? roomClosed,
    int? pendingCount,
  }) => RoomSessionState(
    snapshot: snapshot ?? this.snapshot,
    connection: connection ?? this.connection,
    lastError: clearError ? null : (lastError ?? this.lastError),
    roomClosed: roomClosed ?? this.roomClosed,
    pendingCount: pendingCount ?? this.pendingCount,
  );
}

/// 单房间会话控制器：持有权威快照、串行化写操作（baseVersion 裁决）、
/// operationId 幂等对账、断线重连退避与迟到结果丢弃。
///
/// 版本规则（Go 实现）：写操作要求 envelope.version == payload.baseVersion
/// == 服务端当前 version，否则 409 VERSION_CONFLICT；成功广播携带新 version。
/// 重连不回增量：join 后服务端总是下发全量 room.snapshot，
/// 未确认操作通过 join 携带 operationIds → committedOperations 对账。
class RoomSession extends ChangeNotifier {
  /// 创建单房间会话；opIds 可注入以自定义 operationId 生成（便于测试）。
  RoomSession({
    required this.roomId,
    required this.rest,
    required this.connectSocket,
    required this.sessionClient,
    this.accessCode,
    this.localName,
    OperationIdGenerator? opIds,
  }) : _opIds = opIds ?? OperationIdGenerator();

  final String roomId;
  final RoomsRestClient rest;
  final RoomSocketConnector connectSocket;
  final CloudSessionClient sessionClient;
  final OperationIdGenerator _opIds;

  /// 创建者本地保留的口令（服务端不回传），重连 code_required 房间时使用。
  String? accessCode;

  /// 创建/加入时本地记录的房间名（快照到达前用于展示）。
  String? localName;

  RoomSessionState _state = const RoomSessionState();
  /// 当前会话状态（快照/连接/最近错误/待确认数）。
  RoomSessionState get state => _state;
  /// 权威房间快照；收到首个快照前为 null。
  RoomSnapshot? get snapshot => _state.snapshot;

  final Map<String, PendingRoomOp> _pending = {};
  final List<RoomSessionEventListener> _eventListeners = [];
  RoomSocket? _socket;
  StreamSubscription<RoomEnvelope>? _subscription;
  Timer? _reconnectTimer;
  bool _disposed = false;
  bool _notifierDisposed = false;
  int _generation = 0;
  int _attempt = 0;
  int _clockOffsetMs = 0;
  bool _refreshing = false;
  Timer? _snapshotDeadline;
  Completer<void>? _backoff;
  PendingRoomOp? _uncertain;
  PendingRoomOp? _reconciled;

  /// 注册房间广播监听：事件已并入本地快照后才投递，重复注册会被忽略。
  void addEventListener(RoomSessionEventListener listener) {
    if (!_eventListeners.contains(listener)) _eventListeners.add(listener);
  }

  /// 移除房间广播监听。
  void removeEventListener(RoomSessionEventListener listener) {
    _eventListeners.remove(listener);
  }

  /// 估算的服务端当前时间（毫秒）：本地时钟 + 快照校准出的偏移，
  /// 用于播放进度纠偏与曲末切歌计时。
  int get serverNowMs => DateTime.now().millisecondsSinceEpoch + _clockOffsetMs;

  static const _opTimeout = Duration(seconds: 15);

  /// 启动连接循环；断线后由内部按指数退避自动重连。
  Future<void> connect() => _runConnectLoop(_generation);

  /// 提交写操作；成功（广播回执）或失败（room.error）时 Future 完成。
  /// VERSION_CONFLICT 不自动重试，由调用方决定（快照会自动刷新）。
  Future<void> submit(String type, Map<String, dynamic> payload) {
    final snapshot = _state.snapshot;
    if (_disposed || _state.roomClosed) {
      return Future.error(const RoomOpException('ROOM_CLOSED'));
    }
    if (snapshot == null || _state.connection != RoomConnectionStatus.online) {
      return Future.error(const RoomOpException('NOT_CONNECTED'));
    }
    if (_pending.isNotEmpty || _refreshing) {
      return Future.error(const RoomOpException('BUSY'));
    }
    final reconciled = _reconciled;
    if (reconciled != null &&
        reconciled.type == type &&
        jsonEncode(reconciled.payload) == jsonEncode(payload)) {
      _reconciled = null;
      return Future.value();
    }
    final old = _uncertain;
    final replay =
        old != null &&
        old.type == type &&
        jsonEncode(old.payload) == jsonEncode(payload);
    final opId = replay ? old.operationId : _opIds.next();
    final pending = PendingRoomOp(
      operationId: opId,
      type: type,
      payload: Map.of(payload),
      version: replay ? old.version : snapshot.version,
    );
    _pending[opId] = pending;
    pending.deadline = Timer(_opTimeout, () => _expirePending(opId));
    _updatePendingCount();
    try {
      if (_socket == null) throw const RoomOpException('NOT_CONNECTED');
      _socket!.send({
        'type': type,
        'operationId': opId,
        'roomId': roomId,
        'version': pending.version,
        'payload': {...payload, 'baseVersion': pending.version},
      });
    } catch (error) {
      _uncertain = pending;
      _failPending(opId, const RoomOpException('SEND_FAILED'));
      _handleDisconnect(null);
      return pending.completer.future;
    }
    return pending.completer.future;
  }

  /// 断线期间挂起操作：等连接恢复后提交（用于聊天等可延迟动作）。
  /// 当前实现直接拒绝，由 UI 提示「连接中」；不做本地排队以避免乱序。
  bool get canSubmit =>
      !_disposed &&
      !_state.roomClosed &&
      _state.snapshot != null &&
      _pending.isEmpty &&
      !_refreshing &&
      _state.connection == RoomConnectionStatus.online;

  /// 主动拉取全量快照（VERSION_CONFLICT 恢复、手动刷新）。
  Future<void> refreshSnapshot() async {
    if (_refreshing || _disposed) return;
    _refreshing = true;
    final generation = _generation;
    try {
      final fresh = await rest
          .fetchSnapshot(roomId)
          .timeout(const Duration(seconds: 15));
      if (_disposed || generation != _generation) return;
      _replaceSnapshot(fresh);
    } catch (error) {
      if (_disposed || generation != _generation) return;
      _setState(_state.copyWith(lastError: _toWireError(error)));
    } finally {
      _refreshing = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// 正常离开：标记成员离开；连接关闭由服务端清理逻辑兜底。
  Future<void> leaveAndClose({bool awaitReceipt = true}) async {
    final result = submit('room.leave', const {});
    if (awaitReceipt) {
      await result;
    } else {
      unawaited(result.catchError((Object _) {}));
    }
    close();
  }

  /// 仅断开本地连接（返回上级页面），不通知服务端。
  void close() {
    if (_disposed) return;
    _generation++;
    _teardownSocket();
    for (final opId in _pending.keys.toList()) {
      _failPending(opId, const RoomOpException('SESSION_CLOSED'));
    }
    _setState(
      _state.copyWith(
        connection: RoomConnectionStatus.closed,
        clearError: false,
      ),
    );
    _disposed = true;
  }

  /// 释放会话：取消重连与快照截止定时器，未完成的挂起操作以 DISPOSED 报错结束。
  @override
  void dispose() {
    if (_notifierDisposed) return;
    _notifierDisposed = true;
    _reconnectTimer?.cancel();
    _teardownSocket();
    for (final pending in _pending.values) {
      pending.deadline?.cancel();
      if (!pending.completer.isCompleted) {
        pending.completer.completeError(const RoomOpException('DISPOSED'));
      }
    }
    _pending.clear();
    _eventListeners.clear();
    _disposed = true;
    super.dispose();
  }

  /// 连接-订阅主循环：join 时携带 lastKnownVersion 与未确认 operationIds
  /// 供服务端对账；generation 不匹配（已重开/已关闭）时安全退出。
  /// 连接失败区分致命错误（收敛为 closed）与可重试错误（指数退避后重试）。
  Future<void> _runConnectLoop(int generation) async {
    while (!_disposed && generation == _generation && !_state.roomClosed) {
      _setState(
        _state.copyWith(
          connection: _attempt == 0
              ? RoomConnectionStatus.connecting
              : RoomConnectionStatus.reconnecting,
        ),
      );
      try {
        final lastKnown = _state.snapshot?.version ?? 0;
        final unacked = _pending.keys.take(50).toList();
        final connected = await _connectWithMembershipRecovery(
          generation: generation,
          lastKnownVersion: lastKnown,
          operationIds: unacked,
        );
        if (_disposed || generation != _generation) {
          connected.socket.close();
          return;
        }
        _teardownSocket();
        _socket = connected.socket;
        _snapshotDeadline = Timer(const Duration(seconds: 10), () {
          if (generation == _generation && !_disposed) {
            _handleDisconnect(const RoomWireError(code: 'CONNECT_FAILED'));
          }
        });
        _subscription = connected.events.listen(
          (event) => _applyEvent(event, generation),
          onError: (Object error) {
            if (generation != _generation || _disposed) return;
            _handleDisconnect(_toWireError(error));
          },
          onDone: () {
            if (generation != _generation || _disposed) return;
            _handleDisconnect(null);
          },
          cancelOnError: true,
        );
        return;
      } catch (error) {
        if (_disposed || generation != _generation) return;
        final wireError = _toWireError(error);
        // 登录态失效：先刷新令牌再重连；刷新失败则停止（避免无限重试）。
        if (wireError.code == 'AUTH_EXPIRED' ||
            wireError.code == 'NOT_LOGGED_IN') {
          try {
            await sessionClient.refresh();
          } catch (_) {
            _setState(
              _state.copyWith(
                connection: RoomConnectionStatus.closed,
                lastError: const RoomWireError(code: 'AUTH_EXPIRED'),
              ),
            );
            return;
          }
          continue;
        }
        if (!_shouldRetry(wireError)) {
          if (wireError.code == 'ROOM_CLOSED' ||
              wireError.code == 'ROOM_FORBIDDEN') {
            for (final pending in _pending.values.toList()) {
              if (pending.type == 'room.leave') {
                _completePending(pending.operationId);
              }
            }
          }
          _setState(
            _state.copyWith(
              connection: RoomConnectionStatus.closed,
              lastError: wireError,
              roomClosed: wireError.code == 'ROOM_CLOSED',
            ),
          );
          return;
        }
        final delay = Duration(
          milliseconds: min(1000 * pow(2, _attempt).toInt(), 30 * 1000),
        );
        _attempt++;
        _setState(
          _state.copyWith(
            connection: RoomConnectionStatus.reconnecting,
            lastError: wireError,
          ),
        );
        final waited = Completer<void>();
        _backoff = waited;
        _reconnectTimer = Timer(delay, () {
          if (!waited.isCompleted) waited.complete();
        });
        await waited.future;
        if (_disposed || generation != _generation) return;
      }
    }
  }

  /// 后台切换应用或系统暂时挂起网络时，服务端可能已经清理了旧的
  /// WebSocket 成员记录。此时第一次重连会收到 ROOM_FORBIDDEN，
  /// 但这不等于用户被拒绝加入：当前会话已经拿到过权威快照，且没有
  /// 主动离开操作，应先用原凭据恢复成员关系，再建立 WebSocket。
  /// 初次进房、主动离开和已关闭房间不会走这条恢复路径。
  Future<({RoomSocket socket, Stream<RoomEnvelope> events})>
  _connectWithMembershipRecovery({
    required int generation,
    required int lastKnownVersion,
    required List<String> operationIds,
  }) async {
    try {
      return await connectSocket(
        roomId: roomId,
        lastKnownVersion: lastKnownVersion,
        operationIds: operationIds,
        accessCode: accessCode,
      );
    } catch (error) {
      final wireError = _toWireError(error);
      if (wireError.code != 'ROOM_FORBIDDEN' ||
          !_canRestoreMembership(generation)) {
        rethrow;
      }
      await rest.joinRoom(
        operationId: _opIds.next(),
        roomId: roomId,
        accessCode: accessCode,
      );
      if (_disposed || generation != _generation || _state.roomClosed) {
        throw const RoomOpException('SESSION_CLOSED');
      }
      return connectSocket(
        roomId: roomId,
        lastKnownVersion: lastKnownVersion,
        operationIds: operationIds,
        accessCode: accessCode,
      );
    }
  }

  /// 是否允许走成员关系自动恢复：需未销毁、generation 有效、房间未关闭、
  /// 已拿到过权威快照，且没有待回执的主动离开操作。
  bool _canRestoreMembership(int generation) {
    if (_disposed || generation != _generation || _state.roomClosed) {
      return false;
    }
    if (_state.snapshot == null) return false;
    // leave 尚未收到回执时，断线重连也必须保持离开语义，不能自动复活。
    return !_pending.values.any((pending) => pending.type == 'room.leave');
  }

  /// 把各类异常归一化为房间错误码；未知异常按可重试的连接失败处理。
  static RoomWireError _toWireError(Object error) => switch (error) {
    RoomOpException(:final code) => RoomWireError(code: code),
    CloudHttpException(:final code, :final retryable) => RoomWireError(
      code: code,
      retryable: retryable,
    ),
    _ => const RoomWireError(code: 'CONNECT_FAILED', retryable: true),
  };

  /// 判断错误是否值得自动重连。
  static bool _shouldRetry(RoomWireError error) {
    // 口令错误、房间关闭、被封禁不自动重试；其余（网络、限流、5xx）重试。
    const fatal = {
      'ROOM_ACCESS_DENIED',
      'ROOM_CLOSED',
      'ROOM_FORBIDDEN',
      'NOT_FOUND',
      'SESSION_CLOSED',
      'CANCELLED',
    };
    return !fatal.contains(error.code);
  }

  /// 断线统一处理：致命错误直接收敛为 closed；可重试则换代 generation
  /// 并调度指数退避重连，避免旧连接的迟到事件污染新连接。
  void _handleDisconnect(RoomWireError? wireError) {
    _teardownSocket();
    if (_disposed || _state.roomClosed) return;
    if (wireError != null && !_shouldRetry(wireError)) {
      _setState(
        _state.copyWith(
          connection: RoomConnectionStatus.closed,
          lastError: wireError,
          roomClosed: wireError.code == 'ROOM_CLOSED',
        ),
      );
      return;
    }
    final generation = ++_generation;
    _setState(_state.copyWith(connection: RoomConnectionStatus.reconnecting));
    _reconnectTimer = Timer(
      Duration(milliseconds: min(1000 * pow(2, _attempt++).toInt(), 30000)),
      () => unawaited(_runConnectLoop(generation)),
    );
  }

  /// 事件分发入口：按类型路由到快照/错误/离开回执/普通广播处理。
  void _applyEvent(RoomEnvelope event, int generation) {
    if (_disposed || generation != _generation || event.roomId != roomId) {
      return; // 迟到 / 串房事件丢弃。
    }
    switch (event.type) {
      case 'room.members.changed':
        _applyMembershipEvent(event);
      case 'room.snapshot':
        _applySnapshotEvent(event);
      case 'room.error':
        _applyErrorEvent(event);
      case 'room.leave':
        _applyLeaveReceipt(event);
      default:
        _applyReceipt(event);
    }
  }

  /// 处理全量快照（join/重连下发）：校验房间归属与版本单调后整体替换，
  /// 标记 online、重置退避，并按 committedOperations 对账挂起操作；
  /// 快照即权威，仍未确认的操作按版本冲突失败，交由调用方决定重试。
  void _applySnapshotEvent(RoomEnvelope event) {
    try {
      final snapshot = RoomSnapshot.fromJson(event.payload);
      if (snapshot.roomId != roomId ||
          snapshot.version != event.version ||
          snapshot.version < (_state.snapshot?.version ?? 0)) {
        return;
      }
      _snapshotDeadline?.cancel();
      _attempt = 0;
      _replaceSnapshot(snapshot);
      _setState(
        _state.copyWith(
          connection: RoomConnectionStatus.online,
          clearError: true,
        ),
      );
      final committed = event.payload['committedOperations'];
      if (committed is List) {
        for (final raw in committed) {
          if (raw is Map<String, dynamic> || raw is Map) {
            final receipt = RoomEnvelope.fromJson(
              Map<String, dynamic>.from(raw as Map),
            );
            if (receipt.roomId == roomId) {
              _completePending(receipt.operationId);
            }
          }
        }
      }
      // 快照即权威：仍未对账成功的挂起操作按冲突失败，调用方可重试。
      for (final opId in _pending.keys.toList()) {
        _uncertain = _pending[opId];
        _failPending(opId, const RoomOpException('VERSION_CONFLICT'));
      }
    } on FormatException catch (error) {
      _setState(
        _state.copyWith(
          lastError: RoomWireError(
            code: 'INVALID_SNAPSHOT',
            message: error.message,
          ),
        ),
      );
    } on TypeError {
      _handleDisconnect(const RoomWireError(code: 'INVALID_SNAPSHOT'));
    }
  }

  /// 处理 room.error：结束对应挂起操作并记录错误。VERSION_CONFLICT 时
  /// 清除可疑操作并拉全量快照对齐；ROOM_CLOSED 收敛关闭状态（leave 视为
  /// 已达目的）；AUTH_EXPIRED 则断线刷新登录态后重连。
  void _applyErrorEvent(RoomEnvelope event) {
    final error = event.error ?? const RoomWireError(code: 'UNKNOWN');
    _failPending(event.operationId, RoomOpException(error.code));
    _setState(_state.copyWith(lastError: error));
    if (error.code == 'VERSION_CONFLICT') {
      if (_uncertain?.operationId == event.operationId) _uncertain = null;
      unawaited(refreshSnapshot());
    }
    if (error.code == 'ROOM_CLOSED') {
      for (final pending in _pending.values.toList()) {
        if (pending.type == 'room.leave') {
          _completePending(pending.operationId);
        }
      }
      _setState(_state.copyWith(roomClosed: true, lastError: error));
    }
    if (!_shouldRetry(error) &&
        (error.code != 'ROOM_FORBIDDEN' || _state.snapshot == null)) {
      _teardownSocket();
      _setState(
        _state.copyWith(
          connection: RoomConnectionStatus.closed,
          lastError: error,
        ),
      );
    }
    if (error.code == 'AUTH_EXPIRED') {
      _teardownSocket();
      unawaited(_refreshAuth());
    }
    // AUTH_EXPIRED / ROOM_CLOSED 后服务端会主动断连，onDone 走重连或收敛。
  }

  /// 刷新登录令牌并重新进入连接循环；刷新失败则收敛为 closed，
  /// 不无限重试。
  Future<void> _refreshAuth() async {
    final generation = ++_generation;
    _setState(_state.copyWith(connection: RoomConnectionStatus.reconnecting));
    try {
      await sessionClient.refresh();
      if (!_disposed && generation == _generation) {
        await _runConnectLoop(generation);
      }
    } catch (_) {
      if (!_disposed && generation == _generation) {
        _setState(
          _state.copyWith(
            connection: RoomConnectionStatus.closed,
            lastError: const RoomWireError(code: 'AUTH_EXPIRED'),
          ),
        );
      }
    }
  }

  /// 处理 room.leave 回执：迟到回执只确认操作；status=closed 表示房间已
  /// 解散（无需再合并成员）；正常离开优先增量合并，失败回退全量刷新。
  void _applyLeaveReceipt(RoomEnvelope event) {
    if (event.version <= (_state.snapshot?.version ?? 0)) {
      _completePending(event.operationId);
      return;
    }
    final status = event.payload['status'];
    if (status == 'closed') {
      _completePending(event.operationId);
      _setState(
        _state.copyWith(roomClosed: true, snapshot: _withStatus('closed')),
      );
      return;
    }
    _completePending(event.operationId);
    if (!_mergeMembership(event)) unawaited(refreshSnapshot());
  }

  /// 处理成员变更广播：增量合并失败则回退到拉全量快照。
  void _applyMembershipEvent(RoomEnvelope event) {
    if (!_mergeMembership(event)) unawaited(refreshSnapshot());
  }

  /// 增量合并成员列表：版本号恰好 +1 才可安全套用，迟到回执视为已合并，
  /// 其余情况返回 false 交给调用方全量刷新。
  bool _mergeMembership(RoomEnvelope event) {
    final snapshot = _state.snapshot;
    final rawMembers = event.payload['members'];
    if (snapshot == null || rawMembers is! List) return false;
    if (event.version <= snapshot.version) return true;
    if (event.version != snapshot.version + 1) return false;
    try {
      final members = [
        for (final raw in rawMembers)
          RoomMember.fromJson(Map<String, dynamic>.from(raw as Map)),
      ];
      final ownerId = event.payload['ownerId'] as String? ?? snapshot.ownerId;
      final ownerNickname =
          (event.payload['ownerNickname'] as String?)?.trim().isNotEmpty == true
          ? (event.payload['ownerNickname'] as String).trim()
          : (ownerId == snapshot.ownerId ? snapshot.ownerNickname : null);
      _replaceSnapshot(
        RoomSnapshot(
          roomId: snapshot.roomId,
          name: snapshot.name,
          type: snapshot.type,
          status: snapshot.status,
          joinPolicy: snapshot.joinPolicy,
          ownerId: ownerId,
          ownerNickname: ownerNickname,
          playbackPermission: snapshot.playbackPermission,
          songRequestPolicy: snapshot.songRequestPolicy,
          version: event.version,
          members: members,
          queue: snapshot.queue,
          playback: snapshot.playback,
          messages: snapshot.messages,
          requests: snapshot.requests,
        ),
      );
      return true;
    } on FormatException {
      return false;
    } on TypeError {
      return false;
    }
  }

  /// 基于当前快照生成仅替换 status 字段的副本（如标记房间 closed）。
  RoomSnapshot? _withStatus(String status) {
    final snapshot = _state.snapshot;
    if (snapshot == null) return null;
    return RoomSnapshot(
      roomId: snapshot.roomId,
      name: snapshot.name,
      type: snapshot.type,
      status: status,
      joinPolicy: snapshot.joinPolicy,
      ownerId: snapshot.ownerId,
      ownerNickname: snapshot.ownerNickname,
      playbackPermission: snapshot.playbackPermission,
      songRequestPolicy: snapshot.songRequestPolicy,
      version: snapshot.version,
      members: snapshot.members,
      queue: snapshot.queue,
      playback: snapshot.playback,
      messages: snapshot.messages,
      requests: snapshot.requests,
    );
  }

  /// 写操作广播回执：按类型把 payload 合并进快照，并确认挂起操作。
  void _applyReceipt(RoomEnvelope event, {bool completePending = true}) {
    final snapshot = _state.snapshot;
    if (snapshot == null) {
      if (completePending) _completePending(event.operationId);
      return;
    }
    if (event.version <= snapshot.version) {
      if (completePending) _completePending(event.operationId);
      return;
    }
    if (event.version != snapshot.version + 1) {
      if (completePending) _completePending(event.operationId);
      unawaited(refreshSnapshot());
      return;
    }
    var accepted = false;
    try {
      _mergeReceipt(event, snapshot);
      accepted = true;
    } on FormatException {
      // 回执字段异常时以服务端快照为准，避免本地状态漂移。
      unawaited(refreshSnapshot());
    } on TypeError {
      unawaited(refreshSnapshot());
    }
    if (accepted) {
      for (final listener in List<RoomSessionEventListener>.of(
        _eventListeners,
      )) {
        listener(event);
      }
    }
    if (completePending) _completePending(event.operationId);
  }

  /// 按事件类型把广播 payload 增量合并进快照的对应字段（队列/播放/消息/
  /// 申请/主持人）；无法本地合并的类型转由全量刷新对齐。
  void _mergeReceipt(RoomEnvelope event, RoomSnapshot snapshot) {
    var queue = snapshot.queue;
    var playback = snapshot.playback;
    var messages = snapshot.messages;
    var requests = snapshot.requests;
    var members = snapshot.members;
    var ownerId = snapshot.ownerId;
    var ownerNickname = snapshot.ownerNickname;
    final payload = event.payload;
    switch (event.type) {
      case 'room.queue.add':
        final item = RoomQueueItem(
          roomItemId: payload['roomItemId'] as String,
          track: RoomTrack.fromJson(
            Map<String, dynamic>.from(payload['track'] as Map),
          ),
          position: payload['position'] as int? ?? queue.length,
          requestedBy: payload['requestedBy'] as String? ?? '',
          requestedByNickname: payload['requestedByNickname'] as String?,
        );
        queue = [...queue]..insert(item.position.clamp(0, queue.length), item);
        queue = _reindex(queue);
      case 'room.queue.remove':
        final removedId = payload['roomItemId'] as String?;
        queue = queue.where((x) => x.roomItemId != removedId).toList();
        queue = _reindex(queue);
        if (playback.currentItemId == removedId) {
          playback = const RoomPlayback();
        }
      case 'room.queue.move':
        // 服务端不回传全量顺序，移动后拉快照对齐（低频操作）。
        unawaited(refreshSnapshot());
      case 'room.play':
      case 'room.pause':
      case 'room.seek':
        playback = RoomPlayback.fromJson(payload);
      case 'room.chat.send':
        final message = RoomChatMessage(
          messageId: payload['messageId'] as String,
          senderId: payload['senderId'] as String? ?? '',
          senderNickname: payload['senderNickname'] as String?,
          text: payload['text'] as String? ?? '',
          createdAt: DateTime.now(),
        );
        messages = [
          ...messages.where((x) => x.messageId != message.messageId),
          message,
        ];
      case 'room.request-song':
        requests = [
          ...requests.where((x) => x.requestId != payload['requestId']),
          RoomSongRequest(
            requestId: payload['requestId'] as String,
            requestedBy: payload['requestedBy'] as String? ?? '',
            requestedByNickname: payload['requestedByNickname'] as String?,
            track: RoomTrack.fromJson(
              Map<String, dynamic>.from(payload['track'] as Map),
            ),
          ),
        ];
      case 'room.request-review':
        final requestId = payload['requestId'] as String?;
        requests = requests.where((x) => x.requestId != requestId).toList();
        if (payload['status'] == 'approved' && payload['roomItemId'] != null) {
          unawaited(refreshSnapshot());
        }
      case 'room.owner.transfer':
        final rawMembers = payload['members'];
        if (rawMembers is! List) throw const FormatException('Invalid members');
        members = [
          for (final raw in rawMembers)
            RoomMember.fromJson(Map<String, dynamic>.from(raw as Map)),
        ];
        ownerId = payload['ownerId'] as String? ?? ownerId;
        ownerNickname =
            (payload['ownerNickname'] as String?)?.trim().isNotEmpty == true
            ? (payload['ownerNickname'] as String).trim()
            : null;
      default:
        break;
    }
    _replaceSnapshot(
      RoomSnapshot(
        roomId: snapshot.roomId,
        name: snapshot.name,
        type: snapshot.type,
        status: snapshot.status,
        joinPolicy: snapshot.joinPolicy,
        ownerId: ownerId,
        ownerNickname: ownerNickname,
        playbackPermission: snapshot.playbackPermission,
        songRequestPolicy: snapshot.songRequestPolicy,
        version: max(snapshot.version, event.version),
        members: members,
        queue: queue,
        playback: playback,
        messages: messages,
        requests: requests,
      ),
    );
  }

  /// 替换权威快照：丢弃更旧版本，用快照携带的服务端时间校准本地时钟偏移，
  /// 并同步房间关闭标记。
  void _replaceSnapshot(RoomSnapshot snapshot) {
    if (snapshot.roomId != roomId) return;
    final current = _state.snapshot;
    // version 单调：旧快照直接丢弃（乱序回执防御）。
    if (current != null && snapshot.version < current.version) return;
    if (snapshot.serverNowMs != null) {
      _clockOffsetMs =
          snapshot.serverNowMs! - DateTime.now().millisecondsSinceEpoch;
    }
    _setState(
      _state.copyWith(
        snapshot: snapshot,
        roomClosed: snapshot.status != 'active',
      ),
    );
  }

  /// 挂起操作超时处理（见正文说明：保留记录供重连对账）。
  void _expirePending(String operationId) {
    // 超时不代表失败（可能已提交）：按超时结束 Future，
    // 但保留在 _pending 中供重连 operationIds 对账。
    final pending = _pending[operationId];
    if (pending == null || pending.completer.isCompleted) return;
    pending.deadline?.cancel();
    pending.completer.completeError(const RoomOpException('OPERATION_TIMEOUT'));
    _updatePendingCount();
    notifyListeners();
    _handleDisconnect(null);
  }

  /// 确认挂起操作完成：若该操作曾超时（Future 已结束），登记到
  /// _reconciled，使调用方对同一内容的重放直接视为成功而不重复提交。
  void _completePending(String operationId) {
    if (_uncertain?.operationId == operationId) _uncertain = null;
    final pending = _pending.remove(operationId);
    if (pending == null) return;
    if (pending.completer.isCompleted) _reconciled = pending;
    pending.deadline?.cancel();
    if (!pending.completer.isCompleted) pending.completer.complete();
    _updatePendingCount();
  }

  /// 以指定错误结束挂起操作并从待确认表移除。
  void _failPending(String operationId, Object error) {
    final pending = _pending.remove(operationId);
    if (pending == null) return;
    pending.deadline?.cancel();
    if (!pending.completer.isCompleted) pending.completer.completeError(error);
    _updatePendingCount();
  }

  /// 同步未完成的挂起操作数到状态，供 UI 展示忙碌标记。
  void _updatePendingCount() {
    final count = _pending.values
        .where((pending) => !pending.completer.isCompleted)
        .length;
    if (count != _state.pendingCount) {
      _state = _state.copyWith(pendingCount: count);
    }
  }

  /// 更新状态并通知监听者（已销毁时静默）。
  void _setState(RoomSessionState next) {
    _state = next;
    if (!_disposed) notifyListeners();
  }

  /// 拆除当前 socket 及其订阅、快照截止与退避等待（唤醒等待中的重连循环）。
  void _teardownSocket() {
    _snapshotDeadline?.cancel();
    _snapshotDeadline = null;
    if (_backoff case final backoff? when !backoff.isCompleted) {
      backoff.complete();
    }
    _backoff = null;
    _subscription?.cancel();
    _subscription = null;
    _socket?.close();
    _socket = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  /// 重排队列位置索引，保持 position 与列表顺序一致。
  static List<RoomQueueItem> _reindex(List<RoomQueueItem> queue) => [
    for (var i = 0; i < queue.length; i++)
      RoomQueueItem(
        roomItemId: queue[i].roomItemId,
        track: queue[i].track,
        position: i,
        requestedBy: queue[i].requestedBy,
        requestedByNickname: queue[i].requestedByNickname,
      ),
  ];
}
