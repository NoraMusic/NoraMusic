import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/platform_registry_impl.dart';
import 'package:noramusic/data/repositories/music_catalog_repository_impl.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';

import '../../support/catalog_test_doubles.dart';

void main() {
  final kg = SourceCode('kg');

  late RecordingPlatformStrategy kwStrategy;
  late RecordingPlatformStrategy kgStrategy;
  late MusicCatalogRepository repository;

  setUp(() {
    kwStrategy = RecordingPlatformStrategy(platform: SourceCode.kw);
    kgStrategy = RecordingPlatformStrategy(platform: kg);
    repository = MusicCatalogRepositoryImpl(
      registry: PlatformRegistry([kwStrategy, kgStrategy]),
    );
  });

  CatalogException expectCatalogUnsupported(Object? error) {
    expect(error, isA<CatalogException>());
    final catalogError = (error as CatalogException).error;
    expect(catalogError.code, ErrorCodes.catalogUnsupported);
    expect(catalogError.retryable, isFalse);
    return error;
  }

  group('统一委托', () {
    test('各动作委托给来源平台策略，页面看不到平台分支', () async {
      await repository.search(
        SearchRequest(query: '受控测试', source: SourceCode.kw),
        scope: testScope(),
      );
      await repository.recommendedPlaylists(
        CatalogListRequest(source: SourceCode.kw, page: PageRequest()),
        scope: testScope(),
      );
      await repository.playlist(
        const CatalogEntityKey(
          source: SourceCode.kw,
          remoteId: 'digest-8__7001',
          kind: CatalogEntityKind.playlist,
        ),
        scope: testScope(),
      );
      await repository.playlistTracks(
        const CatalogEntityKey(
          source: SourceCode.kw,
          remoteId: 'digest-8__7001',
          kind: CatalogEntityKind.playlist,
        ),
        PageRequest(page: 2),
        scope: testScope(),
      );
      await repository.trackDetails(
        SongKey(sourceCode: SourceCode.kw, remoteSongId: '100001'),
        scope: testScope(),
      );

      expect(kwStrategy.calls, [
        CatalogOperation.search,
        CatalogOperation.recommendedPlaylists,
        CatalogOperation.playlist,
        CatalogOperation.playlistTracks,
        CatalogOperation.trackDetails,
      ]);
      expect(kgStrategy.calls, isEmpty);
      expect(kwStrategy.lastSearch!.query, '受控测试');
      expect(kwStrategy.lastPage!.page, 2);
    });

    test('请求按 SongKey 的来源路由到对应策略', () async {
      await repository.trackDetails(
        SongKey(sourceCode: kg, remoteSongId: 'kg-9'),
        scope: testScope(),
      );

      expect(kwStrategy.calls, isEmpty);
      expect(kgStrategy.calls, [CatalogOperation.trackDetails]);
    });

    test('分页参数原样下传，仓储不重算线协议页', () async {
      await repository.playlistTracks(
        const CatalogEntityKey(
          source: SourceCode.kw,
          remoteId: 'digest-8__7001',
          kind: CatalogEntityKind.playlist,
        ),
        PageRequest(page: 3, pageSize: 50),
        scope: testScope(),
      );

      expect(kwStrategy.lastPage!.page, 3);
      expect(kwStrategy.lastPage!.pageSize, 50);
    });

    test('能力查询透传注册表结果', () {
      expect(repository.capabilities(SourceCode.kw), kwStrategy.capabilities);
      expect(repository.capabilities(kg), kgStrategy.capabilities);
    });
  });

  group('未知能力', () {
    test('未注册平台返回 CatalogUnsupported，不伪装成空结果', () async {
      final unregistered = MusicCatalogRepositoryImpl(
        registry: PlatformRegistry([kwStrategy]),
      );

      await expectLater(
        unregistered.search(
          SearchRequest(query: '受控测试', source: kg),
          scope: testScope(),
        ),
        throwsA(
          predicate<Object?>((error) {
            expectCatalogUnsupported(error);
            expect(
              (error! as CatalogException).error.fieldErrors['platform'],
              kg.value,
            );
            return true;
          }),
        ),
      );
      expect(kgStrategy.calls, isEmpty);
    });

    test('未注册平台的能力查询返回全 false，不抛异常', () {
      final capabilities = MusicCatalogRepositoryImpl(
        registry: PlatformRegistry([kwStrategy]),
      ).capabilities(kg);

      expect(capabilities.sourceCode, kg);
      expect(capabilities.searchTypes, isEmpty);
      expect(capabilities.recommendedPlaylists, isFalse);
      expect(capabilities.playlistTracks, isFalse);
      expect(capabilities.trackDetails, isFalse);
      expect(capabilities.lyrics, isFalse);
      expect(capabilities.cover, isFalse);
    });

    test('已注册但未接入的能力返回 CatalogUnsupported', () async {
      await expectLater(
        repository.artist(
          const CatalogEntityKey(
            source: SourceCode.kw,
            remoteId: 'a1',
            kind: CatalogEntityKind.artist,
          ),
          scope: testScope(),
        ),
        throwsA(isA<CatalogException>()),
      );
      await expectLater(
        repository.charts(
          CatalogListRequest(source: SourceCode.kw, page: PageRequest()),
          scope: testScope(),
        ),
        throwsA(isA<CatalogException>()),
      );
      await expectLater(
        repository.lyrics(fakeTrack(), scope: testScope()),
        throwsA(isA<CatalogException>()),
      );
      await expectLater(
        repository.cover(fakeTrack(), scope: testScope()),
        throwsA(isA<CatalogException>()),
      );
      expect(kwStrategy.calls, isEmpty);
    });

    test('未接入的搜索类型返回 CatalogUnsupported', () async {
      await expectLater(
        repository.search(
          SearchRequest(
            query: '受控测试',
            source: SourceCode.kw,
            type: SearchType.playlist,
          ),
          scope: testScope(),
        ),
        throwsA(
          predicate<Object?>((error) {
            expectCatalogUnsupported(error);
            expect(
              (error! as CatalogException).error.fieldErrors['operation'],
              CatalogOperation.search.name,
            );
            return true;
          }),
        ),
      );
      expect(kwStrategy.calls, isEmpty);
    });

    test('实体类型不匹配是调用错误，不是能力问题', () async {
      await expectLater(
        repository.playlist(
          const CatalogEntityKey(
            source: SourceCode.kw,
            remoteId: 'a1',
            kind: CatalogEntityKind.artist,
          ),
          scope: testScope(),
        ),
        throwsFormatException,
      );
      await expectLater(
        repository.album(
          const CatalogEntityKey(
            source: SourceCode.kw,
            remoteId: 'a1',
            kind: CatalogEntityKind.artist,
          ),
          scope: testScope(),
        ),
        throwsFormatException,
      );
      expect(kwStrategy.calls, isEmpty);
    });
  });

  group('失败语义', () {
    test('策略故障原样上抛，不被吞成空列表', () async {
      kwStrategy.failure = AppError(
        code: ErrorCodes.catalogUnavailable,
        message: 'kw 平台请求失败',
        kind: AppErrorKind.network,
        retryable: true,
      );

      await expectLater(
        repository.search(
          SearchRequest(query: '受控测试', source: SourceCode.kw),
          scope: testScope(),
        ),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.error.code,
            'code',
            ErrorCodes.catalogUnavailable,
          ),
        ),
      );
      await expectLater(
        repository.recommendedPlaylists(
          CatalogListRequest(source: SourceCode.kw, page: PageRequest()),
          scope: testScope(),
        ),
        throwsA(isA<CatalogException>()),
      );
      expect(kwStrategy.calls, [
        CatalogOperation.search,
        CatalogOperation.recommendedPlaylists,
      ]);
    });

    test('schema 变化是结构化错误，不是空成功', () async {
      kwStrategy.failure = AppError(
        code: ErrorCodes.catalogSchemaChanged,
        message: 'kw 响应结构变化',
        kind: AppErrorKind.validation,
        retryable: false,
      );

      await expectLater(
        repository.trackDetails(
          SongKey(sourceCode: SourceCode.kw, remoteSongId: '100001'),
          scope: testScope(),
        ),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.error.retryable,
            'retryable',
            isFalse,
          ),
        ),
      );
    });
  });

  group('策略可替换', () {
    test('换掉 kw 策略后仓储与页面契约不变', () async {
      final replacement = RecordingPlatformStrategy(platform: SourceCode.kw);
      final swapped = MusicCatalogRepositoryImpl(
        registry: PlatformRegistry([replacement]),
      );

      final page = await swapped.search(
        SearchRequest(query: '受控测试', source: SourceCode.kw),
        scope: testScope(),
      );

      expect(page.tracks, hasLength(1));
      expect(replacement.calls, [CatalogOperation.search]);
      expect(kwStrategy.calls, isEmpty);
      expect(swapped, isA<MusicCatalogRepository>());
    });

    test('同一平台重复注册是组装错误', () {
      expect(
        () => PlatformRegistry([kwStrategy, kwStrategy]),
        returnsNormally,
      );
      expect(
        () => PlatformRegistry([
          kwStrategy,
          RecordingPlatformStrategy(platform: SourceCode.kw),
        ]),
        throwsArgumentError,
      );
    });

    test('注册表暴露已注册来源，供设置页展示', () {
      final registry = PlatformRegistry([kwStrategy, kgStrategy]);

      expect(registry.registeredSources.toSet(), {SourceCode.kw, kg});
      expect(registry.isRegistered(SourceCode.kw), isTrue);
      expect(registry.isRegistered(SourceCode('mg')), isFalse);
      expect(registry.find(SourceCode.kw), isA<MusicPlatformStrategy>());
      expect(
        () => registry.pageRulesFor(SourceCode.kw, CatalogOperation.artist),
        throwsA(isA<CatalogException>()),
      );
    });
  });
}
