import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/services/lx_runtime_gateway.dart';
import 'package:noramusic/infrastructure/lx/pigeon_lx_runtime_gateway.dart';

/// 具体实现，持有 Pigeon 通道与事件订阅，随容器释放。
final pigeonLxRuntimeGatewayProvider = Provider<PigeonLxRuntimeGateway>((ref) {
  final gateway = PigeonLxRuntimeGateway();
  ref.onDispose(gateway.dispose);
  return gateway;
});

/// domain 只依赖抽象 [LxRuntimeGateway]。
final lxRuntimeGatewayProvider = Provider<LxRuntimeGateway>(
  (ref) => ref.watch(pigeonLxRuntimeGatewayProvider),
);
