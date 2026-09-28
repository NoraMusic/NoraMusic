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

final cloudSessionStoreProvider = Provider<CloudSessionStore>(
  (ref) => FileCloudSessionStore('cloud_session.json'),
);

final cloudSessionProvider = Provider<CloudSessionClient>((ref) {
  final session = RoomCloudSession(
    ref.watch(cloudRepositoryProvider),
    ref.watch(cloudHttpTransportProvider),
  );
  ref.onDispose(session.dispose);
  return session;
});

final roomsRestClientProvider = Provider<RoomsRestClient>(
  (ref) => RoomsRestClient(ref.watch(cloudSessionProvider)),
);

final roomSocketConnectorProvider = Provider<RoomSocketConnector>(
  (ref) => ioRoomSocketConnector(ref.watch(cloudSessionProvider)),
);

final roomHubStoreProvider = Provider<RoomHubStore>(
  (ref) => FileRoomHubStore('together_hub.json'),
);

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
