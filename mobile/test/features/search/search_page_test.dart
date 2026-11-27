import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/search/presentation/search_notifier.dart';
import 'package:noramusic/features/search/presentation/search_page.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

class _TestLibrary extends LibraryNotifier {
  @override
  PageState<void> build() => const PageContent(null);
}

final class _FakeSearchRepository implements MusicCatalogRepository {
  final List<SearchRequest> requests = [];

  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    searchTypes: const {
      SearchType.track,
      SearchType.artist,
      SearchType.playlist,
    },
  );

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    requests.add(request);
    return CatalogSearchPage(
      query: request.query,
      source: request.source,
      pageInfo: const PageInfo(
        page: 1,
        pageSize: 20,
        total: 1,
        hasMore: false,
      ),
      tracks: request.type == SearchType.track
          ? [
              Track(
                key: SongKey(
                  sourceCode: SourceCode.kw,
                  remoteSongId: 'track-1',
                ),
                title: '${request.query} - 单曲结果',
                artists: const [ArtistRef(name: '测试歌手')],
                sourceLabel: 'kw',
                createdAt: DateTime.utc(2026),
                updatedAt: DateTime.utc(2026),
              ),
            ]
          : const [],
      artists: request.type == SearchType.artist
          ? [
              ArtistRef(
                remoteId: 'artist-1',
                name: '${request.query} - 歌手结果',
                sourceCode: SourceCode.kw,
              ),
            ]
          : const [],
      playlists: request.type == SearchType.playlist
          ? [
              Playlist(
                id: 'playlist-1',
                kind: PlaylistKind.remote,
                title: '${request.query} - 歌单结果',
                sourceCode: SourceCode.kw,
                createdAt: DateTime.utc(2026),
                updatedAt: DateTime.utc(2026),
              ),
            ]
          : const [],
      fetchedAt: DateTime.utc(2026),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used');
}

Widget _buildTestApp({
  required LibraryPersistence persistence,
  required _FakeSearchRepository repository,
  bool dark = false,
  double textScale = 1.0,
  String? initialQuery,
}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  final router = GoRouter(
    initialLocation: '/search',
    routes: [
      GoRoute(
        path: '/search',
        builder: (context, state) => SearchPage(initialQuery: initialQuery),
      ),
      GoRoute(
        path: '/discover',
        builder: (context, state) => const Scaffold(body: Text('discover')),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      libraryPersistenceProvider.overrideWithValue(persistence),
      musicCatalogRepositoryProvider.overrideWithValue(repository),
      libraryProvider.overrideWith(_TestLibrary.new),
    ],
    child: MaterialApp.router(
      theme: ThemeData(
        brightness: tokens.brightness,
        useMaterial3: true,
        extensions: [tokens],
      ),
      builder: (context, child) {
        final data = MediaQuery.of(context);
        return MediaQuery(
          data: data.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      routerConfig: router,
    ),
  );
}

Future<void> _pumpUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  testWidgets(
    'initial state renders history pills, single delete, clear dialog, and 10 hot search ranks',
    (tester) async {
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      await persistence.write('search-history', {
        'version': 1,
        'queries': ['西游记', '与天齐'],
      });
      final repo = _FakeSearchRepository();

      await tester.pumpWidget(
        _buildTestApp(persistence: persistence, repository: repo),
      );
      await _pumpUi(tester);

      expect(find.text('搜索历史'), findsOneWidget);
      expect(find.text('西游记'), findsOneWidget);
      expect(find.text('与天齐'), findsOneWidget);
      expect(find.text('热门搜索'), findsOneWidget);
      expect(find.text('实时热榜'), findsOneWidget);

      for (final word in hotSearchWords) {
        expect(find.byKey(ValueKey('hot-search-${word.query}')), findsOneWidget);
      }

      // Single-item delete removes the first history tag.
      await tester.tap(find.byTooltip('删除记录').first);
      await _pumpUi(tester);
      expect(find.text('西游记'), findsNothing);
      expect(find.text('与天齐'), findsOneWidget);

      // Clear history opens confirmation dialog and empties history on confirm.
      await tester.tap(find.text('清空'));
      await _pumpUi(tester);
      expect(find.text('清空搜索历史？'), findsOneWidget);

      await tester.tap(find.text('清空').last);
      await _pumpUi(tester);
      expect(find.text('搜索历史'), findsNothing);
      expect(find.text('与天齐'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'suggestions fill input without submitting and result state switches segments cleanly',
    (tester) async {
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      final repo = _FakeSearchRepository();

      await tester.pumpWidget(
        _buildTestApp(persistence: persistence, repository: repo),
      );
      await _pumpUi(tester);

      await tester.enterText(find.byType(TextField), '周');
      await _pumpUi(tester);

      expect(
        find.byKey(const ValueKey('search-suggestion-周')),
        findsOneWidget,
      );
      expect(find.text('搜索「周」'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('search-suggestion-周杰伦')),
        findsOneWidget,
      );

      // Fill input button updates text to '周杰伦' without submitting.
      await tester.tap(find.byTooltip('填入搜索框').first);
      await _pumpUi(tester);

      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.controller?.text, '周杰伦');
      expect(repo.requests, isEmpty);

      // Submit via search button transitions to result state with sticky segment bar.
      await tester.tap(find.byTooltip('搜索'));
      await _pumpUi(tester);

      expect(find.text('单曲'), findsOneWidget);
      expect(find.text('歌手'), findsOneWidget);
      expect(find.text('歌单'), findsOneWidget);
      expect(repo.requests.last.query, '周杰伦');
      expect(repo.requests.last.type, SearchType.track);

      // Switch to artist and playlist segments.
      await tester.tap(find.text('歌手'));
      await _pumpUi(tester);
      expect(repo.requests.last.type, SearchType.artist);

      await tester.tap(find.text('歌单'));
      await _pumpUi(tester);
      expect(repo.requests.last.type, SearchType.playlist);

      // Clear input returns to initial state.
      await tester.tap(find.byTooltip('清空输入'));
      await _pumpUi(tester);
      expect(find.text('热门搜索'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'renders cleanly in dark mode, 1.6x text scale, and 812x375 landscape without overflow',
    (tester) async {
      final scenarios = <({bool dark, Size size, double textScale})>[
        (dark: false, size: const Size(375, 812), textScale: 1.0),
        (dark: true, size: const Size(375, 812), textScale: 1.6),
        (dark: true, size: const Size(812, 375), textScale: 1.0),
      ];

      for (final scenario in scenarios) {
        await tester.binding.setSurfaceSize(scenario.size);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final persistence = LibraryPersistence();
        addTearDown(persistence.dispose);
        await persistence.write('search-history', {
          'version': 1,
          'queries': ['西游记', '晴天'],
        });
        final repo = _FakeSearchRepository();

        await tester.pumpWidget(
          _buildTestApp(
            persistence: persistence,
            repository: repo,
            dark: scenario.dark,
            textScale: scenario.textScale,
          ),
        );
        await _pumpUi(tester);

        expect(find.text('热门搜索'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
