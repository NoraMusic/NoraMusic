import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/features/discover/presentation/discover_page.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/profile/presentation/profile_page.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

final class _StubCatalogRepository implements MusicCatalogRepository {
  static final _now = DateTime.utc(2026);

  static final _playlists = [
    Playlist(
      id: 'p1',
      title: '深夜治愈歌单精选合集一二三四五六七八九十',
      kind: PlaylistKind.publicRecommendation,
      createdAt: _now,
      updatedAt: _now,
    ),
    Playlist(
      id: 'p2',
      title: '午后轻爵士',
      kind: PlaylistKind.publicRecommendation,
      createdAt: _now,
      updatedAt: _now,
    ),
    Playlist(
      id: 'p3',
      title: '城市漫游电台',
      kind: PlaylistKind.publicRecommendation,
      createdAt: _now,
      updatedAt: _now,
    ),
    Playlist(
      id: 'p4',
      title: '独立民谣推荐',
      kind: PlaylistKind.publicRecommendation,
      createdAt: _now,
      updatedAt: _now,
    ),
    Playlist(
      id: 'p5',
      title: '华语金曲榜',
      kind: PlaylistKind.publicRecommendation,
      createdAt: _now,
      updatedAt: _now,
    ),
  ];

  static final _chartTracks = [
    Track(
      key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 't1'),
      title: '晴天 (Live)',
      artists: const [ArtistRef(name: '周杰伦')],
      duration: const Duration(minutes: 4, seconds: 29),
      sourceLabel: 'kw',
      createdAt: _now,
      updatedAt: _now,
    ),
    Track(
      key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 't2'),
      title: 'Dear John',
      artists: const [ArtistRef(name: 'Taylor Swift')],
      duration: const Duration(minutes: 6, seconds: 43),
      sourceLabel: 'kw',
      createdAt: _now,
      updatedAt: _now,
    ),
    Track(
      key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 't3'),
      title: '夜曲',
      artists: const [ArtistRef(name: '周杰伦')],
      duration: const Duration(minutes: 3, seconds: 46),
      sourceLabel: 'kw',
      createdAt: _now,
      updatedAt: _now,
    ),
  ];

  @override
  CatalogCapabilities capabilities(SourceCode source) =>
      CatalogCapabilities(sourceCode: source);

  @override
  Future<List<PlaylistCategory>> playlistCategories(
    SourceCode source, {
    required RequestScope scope,
  }) async => const [
    PlaylistCategory(id: 'hot', name: '流行', group: '风格', hot: true),
    PlaylistCategory(id: 'rock', name: '摇滚', group: '风格', hot: true),
  ];

  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async => CatalogPage(
    items: _playlists,
    pageInfo: const PageInfo(page: 1, pageSize: 20, hasMore: false),
    fetchedAt: _now,
  );

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async => CatalogPage(
    items: [
      Playlist(
        id: 'c1',
        title: '热歌榜',
        kind: PlaylistKind.publicRecommendation,
        createdAt: _now,
        updatedAt: _now,
      ),
    ],
    pageInfo: const PageInfo(page: 1, pageSize: 20, hasMore: false),
    fetchedAt: _now,
  );

  @override
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async => CatalogPage(
    items: _chartTracks,
    pageInfo: const PageInfo(page: 1, pageSize: 20, hasMore: false),
    fetchedAt: _now,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used');
}

class _StubPlayer extends PlayerNotifier {
  _StubPlayer(this._initial);

  final PlayerState _initial;
  int nextCount = 0;

  @override
  PlayerState build() => _initial;

  @override
  void next({bool loop = false}) {
    nextCount += 1;
  }
}

PlayerState _samplePlayerState() {
  final track = Track(
    key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'recent-1'),
    title: 'Dear John',
    artists: const [ArtistRef(name: 'Taylor Swift')],
    duration: const Duration(minutes: 6, seconds: 43),
    sourceLabel: 'kw',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
  return PlayerState(
    currentTrack: PlaybackQueueItem(track: track, catalogTrack: track),
    catalogTrack: track,
    recentTracks: [track],
    isPlaying: false,
    progress: 30,
    playbackDuration: const Duration(minutes: 6, seconds: 43),
  );
}

