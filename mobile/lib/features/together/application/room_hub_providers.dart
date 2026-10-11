import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/data/cloud/cloud_session_store.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/together/room_cloud_session.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/together/application/room_hub.dart';

/// 云服务基础设施 Provider。
///
/// 一起听 / 账号使用独立的传输与会话实例，与平台策略、LX 脚本、
/// 更新检查的网络栈隔离（AGENTS.md：隔离的网络客户端与凭据）。
final cloudHttpTransportProvider = Provider<CloudHttpTransport>((ref) {
  final transport = IoCloudHttpTransport();
  ref.onDispose(transport.close);
  return transport;
});

/// 云账号会话的本地持久化存储（登录态文件）。
final cloudSessionStoreProvider = Provider<CloudSessionStore>(
  (ref) => FileCloudSessionStore('cloud_session.json'),
);

/// 云端会话客户端：账号登录态与房间会话鉴权，独立于平台/LX 网络栈。
final cloudSessionProvider = Provider<CloudSessionClient>((ref) {
  final session = RoomCloudSession(
    ref.watch(cloudRepositoryProvider),
    ref.watch(cloudHttpTransportProvider),
  );
  ref.onDispose(session.dispose);
  return session;
});

/// 房间 REST 客户端：创建/加入房间、拉取全量快照等 HTTP 调用入口。
final roomsRestClientProvider = Provider<RoomsRestClient>(
  (ref) => RoomsRestClient(ref.watch(cloudSessionProvider)),
);

/// 房间 WebSocket 连接器工厂：基于当前云端会话建立实时广播通道。
final roomSocketConnectorProvider = Provider<RoomSocketConnector>(
  (ref) => ioRoomSocketConnector(ref.watch(cloudSessionProvider)),
);

/// 房间中心本地存储：持久化已加入房间的展示信息。
final roomHubStoreProvider = Provider<RoomHubStore>(
  (ref) => FileRoomHubStore('together_hub.json'),
);

/// 云端登录态流：会话数据变化时推送最新状态，供一起听入口判断是否已登录。
final roomCloudStateProvider = StreamProvider<CloudSessionData>((ref) {
  final session = ref.watch(cloudSessionProvider);
  final controller = StreamController<CloudSessionData>();
  void changed() => controller.add(session.data);
  session.addListener(changed);
  unawaited(
    session.ready.then((_) {
      if (!controller.isClosed) changed();
    }, onError: controller.addError),
  );
  ref.onDispose(() {
    session.removeListener(changed);
    unawaited(controller.close());
  });
  return controller.stream;
});
