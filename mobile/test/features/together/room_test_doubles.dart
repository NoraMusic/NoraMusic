/// 一起听测试替身：不触网即可让房间路由打开一个「在线」会话。
///
/// 路由测试只需要房间页渲染出来（route-room）并验证返回确认等路由契约，
/// 因此这里用内存 store + 假 REST + 假 WebSocket 连接器，连接后立即下发
/// 一份全量快照，使会话进入 online、页面停帧（避免 pumpAndSettle 卡在
/// 连接中的不确定进度指示器上）。
library;

import 'dart:async';

import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/data/cloud/cloud_session_store.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_hub_providers.dart';

Map<String, dynamic> fakeSnapshotJson({
  required String roomId,
  required String ownerId,
  String name = '测试房间',
  int version = 1,
}) => {
  'room': {
    'roomId': roomId,
    'name': name,
    'type': 'multi',
    'status': 'active',
    'joinPolicy': 'open',
    'ownerId': ownerId,
    'version': version,
  },
  'members': [
    {'userId': ownerId, 'role': 'owner'},
  ],
  'queue': const [],
  'playback': const {},
  'messages': const [],
  'requests': const [],
};

class FakeCloudHttpTransport implements CloudHttpTransport {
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

class InMemoryCloudSessionStore implements CloudSessionStore {
  InMemoryCloudSessionStore(this._data);
  CloudSessionData? _data;

  @override
  CloudSessionData? load() => _data;

  @override
  Future<void> save(CloudSessionData data) async => _data = data;

  @override
  Future<void> warmUp() async {}
}

CloudSessionClient fakeCloudSessionClient(String myUserId) =>
    CloudSessionClient(
      transport: FakeCloudHttpTransport(),
      store: InMemoryCloudSessionStore(
        CloudSessionData(
          serverUrl: 'http://localhost:8090/',
          account: CloudAccountInfo(
            id: myUserId,
            email: 'me@x.com',
            role: 'user',
          ),
          accessToken: 'token',
          refreshToken: 'refresh',
        ),
      ),
    );

class FakeRoomHubStore implements RoomHubStore {
  FakeRoomHubStore(this._refs);
  final List<RecentRoomRef> _refs;

  @override
  Future<List<RecentRoomRef>> loadRecents() async => _refs;

  @override
  Future<void> saveRecents(List<RecentRoomRef> refs) async {}
}

class FakeRoomsRestClient extends RoomsRestClient {
  FakeRoomsRestClient({
    required this.roomId,
    required this.ownerId,
    required this.name,
  }) : super(fakeCloudSessionClient(ownerId));

  final String roomId;
  final String ownerId;
  final String name;

  RoomSnapshot get _snapshot => RoomSnapshot.fromJson(
    fakeSnapshotJson(roomId: roomId, ownerId: ownerId, name: name),
  );

  @override
  Future<RoomSnapshot> joinRoom({
    required String operationId,
    required String roomId,
    String? accessCode,
  }) async => _snapshot;

  @override
  Future<RoomSnapshot> fetchSnapshot(String roomId) async => _snapshot;

  @override
  Future<({String roomId, String name, String type, int version})> createRoom({
    required String operationId,
    required String name,
    required bool duo,
    String playbackPermission = 'owner_admin',
    String songRequestPolicy = 'approval',
    String? accessCode,
  }) async => (roomId: roomId, name: name, type: 'multi', version: 1);
}

class FakeRoomSocket implements RoomSocket {
  FakeRoomSocket(this.controller);
  final StreamController<RoomEnvelope> controller;
  final sent = <Map<String, dynamic>>[];
  bool closed = false;

  @override
  void send(Map<String, dynamic> message) => sent.add(message);

  @override
  void close() {
    closed = true;
    if (!controller.isClosed) unawaited(controller.close());
  }
}

/// 假 WebSocket 连接器：连接成功后异步下发一份全量快照使会话进入 online。
class FakeRoomSocketConnector {
  FakeRoomSocketConnector({required this.roomId, required this.ownerId});

  final String roomId;
  final String ownerId;
  final connections = <FakeRoomSocket>[];

  Future<({RoomSocket socket, Stream<RoomEnvelope> events})> connect({
    required String roomId,
    required int lastKnownVersion,
    required List<String> operationIds,
    String? accessCode,
  }) async {
    final controller = StreamController<RoomEnvelope>();
    final socket = FakeRoomSocket(controller);
    connections.add(socket);
    // 会话在 await 恢复后的微任务里注册监听；用零延时定时器确保快照在订阅后到达。
    unawaited(
      Future<void>.delayed(Duration.zero, () {
        if (controller.isClosed) return;
        controller.add(
          RoomEnvelope(
            type: 'room.snapshot',
            operationId: '',
            roomId: this.roomId,
            version: 1,
            payload: fakeSnapshotJson(roomId: this.roomId, ownerId: ownerId),
          ),
        );
      }),
    );
    return (socket: socket, events: controller.stream);
  }
}

/// 让 [roomId] 对应的房间路由能打开一个在线会话所需的 Provider 覆盖。
/// 返回类型依赖推断：riverpod 3.x 的 `Override` 是内部类型，不可显式引用。
// ignore: strict_top_level_inference
roomSessionOverrides({
  required String roomId,
  String myUserId = 'user_me',
  String roomName = '测试房间',
  FakeRoomSocketConnector? socketConnector,
}) {
  final connector =
      socketConnector ??
      FakeRoomSocketConnector(roomId: roomId, ownerId: myUserId);
  return [
    cloudSessionProvider.overrideWithValue(fakeCloudSessionClient(myUserId)),
    roomHubStoreProvider.overrideWithValue(
      FakeRoomHubStore([
        RecentRoomRef(
          roomId: roomId,
          name: roomName,
          partition: 'http://localhost:8090/:$myUserId',
          lastSeenAt: DateTime.now(),
        ),
      ]),
    ),
    roomsRestClientProvider.overrideWithValue(
      FakeRoomsRestClient(roomId: roomId, ownerId: myUserId, name: roomName),
    ),
    roomSocketConnectorProvider.overrideWithValue(connector.connect),
  ];
}
