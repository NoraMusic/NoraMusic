import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/data/cloud/cloud_session_store.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_session.dart';

const _roomId = 'room_abcdefgh0123456789';
const _me = 'user_me';
const _other = 'user_other';

Map<String, dynamic> _trackJson(String key, String title) => {
  'schemaVersion': 1,
  'key': key,
  'title': title,
  'artistNames': ['歌手'],
  'albumTitle': '专辑',
  'durationMs': 200000,
};

Map<String, dynamic> _snapshotJson({
  int version = 1,
  String role = 'owner',
  String playbackPermission = 'owner_admin',
  String songRequestPolicy = 'approval',
  List<Map<String, dynamic>> queue = const [],
  List<Map<String, dynamic>> messages = const [],
  List<Map<String, dynamic>> requests = const [],
}) {
  final isPrivileged = role == 'owner' || role == 'admin';
  final ownerId = isPrivileged ? _me : _other;
  return {
    'room': {
      'roomId': _roomId,
      'name': '测试房间',
      'type': 'multi',
      'status': 'active',
      'joinPolicy': 'open',
      'ownerId': ownerId,
      'version': version,
      'playbackPermission': playbackPermission,
      'songRequestPolicy': songRequestPolicy,
    },
    'members': [
      {'userId': _me, 'role': role},
      {'userId': _other, 'role': isPrivileged ? 'member' : 'owner'},
    ],
    'queue': queue,
    'playback': const {},
    'messages': messages,
    'requests': requests,
  };
}

class _FakeSocket implements RoomSocket {
  _FakeSocket(this.controller);

  final StreamController<RoomEnvelope> controller;
  final sent = <Map<String, dynamic>>[];
  int lastKnownVersion = -1;
  List<String> operationIds = const [];
  bool closed = false;

  @override
  void send(Map<String, dynamic> message) => sent.add(message);

  @override
  void close() {
    closed = true;
    if (!controller.isClosed) unawaited(controller.close());
  }
}

class _SocketHarness {
  final connections = <_FakeSocket>[];
  _FakeSocket? _current;
  bool failNextConnect = false;
  String? rejectNextConnectCode;
  int connectCount = 0;

  _FakeSocket get current => _current!;

  Future<({RoomSocket socket, Stream<RoomEnvelope> events})> connect({
    required String roomId,
    required int lastKnownVersion,
    required List<String> operationIds,
    String? accessCode,
  }) async {
    connectCount++;
    if (failNextConnect) {
      failNextConnect = false;
      throw const RoomOpException('CONNECT_FAILED');
    }
    final rejection = rejectNextConnectCode;
    if (rejection != null) {
      rejectNextConnectCode = null;
      throw RoomOpException(rejection);
    }
    final controller = StreamController<RoomEnvelope>();
    final socket = _FakeSocket(controller)
      ..lastKnownVersion = lastKnownVersion
      ..operationIds = operationIds;
    connections.add(socket);
    _current = socket;
    return (socket: socket, events: controller.stream);
  }

  void emit(RoomEnvelope envelope) => _current!.controller.add(envelope);

  void emitSnapshot(Map<String, dynamic> json, {int version = 1}) => emit(
    RoomEnvelope(
      type: 'room.snapshot',
      operationId: '',
      roomId: _roomId,
      version: version,
      payload: json,
    ),
  );

  /// 断开当前连接（触发 onDone → 会话重连）。
  void drop() {
    final socket = _current!;
    socket.closed = true;
    unawaited(socket.controller.close());
  }
}

class _FakeRest extends RoomsRestClient {
  _FakeRest() : super(_sessionClient());

  RoomSnapshot? snapshot;
  int fetchCount = 0;
  int joinCount = 0;
  String? joinedAccessCode;
  String? joinFailure;

  @override
  Future<RoomSnapshot> fetchSnapshot(String roomId) async {
    fetchCount++;
    final next = snapshot;
    if (next == null) {
      throw const CloudHttpException(status: 404, code: 'NOT_FOUND');
    }
    return next;
  }

  @override
  Future<RoomSnapshot> joinRoom({
    required String operationId,
    required String roomId,
    String? accessCode,
  }) async {
    joinCount++;
    joinedAccessCode = accessCode;
    final failure = joinFailure;
    if (failure != null) throw RoomOpException(failure);
    return snapshot ?? RoomSnapshot.fromJson(_snapshotJson());
  }
}

