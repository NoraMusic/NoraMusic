import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

class _RecordingPlayerNotifier extends PlayerNotifier {
  final List<List<Track>> queuedLists = [];
  final List<Track> playedTracks = [];

  @override
  PlayerState build() => const PlayerState();

  @override
  Future<void> playCatalogQueue(
    List<Track> tracks, {
    Track? startTrack,
    bool offlineOnly = false,
  }) async {
    queuedLists.add(tracks);
  }

  @override
  Future<void> playCatalogTrack(
    Track track, {
    String? roomId,
    bool continuingFailureChain = false,
    PlaybackPreparation? prepared,
    bool offlineOnly = false,
  }) async {
    playedTracks.add(track);
  }
}

class _TestLibrary extends LibraryNotifier {
  @override
  PageState<void> build() => const PageContent(null);
}

final class _FakeChartsRepository implements MusicCatalogRepository {
  _FakeChartsRepository({
    this.initialCharts,
    this.refreshedCharts,
    this.previewReady,
  });

  final Future<void>? initialCharts;
  final Future<void>? refreshedCharts;
  final Future<void>? previewReady;

  static final _chart = Playlist(
    id: 'chart-93',
    kind: PlaylistKind.remote,
    title: '酷我飙升榜',
    sourceCode: SourceCode.kw,
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  static final _tracks = [
    Track(
      key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'song_1'),
      title: '月亮替我望着你',
      artists: const [ArtistRef(name: '任夏')],
      sourceLabel: 'kw',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ),
    Track(
      key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'song_2'),
      title: '大梦归',
      artists: const [ArtistRef(name: '周深')],
      sourceLabel: 'kw',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ),
    Track(
      key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'song_3'),
      title: 'Sold Out',
      artists: const [ArtistRef(name: 'Hawk Nelson')],
      sourceLabel: 'kw',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ),
    for (var i = 4; i <= 10; i++)
      Track(
        key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'song_$i'),
        title: '榜单歌曲 $i',
        artists: const [ArtistRef(name: '测试歌手')],
        sourceLabel: 'kw',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
  ];

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    final pending = scope.forceRefresh ? refreshedCharts : initialCharts;
    if (pending != null) await pending;
    return CatalogPage(
      items: [_chart],
      pageInfo: const PageInfo(page: 1, pageSize: 3, total: 1, hasMore: false),
      fetchedAt: DateTime.utc(2026),
    );
  }

  @override
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    if (previewReady case final pending?) await pending;
    final items = _tracks.take(page.pageSize).toList();
    return CatalogPage(
      items: items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: _tracks.length,
        hasMore: items.length < _tracks.length,
      ),
      fetchedAt: DateTime.utc(2026),
    );
  }

  @override
  CatalogCapabilities capabilities(SourceCode source) =>
      CatalogCapabilities(sourceCode: source, charts: true);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used');
}

Widget _wrap({
  required bool dark,
  required _RecordingPlayerNotifier player,
  required List<String> navigatedRoutes,
  _FakeChartsRepository? repository,
  double textScale = 1.0,
}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: CatalogChartsSliver(query: chartsQuery('kw')),
                ),
              ],
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/playlist/:id',
        builder: (context, state) {
          navigatedRoutes.add(state.uri.toString());
          return Scaffold(
            body: Center(child: Text('playlist:${state.pathParameters['id']}')),
          );
        },
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      musicCatalogRepositoryProvider.overrideWithValue(
        repository ?? _FakeChartsRepository(),
      ),
      playerProvider.overrideWith(() => player),
      libraryProvider.overrideWith(_TestLibrary.new),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
    ),
  );
}

void main() {
  testWidgets(
    'charts and previews show skeletons until data arrives and keep rows on refresh',
    (tester) async {
      final first = Completer<void>();
      final refresh = Completer<void>();
      final preview = Completer<void>();
      await tester.pumpWidget(
        _wrap(
          dark: false,
          player: _RecordingPlayerNotifier(),
          navigatedRoutes: [],
          repository: _FakeChartsRepository(
            initialCharts: first.future,
            refreshedCharts: refresh.future,
            previewReady: preview.future,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(ChartCardSkeleton), findsNWidgets(3));

      first.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(ChartCardSkeleton), findsNothing);
      expect(find.byType(ChartPreviewSkeleton), findsOneWidget);

      preview.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final track = find.text('大梦归 - 周深', findRichText: true);
      expect(track, findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(CatalogChartsSliver)),
      );
      final refreshing = container
          .read(catalogFeedProvider(chartsQuery('kw')).notifier)
          .refresh();
      await tester.pump(const Duration(milliseconds: 100));
      expect(track, findsOneWidget);
      expect(find.byType(ChartCardSkeleton), findsNothing);
      expect(find.byType(ChartPreviewSkeleton), findsNothing);
      refresh.complete();
      await refreshing;
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'renders compact single-line chart rows without overflow at large text scale',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final dark in [false, true]) {
        final player = _RecordingPlayerNotifier();
        final navigatedRoutes = <String>[];
        await tester.pumpWidget(
          _wrap(
            dark: dark,
            player: player,
            navigatedRoutes: navigatedRoutes,
            textScale: 1.6,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('酷我飙升榜'), findsWidgets);
        expect(find.text('1'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('月亮替我望着你 - 任夏', findRichText: true), findsOneWidget);
        expect(find.text('大梦归 - 周深', findRichText: true), findsOneWidget);
        expect(
          find.text('Sold Out - Hawk Nelson', findRichText: true),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('更多操作'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'plays chart queue from poster play button without navigating, supports track tap/long-press and card navigation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final player = _RecordingPlayerNotifier();
      final navigatedRoutes = <String>[];
      await tester.pumpWidget(
        _wrap(dark: false, player: player, navigatedRoutes: navigatedRoutes),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.bySemanticsLabel('播放酷我飙升榜'));
      await tester.pumpAndSettle();

      expect(player.queuedLists, hasLength(1));
      expect(player.queuedLists.single, hasLength(10));
      expect(player.queuedLists.single.first.title, '月亮替我望着你');
      expect(navigatedRoutes, isEmpty);

      await tester.tap(find.text('大梦归 - 周深', findRichText: true));
      await tester.pump();
      expect(player.playedTracks, hasLength(1));
      expect(player.playedTracks.single.title, '大梦归');
      expect(navigatedRoutes, isEmpty);

      await tester.longPress(find.text('大梦归 - 周深', findRichText: true));
      await tester.pumpAndSettle();
      expect(find.text('加入歌单'), findsOneWidget);

      await tester.tapAt(const Offset(180, 16));
      await tester.pumpAndSettle();

      await tester.tap(find.text('酷我飙升榜').first);
      await tester.pumpAndSettle();
      expect(navigatedRoutes, ['/playlist/kw%3Achart-93']);
    },
  );
}
