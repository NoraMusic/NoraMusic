import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/data/together/room_protocol.dart';

enum RoomConnectionStatus { connecting, online, reconnecting, closed }

class PendingRoomOp {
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

typedef RoomSessionEventListener = void Function(RoomEnvelope event);

class RoomSessionState {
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
  RoomSessionState get state => _state;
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

  /// Registers a listener for accepted room broadcasts after they have been
  /// merged into the local snapshot.
  void addEventListener(RoomSessionEventListener listener) {
    if (!_eventListeners.contains(listener)) _eventListeners.add(listener);
  }

  void removeEventListener(RoomSessionEventListener listener) {
    _eventListeners.remove(listener);
  }

  int get serverNowMs => DateTime.now().millisecondsSinceEpoch + _clockOffsetMs;

  static const _opTimeout = Duration(seconds: 15);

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

  bool _canRestoreMembership(int generation) {
    if (_disposed || generation != _generation || _state.roomClosed) {
      return false;
    }
    if (_state.snapshot == null) return false;
    // leave 尚未收到回执时，断线重连也必须保持离开语义，不能自动复活。
    return !_pending.values.any((pending) => pending.type == 'room.leave');
  }

  static RoomWireError _toWireError(Object error) => switch (error) {
    RoomOpException(:final code) => RoomWireError(code: code),
    CloudHttpException(:final code, :final retryable) => RoomWireError(
      code: code,
      retryable: retryable,
    ),
    _ => const RoomWireError(code: 'CONNECT_FAILED', retryable: true),
  };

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

  void _applyMembershipEvent(RoomEnvelope event) {
    if (!_mergeMembership(event)) unawaited(refreshSnapshot());
  }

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
      _replaceSnapshot(
        RoomSnapshot(
          roomId: snapshot.roomId,
          name: snapshot.name,
          type: snapshot.type,
          status: snapshot.status,
          joinPolicy: snapshot.joinPolicy,
          ownerId: ownerId,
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

  void _mergeReceipt(RoomEnvelope event, RoomSnapshot snapshot) {
    var queue = snapshot.queue;
    var playback = snapshot.playback;
    var messages = snapshot.messages;
    var requests = snapshot.requests;
    var members = snapshot.members;
    var ownerId = snapshot.ownerId;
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

  void _completePending(String operationId) {
    if (_uncertain?.operationId == operationId) _uncertain = null;
    final pending = _pending.remove(operationId);
    if (pending == null) return;
    if (pending.completer.isCompleted) _reconciled = pending;
    pending.deadline?.cancel();
    if (!pending.completer.isCompleted) pending.completer.complete();
    _updatePendingCount();
  }

  void _failPending(String operationId, Object error) {
    final pending = _pending.remove(operationId);
    if (pending == null) return;
    pending.deadline?.cancel();
    if (!pending.completer.isCompleted) pending.completer.completeError(error);
    _updatePendingCount();
  }

  void _updatePendingCount() {
    final count = _pending.values
        .where((pending) => !pending.completer.isCompleted)
        .length;
    if (count != _state.pendingCount) {
      _state = _state.copyWith(pendingCount: count);
    }
  }

  void _setState(RoomSessionState next) {
    _state = next;
    if (!_disposed) notifyListeners();
  }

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

  static List<RoomQueueItem> _reindex(List<RoomQueueItem> queue) => [
    for (var i = 0; i < queue.length; i++)
      RoomQueueItem(
        roomItemId: queue[i].roomItemId,
        track: queue[i].track,
        position: i,
        requestedBy: queue[i].requestedBy,
      ),
  ];
}