class _InMemoryStore implements CloudSessionStore {
  _InMemoryStore(this._data);
  CloudSessionData? _data;

  @override
  CloudSessionData? load() => _data;

  @override
  Future<void> save(CloudSessionData data) async => _data = data;

  @override
  Future<void> warmUp() async {}
}

CloudSessionClient _sessionClient() => CloudSessionClient(
  transport: _FakeTransport(),
  store: _InMemoryStore(
    const CloudSessionData(
      serverUrl: 'http://localhost:8090/',
      account: CloudAccountInfo(id: _me, email: 'me@x.com', role: 'user'),
      accessToken: 'token',
      refreshToken: 'refresh',
    ),
  ),
);

class _FakeTransport implements CloudHttpTransport {
  @override
  Future<CloudHttpResponse> send(
    Uri url, {
    required String method,
    Map<String, String> headers = const {},
    Object? jsonBody,
    Duration timeout = const Duration(seconds: 15),
  }) async => const CloudHttpResponse(200, '{"data":{}}');

  @override
  void close() {}
}

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<RoomSession> _connectedSession(
  _SocketHarness harness, {
  _FakeRest? rest,
  String role = 'owner',
}) async {
  final session = RoomSession(
    roomId: _roomId,
    rest: rest ?? _FakeRest(),
    connectSocket: harness.connect,
    sessionClient: _sessionClient(),
    localName: '测试房间',
  );
  await session.connect();
  harness.emitSnapshot(_snapshotJson(role: role));
  await _settle();
  return session;
}