void main() {
  testWidgets(
    'NoraFloatingDock merges into 3-piece row with mini player centered between Discover and Profile',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final player = _StubPlayer(_samplePlayerState());
      var expandCalls = 0;
      int? switchedTo;

      Widget buildDock(double progress) => ProviderScope(
        overrides: [playerProvider.overrideWith(() => player)],
        child: MaterialApp(
          theme: ThemeData(
            brightness: Brightness.light,
            extensions: [noraLightTokens],
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: NoraFloatingDock(
                  progress: progress,
                  tabHeight: 48,
                  playerHeight: 52,
                  selectedIndex: 0,
                  onChanged: (index) => switchedTo = index,
                  onExpand: () => expandCalls += 1,
                  playerBuilder: (compactProgress, height) => GlobalPlayerBar(
                    fillWidth: true,
                    shellChrome: true,
                    compactProgress: compactProgress,
                    glassHeight: height,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildDock(0.0));
      await tester.pumpAndSettle();
      final expandedHeight = tester.getSize(find.byType(NoraFloatingDock)).height;
      expect(find.text('发现'), findsOneWidget);
      expect(find.text('我的'), findsOneWidget);
      expect(find.byIcon(Icons.fast_forward_rounded), findsOneWidget);
      expect(
        tester.getCenter(find.byIcon(Icons.explore_rounded)).dy,
        lessThan(tester.getCenter(find.text('发现')).dy),
      );
      expect(
        tester.getCenter(find.byIcon(Icons.person_rounded)).dy,
        lessThan(tester.getCenter(find.text('我的')).dy),
      );

      await tester.pumpWidget(buildDock(1.0));
      await tester.pumpAndSettle();
      final compactHeight = tester.getSize(find.byType(NoraFloatingDock)).height;
      expect(compactHeight, closeTo(NoraFloatingDock.compactHeight, 0.5));
      expect(compactHeight, lessThan(expandedHeight));

      final discoverX = tester.getCenter(find.byIcon(Icons.explore_rounded)).dx;
      final playerX = tester.getCenter(find.byType(GlobalPlayerBar)).dx;
      final profileX = tester
          .getCenter(find.byIcon(Icons.person_rounded))
          .dx;
      expect(discoverX, lessThan(playerX));
      expect(playerX, lessThan(profileX));
      expect(find.byIcon(Icons.fast_forward_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.explore_rounded));
      await tester.pump();
      expect(expandCalls, 1);

      await tester.tap(find.byIcon(Icons.person_rounded));
      await tester.pump();
      expect(switchedTo, 1);

      await tester.tap(find.byIcon(Icons.fast_forward_rounded));
      await tester.pump();
      expect(player.nextCount, 1);
    },
  );

  testWidgets(
    'DiscoverPage deduplicates spotlight playlists and shows chart artists without overflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            musicCatalogRepositoryProvider.overrideWithValue(
              _StubCatalogRepository(),
            ),
            playerProvider.overrideWith(() => _StubPlayer(_samplePlayerState())),
          ],
          child: MaterialApp(
            theme: ThemeData(
              brightness: Brightness.light,
              extensions: [noraLightTokens],
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: const EdgeInsets.only(top: 44, bottom: 34),
                textScaler: const TextScaler.linear(1.2),
              ),
              child: child!,
            ),
            home: const NoraFloatingDockClearance(
              height: 140,
              child: DiscoverPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Spotlight item p1 should not be duplicated in the horizontal rail;
      // non-spotlight item p4 should be present inside a unified card.
      expect(find.text('独立民谣推荐'), findsOneWidget);
      expect(find.text('午后轻爵士'), findsNothing);
      final playlistCard = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(DiscoverPlaylistCoverTile).first,
              matching: find.byType(Material),
            )
            .first,
      );
      expect(playlistCard.color, noraLightTokens.colors.surface);

      // Scroll down to charts and verify pure poster chart card renders cleanly.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('热歌榜'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 35));
    },
  );

  testWidgets(
    'ProfilePage renders lightweight header, equal 3-column assets, recent section above playlists, and list/grid toggle in dark/light',
    (tester) async {
      for (final dark in [false, true]) {
        await tester.binding.setSurfaceSize(const Size(375, 812));
        final tokens = dark ? noraDarkTokens : noraLightTokens;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              playerProvider.overrideWith(
                () => _StubPlayer(_samplePlayerState()),
              ),
            ],
            child: MaterialApp(
              key: ValueKey('profile-theme-$dark'),
              theme: ThemeData(
                brightness: tokens.brightness,
                extensions: [tokens],
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: const EdgeInsets.only(top: 44, bottom: 34),
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: const NoraFloatingDockClearance(
                height: 140,
                child: ProfilePage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Top lightweight header actions.
        expect(find.text('一起听'), findsOneWidget);
        expect(find.byIcon(Icons.settings_outlined), findsOneWidget);

        // 3 equal-width & equal-height library asset cards.
        expect(find.byIcon(Icons.star_rounded), findsOneWidget);
        expect(find.byIcon(Icons.history_rounded), findsOneWidget);
        expect(find.byIcon(Icons.folder_outlined), findsOneWidget);
        expect(find.byIcon(Icons.offline_bolt_outlined), findsNothing);

        final favCard = find.ancestor(
          of: find.text('我的收藏'),
          matching: find.byType(Expanded),
        );
        final recentCard = find.ancestor(
          of: find.text('最近播放'),
          matching: find.byType(Expanded),
        );
        final offlineCard = find.ancestor(
          of: find.text('离线与本地'),
          matching: find.byType(Expanded),
        );
        final favSize = tester.getSize(favCard.first);
        final recentSize = tester.getSize(recentCard.first);
        final offlineSize = tester.getSize(offlineCard.first);
        expect((favSize.width - recentSize.width).abs(), lessThan(1.0));
        expect((recentSize.width - offlineSize.width).abs(), lessThan(1.0));
        expect((favSize.height - recentSize.height).abs(), lessThan(1.0));
        expect((recentSize.height - offlineSize.height).abs(), lessThan(1.0));

        // 最近常听 is above 我的歌单 and renders track + quick-play entry.
        expect(find.text('Dear John'), findsOneWidget);
        expect(find.text('随心播'), findsOneWidget);
        final recentSectionY = tester.getTopLeft(find.text('最近常听')).dy;
        final playlistSectionY = tester.getTopLeft(find.text('我的歌单')).dy;
        expect(recentSectionY, lessThan(playlistSectionY));

        // Playlist list/grid view toggle switches icon cleanly.
        expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);
        await tester.tap(find.byIcon(Icons.grid_view_rounded));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.view_list_rounded), findsOneWidget);

        // Scroll down to bottom without errors.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 35));
      addTearDown(() => tester.binding.setSurfaceSize(null));
    },
  );
}
