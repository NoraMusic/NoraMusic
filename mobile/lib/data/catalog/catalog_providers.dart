import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/platform_registry_impl.dart';
import 'package:noramusic/data/repositories/music_catalog_repository_impl.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/music_platform_registry.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';

/// 已注册的平台策略。
///
/// 默认为空：目录 HTTP 传输与 kw 响应映射在 P1-04 交付，在那之前所有平台
/// 都返回 `CatalogUnsupported`，页面显示明确不可用状态而不是假数据。
/// 接入 kw 时由应用容器 override 本 provider，页面无需改动。
final musicPlatformStrategiesProvider = Provider<List<MusicPlatformStrategy>>((
  ref,
) => const []);

final musicPlatformRegistryProvider = Provider<MusicPlatformRegistry>(
  (ref) => PlatformRegistry(ref.watch(musicPlatformStrategiesProvider)),
);

final musicCatalogRepositoryProvider = Provider<MusicCatalogRepository>(
  (ref) =>
      MusicCatalogRepositoryImpl(registry: ref.watch(musicPlatformRegistryProvider)),
);