void main() {
  group('completion regressions', () {
    test('stale playback receipts cannot overwrite newer authority', () async {
      final harness = _SocketHarness();
      final session = await _connectedSession(harness);
      addTearDown(session.dispose);
      harness.emit(
        const RoomEnvelope(
          type: 'room.play',
          operationId: 'remote-new',
          roomId: _roomId,
          version: 2,
          payload: {
            'currentItemId': 'new',
            'positionMs': 1000,
            'isPlaying': true,
          },
        ),
      );
      await _settle();
      harness.emit(
        const RoomEnvelope(
          type: 'room.pause',
          operationId: 'remote-old',
          roomId: _roomId,
          version: 1,
          payload: {'currentItemId': 'old', 'isPlaying': false},
        ),
      );
      await _settle();
      expect(session.snapshot!.playback.currentItemId, 'new');
      expect(session.snapshot!.playback.isPlaying, isTrue);
    });

    test(
      'duplicate writes are rejected while confirmation is pending',
      () async {
        final harness = _SocketHarness();
        final session = await _connectedSession(harness);
        addTearDown(session.dispose);
        final first = session.submit('room.chat.send', {
          'messageId': 'one',
          'text': 'hi',
        });
        final expectation = expectLater(first, throwsA(isA<RoomOpException>()));
        await expectLater(
          session.submit('room.chat.send', {'messageId': 'two', 'text': 'hi'}),
          throwsA(isA<RoomOpException>().having((e) => e.code, 'code', 'BUSY')),
        );
        expect(harness.current.sent.length, 1);
        session.close();
        await expectation;
      },
    );

    test('leave failure stays visible and retains the session', () async {
      final harness = _SocketHarness();
      final session = await _connectedSession(harness);
      addTearDown(session.dispose);
      final leaving = session.leaveAndClose();
      final expectation = expectLater(leaving, throwsA(isA<RoomOpException>()));
      harness.emit(
        RoomEnvelope(
          type: 'room.error',
          operationId: harness.current.sent.last['operationId'] as String,
          roomId: _roomId,
          version: 1,
          error: const RoomWireError(code: 'ROOM_FORBIDDEN'),
        ),
      );
      await expectation;
      expect(session.state.lastError?.code, 'ROOM_FORBIDDEN');
    });

    test(
      'snapshot clock calibrates devices with different wall clocks',
      () async {
        final harness = _SocketHarness();
        final session = await _connectedSession(harness);
        addTearDown(session.dispose);
        harness.emitSnapshot({
          ..._snapshotJson(version: 2),
          'serverTimeMs': 500000,
          'playback': {
            'currentItemId': 'song',
            'serverTimeMs': 499000,
            'positionMs': 3000,
            'isPlaying': true,
          },
        }, version: 2);
        await _settle();
        expect(
          session.snapshot!.playback.elapsedMs(session.serverNowMs),
          closeTo(4000, 200),
        );
      },
    );

    test(
      'committed old receipt only acknowledges and never mutates snapshot',
      () async {
        final harness = _SocketHarness();
        final session = await _connectedSession(harness);
        addTearDown(session.dispose);
        final pending = session.submit('room.play', {
          'roomItemId': 'old',
          'positionMs': 0,
        });
        final id = harness.current.sent.last['operationId'] as String;
        harness.emitSnapshot({
          ..._snapshotJson(version: 4),
          'playback': {'currentItemId': 'new', 'positionMs': 5000},
          'committedOperations': [
            {
              'type': 'room.play',
              'operationId': id,
              'roomId': _roomId,
              'version': 2,
              'payload': {'currentItemId': 'old'},
            },
          ],
        }, version: 4);
        await pending;
        expect(session.snapshot!.playback.currentItemId, 'new');
        expect(session.state.pendingCount, 0);
      },
    );

    test('mismatched snapshot room is discarded', () async {
      final harness = _SocketHarness();
      final session = await _connectedSession(harness);
      addTearDown(session.dispose);
      final json = _snapshotJson(version: 2);
      (json['room'] as Map)['roomId'] = 'room_other';
      harness.emitSnapshot(json, version: 2);
      await _settle();
      expect(session.snapshot!.version, 1);
      expect(session.snapshot!.roomId, _roomId);
    });
  });
  group('RoomSession 连接与快照', () {
    test('收到 room.snapshot 后进入 online 并解析权威快照', () async {
      final harness = _SocketHarness();
      final session = await _connectedSession(harness);

      expect(session.state.connection, RoomConnectionStatus.online);
      expect(session.snapshot?.version, 1);
      expect(session.snapshot?.members.length, 2);
      // 首帧 room.join 由连接器构造，携带 lastKnownVersion 供服务端补差判断。
      expect(harness.current.lastKnownVersion, 0);

      session.dispose();
    });

    test('未连接时提交写操作被拒绝', () async {
      final harness = _SocketHarness();
      final session = RoomSession(
        roomId: _roomId,
        rest: _FakeRest(),
        connectSocket: harness.connect,
        sessionClient: _sessionClient(),
      );

      await expectLater(
        session.submit('room.chat.send', {'messageId': 'm1', 'text': 'hi'}),
        throwsA(isA<RoomOpException>()),
      );
      expect(session.canSubmit, isFalse);

      session.dispose();
    });
  });

  group('聊天与共享队列', () {
    test('room.chat.send 携带 operationId/version 并把回执合并进快照', () async {
      final harness = _SocketHarness();
      final session = await _connectedSession(harness);

      final future = session.submit('room.chat.send', {
        'messageId': 'msg_1',
        'text': '大家好',
      });
      final frame = harness.current.sent.last;
      expect(frame['type'], 'room.chat.send');
      expect(frame['version'], 1);
      expect(
        (frame['payload'] as Map)['baseVersion'],
        1,
        reason: 'baseVersion 必须等于当前快照 version',
      );
      final opId = frame['operationId'] as String;

      harness.emit(
        RoomEnvelope(
          type: 'room.chat.send',
          operationId: opId,
          roomId: _roomId,
          version: 2,
          payload: {'messageId': 'msg_1', 'senderId': _me, 'text': '大家好'},
        ),
      );
      await future;

      expect(session.snapshot?.messages.single.text, '大家好');
      expect(session.snapshot?.version, 2);

      session.dispose();
    });

    test('room.queue.add 回执按 position 合并进共享队列', () async {
      final harness = _SocketHarness();
      final session = await _connectedSession(harness);

      final future = session.submit('room.queue.add', {
        'track': _trackJson('demo:s_r014', '夜曲'),
      });
      final opId = harness.current.sent.last['operationId'] as String;

      harness.emit(
        RoomEnvelope(
          type: 'room.queue.add',
          operationId: opId,
          roomId: _roomId,
          version: 2,
          payload: {
            'roomItemId': 'item_1',
            'track': _trackJson('demo:s_r014', '夜曲'),
            'position': 0,
            'requestedBy': _me,
          },
        ),
      );
      await future;

      expect(session.snapshot?.queue.single.roomItemId, 'item_1');
      expect(session.snapshot?.queue.single.track.title, '夜曲');

      session.dispose();
    });

    test('成员点歌走 room.request-song 进入待审批列表', () async {
      final harness = _SocketHarness();
      final session = await _connectedSession(harness, role: 'member');

      final future = session.submit('room.request-song', {
        'track': _trackJson('demo:s_r002', '江南'),
      });
      final opId = harness.current.sent.last['operationId'] as String;

      harness.emit(
        RoomEnvelope(
          type: 'room.request-song',
          operationId: opId,
          roomId: _roomId,
          version: 2,
          payload: {
            'requestId': 'request_1',
            'requestedBy': _me,
            'track': _trackJson('demo:s_r002', '江南'),
          },
        ),
      );
      await future;

      expect(session.snapshot?.requests.single.requestId, 'request_1');

      session.dispose();
    });
  });

  group('版本裁决与重连', () {
    test('VERSION_CONFLICT 失败并主动拉取全量快照对齐', () async {
      final harness = _SocketHarness();
      final rest = _FakeRest()
        ..snapshot = RoomSnapshot.fromJson(_snapshotJson(version: 9));
      final session = await _connectedSession(harness, rest: rest);

      final future = session.submit('room.queue.add', {
        'track': _trackJson('demo:s_r014', '夜曲'),
      });
      final opId = harness.current.sent.last['operationId'] as String;

      harness.emit(
        RoomEnvelope(
          type: 'room.error',
          operationId: opId,
          roomId: _roomId,
          version: 1,
          error: const RoomWireError(code: 'VERSION_CONFLICT'),
        ),
      );

      await expectLater(future, throwsA(isA<RoomOpException>()));
      await _settle();
      expect(rest.fetchCount, greaterThanOrEqualTo(1));
      expect(session.snapshot?.version, 9);

      session.dispose();
    });

    test('连接断开后自动重连并携带 lastKnownVersion 与未确认 operationIds', () async {
      final harness = _SocketHarness();
      final session = await _connectedSession(harness);

      // 提交一个不回执的操作，制造未确认项。
      final pending = session.submit('room.chat.send', {
        'messageId': 'm2',
        'text': '在吗',
      });
      // 立即挂载断言：快照对账时会把未确认操作按冲突失败。
      final pendingExpectation = expectLater(
        pending,
        throwsA(isA<RoomOpException>()),
      );
      await _settle();
      final pendingOpId = harness.current.sent.last['operationId'] as String;
      expect(harness.connections.length, 1);

      harness.drop();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await _settle();

      expect(harness.connectCount, 2, reason: '断线后应自动重连一次');
      final rejoin = harness.connections.last;
      expect(rejoin.lastKnownVersion, 1);
      expect(rejoin.operationIds, contains(pendingOpId));

      // 重连后服务端重发快照，会话恢复 online；未对账的挂起操作按冲突失败。
      harness.emitSnapshot(_snapshotJson(version: 3), version: 3);
      await _settle();
      expect(session.state.connection, RoomConnectionStatus.online);
      expect(session.snapshot?.version, 3);
      await pendingExpectation;

      session.dispose();
    });

    test('后台断线后 ROOM_FORBIDDEN 会先恢复成员关系再重连', () async {
      final harness = _SocketHarness();
      final rest = _FakeRest();
      final session = await _connectedSession(harness, rest: rest);
      addTearDown(session.dispose);
      session.accessCode = 'share-code';

      harness.rejectNextConnectCode = 'ROOM_FORBIDDEN';
      harness.drop();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await _settle();

      expect(rest.joinCount, 1);
      expect(rest.joinedAccessCode, 'share-code');
      expect(harness.connectCount, 3, reason: '拒绝一次后应 REST 复活成员并再次建立 WS');

      harness.emitSnapshot(_snapshotJson(version: 2), version: 2);
      await _settle();
      expect(session.state.connection, RoomConnectionStatus.online);
    });

    test('初次进房收到 ROOM_FORBIDDEN 不会自动重新加入', () async {
      final harness = _SocketHarness()
        ..rejectNextConnectCode = 'ROOM_FORBIDDEN';
      final rest = _FakeRest();
      final session = RoomSession(
        roomId: _roomId,
        rest: rest,
        connectSocket: harness.connect,
        sessionClient: _sessionClient(),
      );

      await session.connect();

      expect(rest.joinCount, 0);
      expect(session.state.connection, RoomConnectionStatus.closed);
      expect(session.state.lastError?.code, 'ROOM_FORBIDDEN');
      session.dispose();
    });

    test('成员恢复确认房间已关闭时仍保持关闭状态', () async {
      final harness = _SocketHarness();
      final rest = _FakeRest()..joinFailure = 'ROOM_CLOSED';
      final session = await _connectedSession(harness, rest: rest);
      addTearDown(session.dispose);

      harness.rejectNextConnectCode = 'ROOM_FORBIDDEN';
      harness.drop();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await _settle();

      expect(rest.joinCount, 1);
      expect(session.state.connection, RoomConnectionStatus.closed);
      expect(session.state.roomClosed, isTrue);
      expect(session.state.lastError?.code, 'ROOM_CLOSED');
    });
  });

  group('buildRoomView 视图映射', () {
    test('owner 拥有播放控制权且点歌免审批', () async {
      final view = await _viewFromSnapshot(_snapshotJson(role: 'owner'));

      expect(view.isOwner, isTrue);
      expect(view.canControlPlayback, isTrue);
      expect(view.needApproval, isFalse);
      expect(view.members.first.name, '我');
      expect(view.members.first.role, '房主');
    });

    test('member 无播放控制权且点歌需审批', () async {
      final view = await _viewFromSnapshot(_snapshotJson(role: 'member'));

      expect(view.isOwner, isFalse);
      expect(view.canControlPlayback, isFalse);
      expect(view.needApproval, isTrue);
    });

    test(
      'member follows configurable all-members/direct permissions',
      () async {
        final view = await _viewFromSnapshot(
          _snapshotJson(
            role: 'member',
            playbackPermission: 'all_members',
            songRequestPolicy: 'direct',
          ),
        );

        expect(view.canControlPlayback, isTrue);
        expect(view.needApproval, isFalse);
      },
    );

    test('membership events remove departed members immediately', () async {
      final harness = _SocketHarness();
      final session = await _connectedSession(harness);
      addTearDown(session.dispose);

      harness.emit(
        RoomEnvelope(
          type: 'room.members.changed',
          operationId: '',
          roomId: _roomId,
          version: 2,
          payload: {
            'members': [
              {'userId': _me, 'role': 'owner'},
            ],
            'ownerId': _me,
            'userId': _other,
            'reason': 'leave',
          },
        ),
      );
      await _settle();

      expect(session.snapshot?.members.map((member) => member.userId), [_me]);
    });

    test('队列 / 消息映射为视图模型并标记自己发送的消息', () async {
      final view = await _viewFromSnapshot(
        _snapshotJson(
          queue: [
            {
              'roomItemId': 'item_1',
              'track': _trackJson('demo:s_r014', '夜曲'),
              'position': 0,
              'requestedBy': _me,
            },
          ],
          messages: [
            {'messageId': 'msg_1', 'senderId': _me, 'text': '我发的'},
            {'messageId': 'msg_2', 'senderId': _other, 'text': '别人发的'},
          ],
        ),
      );

      expect(view.queue.single.track.title, '夜曲');
      expect(view.queue.single.requestedBy, '我');
      expect(view.messages[0].fromMe, isTrue);
      expect(view.messages[1].fromMe, isFalse);
    });
  });
}

/// 连接一个会话并注入快照，再用 buildRoomView 合成页面视图模型。
Future<LiveRoom> _viewFromSnapshot(Map<String, dynamic> json) async {
  final harness = _SocketHarness();
  final session = await _connectedSession(harness);
  addTearDown(session.dispose);
  // _connectedSession 已下发一份快照；用目标 json 覆盖版本/成员/队列。
  harness.emitSnapshot(json, version: (json['room'] as Map)['version'] as int);
  await _settle();
  final view = RoomHubNotifier.buildRoomView(session, _me);
  expect(view, isNotNull);
  return view!;
}
