import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/music_platform_registry.dart';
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

final class _TestPlatformRegistry implements MusicPlatformRegistry {
  @override
  Iterable<SourceCode> get registeredSources => const [SourceCode.kw];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used');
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
  bool disableAnimations = false,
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
      musicPlatformRegistryProvider.overrideWithValue(_TestPlatformRegistry()),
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
          data: data.copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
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
    'result segments keep a compact track and move the thumb between centered labels',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      final repo = _FakeSearchRepository();
      await tester.pumpWidget(
        _buildTestApp(
          persistence: persistence,
          repository: repo,
          initialQuery: '周杰伦',
        ),
      );
      await _pumpUi(tester);

      final track = find.byKey(const ValueKey('search-segment-track'));
      final thumb = find.byKey(const ValueKey('search-segment-thumb'));
      final trackRect = tester.getRect(track);
      final thumbRect = tester.getRect(thumb);
      final trackStyle =
          tester.widget<DecoratedBox>(track).decoration as BoxDecoration;
      final thumbStyle =
          tester.widget<DecoratedBox>(thumb).decoration as BoxDecoration;
      expect(trackRect.height, 40);
      expect(trackStyle.color!.a, closeTo(0.05, 0.001));
      expect(trackStyle.boxShadow, isNull);
      expect(thumbStyle.color, Colors.white);
      expect(thumbStyle.boxShadow, hasLength(1));
      final shadow = thumbStyle.boxShadow!.single;
      expect(shadow.blurRadius, 6);
      expect(shadow.offset, const Offset(0, 2));
      expect(shadow.color.a, closeTo(0.06, 0.001));
      expect(thumbRect.top - trackRect.top, 4);
      expect(trackRect.bottom - thumbRect.bottom, 4);
      expect(thumbRect.left - trackRect.left, 4);
      expect(
        (tester.getCenter(find.text('单曲')) - thumbRect.center).distance,
        lessThan(0.001),
      );
      final tapTarget = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == '单曲',
      );
      expect(tester.getSize(tapTarget).height, greaterThanOrEqualTo(48));
      final revealClip = find
          .ancestor(of: thumb, matching: find.byType(ClipRect))
          .first;
      expect(tester.widget<ClipRect>(revealClip).clipBehavior, Clip.none);

      final artistCenter = tester.getCenter(find.text('歌手'));
      await tester.tap(find.text('歌手'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester.getCenter(thumb).dx,
        inExclusiveRange(thumbRect.center.dx, artistCenter.dx),
      );
      await _pumpUi(tester);
      expect(
        (tester.getCenter(thumb) - artistCenter).distance,
        lessThan(0.001),
      );
      expect(repo.requests.last.type, SearchType.artist);

      await tester.tap(find.text('歌单'));
      await _pumpUi(tester);
      expect(trackRect.right - tester.getRect(thumb).right, closeTo(4, 0.001));
      expect(repo.requests.last.type, SearchType.playlist);
    },
  );

  testWidgets(
    'search transitions keep the editor and exclude outgoing controls',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      final repo = _FakeSearchRepository();

      await tester.pumpWidget(
        _buildTestApp(persistence: persistence, repository: repo, dark: true),
      );
      await _pumpUi(tester);

      final field = find.byType(TextField);
      final editor = find.byType(EditableText);
      final editorState = tester.state<EditableTextState>(editor);
      final focus = tester.widget<TextField>(field).focusNode!;
      final emptyWidth = tester.getSize(field).width;
      double headerHeight() => tester
          .widget<ImmersiveGlassAppBar>(find.byType(ImmersiveGlassAppBar))
          .toolbarHeight!;
      final initialHeight = headerHeight();

      await tester.enterText(field, '周');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final revealingWidth = tester.getSize(field).width;
      final hotWord = find.byKey(const ValueKey('hot-search-周杰伦'));
      expect(revealingWidth, lessThan(emptyWidth));
      expect(hotWord, findsOneWidget);
      expect(hotWord.hitTestable(), findsNothing);
      await _pumpUi(tester);
      expect(tester.getSize(field).width, lessThan(revealingWidth));

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(headerHeight(), greaterThan(initialHeight));
      expect(focus.hasFocus, isFalse);
      expect(tester.state<EditableTextState>(editor), same(editorState));

      // Reverse the segment reveal while it is still moving.
      final clear = find.byTooltip('清空输入');
      await tester.tap(clear);
      await tester.pump();
      expect(clear.hitTestable(), findsNothing);
      expect(find.text('单曲').hitTestable(), findsNothing);
      expect(focus.hasFocus, isTrue);
      expect(tester.state<EditableTextState>(editor), same(editorState));

      await _pumpUi(tester);
      expect(headerHeight(), initialHeight);
      expect(tester.getSize(field).width, emptyWidth);
      expect(clear, findsNothing);
      expect(hotWord.hitTestable(), findsOneWidget);
      expect(repo.requests.last.query, '周');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion switches search panes immediately', (
    tester,
  ) async {
    final persistence = LibraryPersistence();
    addTearDown(persistence.dispose);
    await tester.pumpWidget(
      _buildTestApp(
        persistence: persistence,
        repository: _FakeSearchRepository(),
        disableAnimations: true,
      ),
    );
    await _pumpUi(tester);

    await tester.enterText(find.byType(TextField), '晴天');
    await tester.pump();
    expect(find.text('热门搜索'), findsNothing);
    expect(find.byTooltip('清空输入').hitTestable(), findsOneWidget);

    await tester.tap(find.byTooltip('搜索'));
    await tester.pump();
    expect(find.text('搜索「晴天」'), findsNothing);
    expect(find.text('单曲').hitTestable(), findsOneWidget);

    await tester.tap(find.byTooltip('清空输入'));
    await tester.pump();
    expect(find.text('单曲'), findsNothing);
    expect(find.byTooltip('清空输入'), findsNothing);
    expect(find.text('热门搜索'), findsOneWidget);
  });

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

        await tester.enterText(find.byType(TextField), '晴天');
        await _pumpUi(tester);
        await tester.tap(find.byTooltip('搜索'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull);
        await _pumpUi(tester);
        expect(find.text('单曲').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
