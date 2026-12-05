import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_mapper.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_http_transport.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_discovery_catalog.dart';
import 'package:noramusic/data/catalog/adapters/kg/kugou_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/tx/tencent_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/wy/netease_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/mg/migu_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/qs/qishui_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';
import 'package:noramusic/data/catalog/platform_registry_impl.dart';
import 'package:noramusic/data/repositories/music_catalog_repository_impl.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/music_platform_registry.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';
import 'package:path_provider/path_provider.dart';

final demoPlaybackResolverProvider = Provider<DemoPlaybackResolver>(
  (ref) => DemoPlaybackResolver(
    cacheDirectory: getTemporaryDirectory,
    enabled: iosMockCatalogEnabled,
  ),
);

/// 已注册的平台策略。
///
/// 只注册已接入的目录平台，脚本激活与目录浏览相互独立。
final musicPlatformStrategiesProvider = Provider<List<MusicPlatformStrategy>>((
  ref,
) {
  final scheduler = ref.watch(platformRequestSchedulerProvider);
  final cache = ref.watch(platformCacheRepositoryProvider);

  /// 为各平台构建"缓存层 + HTTP 层"组合的目录传输通道，并登记释放客户端。
  CatalogTransport transport(
    String platform,
    Set<String> hosts, {
    Map<String, String> headers = const {},
    String Function(Uint8List)? decodeBody,
  }) {
    final client = CatalogHttpClient(scheduler: scheduler, allowedHosts: hosts);
    ref.onDispose(client.close);
    return CachedCatalogTransport(
      platform: platform,
      http: client,
      cache: cache,
      headers: headers,
      decodeBody: decodeBody,
      version: 'catalog-cover-3',
    );
  }

  final http = CatalogHttpClient(
    scheduler: scheduler,
    allowedHosts: KwHttpTransport.hosts,
  );
  ref.onDispose(http.close);
  final mapper = KwCatalogJsonMapper();
  return [
    KwCatalogAdapter(
      transport: KwHttpTransport(http: http, cache: cache, mapper: mapper),
      mapper: mapper,
      discovery: KwDiscoveryCatalog(
        CachedCatalogTransport(
          platform: 'kw',
          http: http,
          cache: cache,
          version: 'discovery-cover-3',
        ),
        mapper,
      ),
    ),
    KugouCatalogAdapter(
      transport('kg', KugouCatalogAdapter.hosts),
      playlistTransport: transport(
        'kg',
        KugouCatalogAdapter.hosts,
        headers: KugouCatalogAdapter.playlistHeaders,
      ),
    ),
    TencentCatalogAdapter(
      transport(
        'tx',
        TencentCatalogAdapter.hosts,
        headers: TencentCatalogAdapter.headers,
      ),
    ),
    NeteaseCatalogAdapter(transport('wy', NeteaseCatalogAdapter.hosts)),
    MiguCatalogAdapter(transport('mg', MiguCatalogAdapter.hosts)),
    QishuiCatalogAdapter(
      transport(
        'qs',
        QishuiCatalogAdapter.hosts,
        headers: const {'User-Agent': 'Mozilla/5.0'},
        decodeBody: QishuiCatalogAdapter.decodeMetadata,
      ),
    ),
    if (isIOS && iosMockCatalogEnabled) DemoCatalog(),
  ];
});

/// 平台注册表：按 SourceCode 查找已注册的目录策略。
final musicPlatformRegistryProvider = Provider<MusicPlatformRegistry>(
  (ref) => PlatformRegistry(ref.watch(musicPlatformStrategiesProvider)),
);

/// 云目录仓库入口，供上层通过注册表按平台分发目录请求。
final musicCatalogRepositoryProvider = Provider<MusicCatalogRepository>(
  (ref) => MusicCatalogRepositoryImpl(
    registry: ref.watch(musicPlatformRegistryProvider),
  ),
);
