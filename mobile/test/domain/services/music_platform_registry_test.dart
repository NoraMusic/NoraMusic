import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/platform_registry_impl.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/song_key.dart';

import '../../support/catalog_test_doubles.dart';

void main() {
  final kw = SourceCode.kw;
  final kg = SourceCode('kg');

  group('PlatformRegistry 注册与查找', () {
    test('按 SourceCode 查找已注册策略', () {
      final strategy = RecordingPlatformStrategy(platform: kw);
      final registry = PlatformRegistry([strategy]);

      expect(registry.isRegistered(kw), isTrue);
      expect(registry.find(kw), same(strategy));
      expect(registry.require(kw), same(strategy));
      expect(registry.registeredSources, [kw]);
      expect(registry.find(kg), isNull);
      expect(registry.isRegistered(kg), isFalse);
    });

    test('SourceCode 相等即命中，不依赖实例同一性', () {
      final registry = PlatformRegistry([
        RecordingPlatformStrategy(platform: SourceCode('kg')),
      ]);

      expect(registry.isRegistered(SourceCode('kg')), isTrue);
    });

    test('同一平台重复注册是组装错误', () {
      expect(
        () => PlatformRegistry([
          RecordingPlatformStrategy(platform: kw),
          RecordingPlatformStrategy(platform: kw),
        ]),
        throwsArgumentError,
      );
    });

    test('空注册表是合法状态：所有平台都未接入', () {
      final registry = PlatformRegistry(const []);

      expect(registry.registeredSources, isEmpty);
      expect(registry.capabilities(kw).searchTypes, isEmpty);
    });
  });

  group('PlatformRegistry unsupported 语义', () {
    test('未注册平台 require 抛 CatalogUnsupported，并带上平台', () {
      final registry = PlatformRegistry(const []);

      expect(
        () => registry.require(kg),
        throwsA(
          isA<CatalogException>()
              .having(
                (error) => error.error.code,
                'code',
                ErrorCodes.catalogUnsupported,
              )
              .having(
                (error) => error.error.kind,
                'kind',
                AppErrorKind.unsupported,
              )
              .having(
                (error) => error.error.fieldErrors['platform'],
                'platform',
                'kg',
              ),
        ),
      );
    });

    test('未注册平台返回全 false 能力，不是空结果', () {
      final registry = PlatformRegistry(const []);
      final capabilities = registry.capabilities(kg);

      expect(capabilities.sourceCode, kg);
      expect(capabilities.searchTypes, isEmpty);
      expect(capabilities.recommendedPlaylists, isFalse);
      expect(capabilities.playlistTracks, isFalse);
      expect(capabilities.trackDetails, isFalse);
      expect(capabilities.charts, isFalse);
      expect(capabilities.lyrics, isFalse);
      expect(capabilities.cover, isFalse);
    });

    test('已注册但未接入的能力同样返回 CatalogUnsupported', () {
      final registry = PlatformRegistry([
        RecordingPlatformStrategy(platform: kw),
      ]);

      expect(registry.capabilities(kw).charts, isFalse);
      expect(
        () => registry.pageRulesFor(kw, CatalogOperation.charts),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.error.code,
            'code',
            ErrorCodes.catalogUnsupported,
          ),
        ),
      );
    });

    test('已接入能力返回该动作声明的分页规则', () {
      final strategy = RecordingPlatformStrategy(platform: kw);
      final registry = PlatformRegistry([strategy]);

      expect(
        registry.pageRulesFor(kw, CatalogOperation.search),
        same(strategy.rules),
      );
      expect(
        registry.pageRulesFor(kw, CatalogOperation.playlistTracks),
        same(strategy.rules),
      );
    });
  });

  group('CatalogOperation 能力映射', () {
    test('搜索能力取决于已声明的搜索类型集合', () {
      final trackOnly = CatalogCapabilities(
        sourceCode: kw,
        searchTypes: const {SearchType.track},
      );
      final none = CatalogCapabilities(sourceCode: kw);

      expect(CatalogOperation.search.isSupportedBy(trackOnly), isTrue);
      expect(CatalogOperation.search.isSupportedBy(none), isFalse);
    });

    test('歌手/专辑/榜单/歌词/封面分别由各自能力位决定', () {
      final capabilities = CatalogCapabilities(
        sourceCode: kw,
        playlistTracks: true,
        trackDetails: true,
        albumDetails: true,
        lyrics: true,
      );

      expect(CatalogOperation.playlist.isSupportedBy(capabilities), isTrue);
      expect(CatalogOperation.playlistTracks.isSupportedBy(capabilities), isTrue);
      expect(CatalogOperation.trackDetails.isSupportedBy(capabilities), isTrue);
      expect(CatalogOperation.album.isSupportedBy(capabilities), isTrue);
      expect(CatalogOperation.lyrics.isSupportedBy(capabilities), isTrue);
      expect(CatalogOperation.artist.isSupportedBy(capabilities), isFalse);
      expect(CatalogOperation.artistTracks.isSupportedBy(capabilities), isFalse);
      expect(CatalogOperation.albumTracks.isSupportedBy(capabilities), isFalse);
      expect(CatalogOperation.charts.isSupportedBy(capabilities), isFalse);
      expect(CatalogOperation.cover.isSupportedBy(capabilities), isFalse);
      expect(
        CatalogOperation.recommendedPlaylists.isSupportedBy(capabilities),
        isFalse,
      );
    });
  });
}
