import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/features/discover/presentation/discover_page.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/application/offline_library.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/profile/presentation/profile_page.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

import '../player/playback_test_support.dart' show FakeCloud;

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

  @override
  Future<void> playCatalogTrack(
    Track track, {
    String? roomId,
    bool continuingFailureChain = false,
    PlaybackPreparation? prepared,
    bool offlineOnly = false,
  }) async {
    state = state.copyWith(
      catalogTrack: track,
      isPlaying: true,
      recentTracks: [
        track,
        ...state.recentTracks.where((item) => item.key != track.key),
      ],
    );
  }
}

final class _StubProfileLibrary extends LibraryNotifier {
  _StubProfileLibrary(this.playlists);

  @override
  final List<LibraryPlaylist> playlists;

  @override
  PageState<void> build() => const PageContent(null);
}

final class _UnavailableCoverCache implements PlatformCacheRepository {
  @override
  Future<CacheSnapshot> get(
    CacheIdentity identity, {
    required RequestScope scope,
    required CacheLoader load,
    required void Function(String body) validate,
    bool forceRefresh = false,
  }) async => throw StateError('Artwork unavailable in layout test');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

PlayerState _samplePlayerState({Uri? coverUrl}) {
  final track = Track(
    key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'recent-1'),
    title: 'Dear John',
    artists: const [ArtistRef(name: 'Taylor Swift')],
    duration: const Duration(minutes: 6, seconds: 43),
    coverUrl: coverUrl,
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
      final expandedHeight = tester
          .getSize(find.byType(NoraFloatingDock))
          .height;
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
      final compactHeight = tester
          .getSize(find.byType(NoraFloatingDock))
          .height;
      expect(compactHeight, closeTo(NoraFloatingDock.compactHeight, 0.5));
      expect(compactHeight, lessThan(expandedHeight));

      final discoverX = tester.getCenter(find.byIcon(Icons.explore_rounded)).dx;
      final playerX = tester.getCenter(find.byType(GlobalPlayerBar)).dx;
      final profileX = tester.getCenter(find.byIcon(Icons.person_rounded)).dx;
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
            playerProvider.overrideWith(
              () => _StubPlayer(_samplePlayerState()),
            ),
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
      final trackCover = Uri.parse(
        'https://img1.kuwo.cn/star/albumcover/120/cover.jpg',
      );
      final playlist = LibraryPlaylist(
        id: 'sample-playlist',
        title: '测试歌单',
        platform: 'kw',
        coverUrl: Uri.parse(
          'https://img1.kuwo.cn/star/userpl2015/39/22/123_456_150.jpg',
        ),
      );
      final created = LibraryPlaylist(
        id: 'local-playlist',
        title: '自建歌单',
        tracks: [_samplePlayerState(coverUrl: trackCover).catalogTrack!],
      );
      void expectCoverVariant(String label, String original, String preferred) {
        final cover = tester.widget<CoverImage>(
          find.byWidgetPredicate(
            (widget) => widget is CoverImage && widget.semanticLabel == label,
          ),
        );
        final provider = cover.image! as CatalogNetworkImage;
        expect(provider.uri.toString(), original);
        expect(provider.highResolutionUri.toString(), preferred);
      }

      void expectPlaylistCovers() {
        expectCoverVariant(
          '测试歌单 封面',
          playlist.coverUrl.toString(),
          'https://img1.kuwo.cn/star/userpl2015/39/22/123_456_.jpg',
        );
        expectCoverVariant(
          '自建歌单 封面',
          trackCover.toString(),
          'https://img1.kuwo.cn/star/albumcover/0/cover.jpg',
        );
      }

      for (final dark in [false, true]) {
        await tester.binding.setSurfaceSize(const Size(375, 812));
        final tokens = dark ? noraDarkTokens : noraLightTokens;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              playerProvider.overrideWith(
                () => _StubPlayer(_samplePlayerState(coverUrl: trackCover)),
              ),
              libraryProvider.overrideWith(
                () => _StubProfileLibrary([playlist, created]),
              ),
              platformCacheRepositoryProvider.overrideWithValue(
                _UnavailableCoverCache(),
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
        expectCoverVariant(
          'Dear John',
          trackCover.toString(),
          'https://img1.kuwo.cn/star/albumcover/0/cover.jpg',
        );
        expectPlaylistCovers();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('playlist-local-playlist')),
            matching: find.text('本地'),
          ),
          findsOneWidget,
        );
        expect(find.text('酷我'), findsOneWidget);

        // Playlist list/grid view toggle switches icon cleanly.
        expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);
        await tester.tap(find.byIcon(Icons.grid_view_rounded));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.view_list_rounded), findsOneWidget);
        expectPlaylistCovers();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('playlist-grid-local-playlist')),
            matching: find.text('本地'),
          ),
          findsOneWidget,
        );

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

  testWidgets('Profile aligns source badges across playlist track counts', (
    tester,
  ) async {
    final track = _samplePlayerState().catalogTrack!;
    const entries = [
      (platform: 'kw', source: '酷我', count: 125),
      (platform: 'qs', source: '汽水', count: 437),
      (platform: null, source: '本地', count: 3),
    ];
    final playlists = [
      for (final entry in entries)
        LibraryPlaylist(
          id: '${entry.count}',
          title: '${entry.source}歌单',
          platform: entry.platform,
          tracks: List.filled(entry.count, track),
        ),
    ];
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final cloud = FakeCloud();
    addTearDown(cloud.dispose);

    for (final scenario in const [
      (size: Size(375, 812), dark: false, scale: 1.0),
      (size: Size(320, 812), dark: true, scale: 2.0),
      (size: Size(812, 375), dark: true, scale: 2.0),
    ]) {
      await tester.binding.setSurfaceSize(scenario.size);
      final tokens = scenario.dark ? noraDarkTokens : noraLightTokens;
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(scenario.size),
          overrides: [
            cloudRepositoryProvider.overrideWithValue(cloud),
            musicCatalogRepositoryProvider.overrideWithValue(
              _StubCatalogRepository(),
            ),
            playerProvider.overrideWith(() => _StubPlayer(const PlayerState())),
            libraryProvider.overrideWith(() => _StubProfileLibrary(playlists)),
            offlineInventoryProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp(
            theme: ThemeData(
              brightness: tokens.brightness,
              extensions: [tokens],
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scenario.scale),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: const ProfilePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final badgeStarts = <double>[];
      final labelInsets = <double>[];
      for (final entry in entries) {
        final label = find.text(entry.source);
        await tester.scrollUntilVisible(label, 80);
        final badge = find
            .ancestor(of: label, matching: find.byType(DecoratedBox))
            .first;
        final badgeRect = tester.getRect(badge);
        final count = find.text('${entry.count} 首');
        badgeStarts.add(badgeRect.left);
        labelInsets.add(tester.getTopLeft(label).dx - badgeRect.left);
        expect(
          tester.renderObject<RenderParagraph>(count).didExceedMaxLines,
          isFalse,
        );
        expect(
          tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
          isFalse,
        );
        if (scenario.size.width >= 375) {
          expect(
            badgeRect.center.dy,
            closeTo(tester.getCenter(count).dy, 0.01),
          );
        }
      }
      expect(badgeStarts, everyElement(closeTo(badgeStarts.first, 0.01)));
      expect(labelInsets, everyElement(closeTo(labelInsets.first, 0.01)));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('recent downloads keep their local cover when played', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final coverBytes = (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(const Color(0xff106896), BlendMode.src);
      final picture = recorder.endRecording();
      final image = picture.toImageSync(600, 600);
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!
          .buffer
          .asUint8List();
      image.dispose();
      picture.dispose();
      return bytes;
    }))!;
    final now = DateTime.utc(2026);
    final localTrack = Track(
      key: SongKey(sourceCode: SourceCode.local, remoteSongId: 'cover-fixture'),
      title: '已下载的歌',
      artists: const [ArtistRef(name: 'NoraMusic')],
      sourceLabel: SourceCode.local.value,
      createdAt: now,
      updatedAt: now,
    );
    final player = _StubPlayer(
      PlayerState(
        recentTracks: [_StubCatalogRepository._chartTracks.first, localTrack],
      ),
    );
    final cloud = FakeCloud();
    addTearDown(cloud.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cloudRepositoryProvider.overrideWithValue(cloud),
          playerProvider.overrideWith(() => player),
          libraryProvider.overrideWith(() => _StubProfileLibrary([])),
          offlineInventoryProvider.overrideWith((ref) async => const []),
          catalogArtworkProvider.overrideWith((ref, request) => null),
          localTrackArtworkProvider.overrideWith(
            (ref, key) async => key == localTrack.key
                ? (bytes: coverBytes, sourceTrack: null)
                : null,
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: [noraLightTokens]),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const ProfilePage(),
        ),
      ),
    );
    await tester.pump();

    final tile = find.byKey(ValueKey(localTrack.key));
    final cover = find.descendant(of: tile, matching: find.byType(CoverImage));
    final image = MemoryImage(coverBytes);
    expect(tester.widget<CoverImage>(cover).image, image);
    await tester.runAsync(() => precacheImage(image, tester.element(tile)));
    await tester.pump();

    await tester.tap(tile);
    await tester.pump();
    expect(
      find.descendant(of: tile, matching: find.byIcon(Icons.graphic_eq_rounded)),
      findsOneWidget,
    );
    expect(tester.widget<CoverImage>(cover).image, image);
    expect(
      tester
          .widget<RawImage>(
            find.descendant(of: tile, matching: find.byType(RawImage)),
          )
          .image
          ?.width,
      600,
    );
  });

  for (final grid in [false, true]) {
    testWidgets(
      'Profile playlist adds all songs to favorites in ${grid ? 'grid' : 'list'} view',
      (tester) async {
        final size = grid ? const Size(812, 375) : const Size(375, 812);
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final [existing, added, legacy] = _StubCatalogRepository._chartTracks;
        final persistence = LibraryPersistence();
        addTearDown(persistence.dispose);
        final cloud = FakeCloud();
        addTearDown(cloud.dispose);
        persistence.save(
          LibraryDocument(
            playlists: [
              StoredPlaylist(
                id: 'batch-favorites',
                title: '测试歌单',
                tracks: [added, existing, added, legacy],
              ),
            ],
          ),
        );
        persistence.savePlayer({
          'favorites': [existing.key.toString(), legacy.key.toString()],
          'tracks': [storeLibraryTrack(existing)],
        });
        final writes = <LibraryChange>[];
        final subscription = persistence.changes.stream
            .where((change) => change.key == 'player-library')
            .listen(writes.add);
        addTearDown(subscription.cancel);

        const dockHeight = 90.0;
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const NoraFloatingDockClearance(
                height: dockHeight,
                child: ProfilePage(),
              ),
            ),
            GoRoute(
              path: '/library/favorites',
              builder: (_, _) => const FavoritesPage(),
            ),
          ],
        );
        addTearDown(router.dispose);
        final tokens = grid ? noraDarkTokens : noraLightTokens;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cloudRepositoryProvider.overrideWithValue(cloud),
              libraryPersistenceProvider.overrideWithValue(persistence),
              musicCatalogRepositoryProvider.overrideWithValue(
                _StubCatalogRepository(),
              ),
              offlineInventoryProvider.overrideWith((ref) async => const []),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              theme: ThemeData(
                brightness: tokens.brightness,
                extensions: [tokens],
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(grid ? 2 : 1),
                  disableAnimations: grid,
                ),
                child: child!,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        if (grid) {
          final toggle = find.byIcon(Icons.grid_view_rounded);
          await tester.scrollUntilVisible(toggle, 80);
          await tester.pumpAndSettle();
          await tester.tap(toggle);
          await tester.pumpAndSettle();
        }
        final more = find.widgetWithIcon(IconButton, Icons.more_vert_rounded);
        final favoriteAll = find.text('收藏全部歌曲');
        await tester.scrollUntilVisible(more, 80);
        await tester.pumpAndSettle();
        await tester.tap(more);
        await tester.pumpAndSettle();
        expect(find.text('查看歌单'), findsOneWidget);
        expect(find.text('删除歌单'), findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(favoriteAll).didExceedMaxLines,
          isFalse,
        );

        await tester.tap(favoriteAll);
        await tester.pumpAndSettle();
        final feedback = find.text('已将 1 首歌曲添加到「我的收藏」');
        expect(feedback, findsOneWidget);
        expect(
          tester.getBottomRight(feedback).dy,
          lessThan(size.height - dockHeight),
        );
        final keys = [
          existing,
          legacy,
          added,
        ].map((track) => track.key.toString());
        expect(writes.single.value['favorites'], orderedEquals(keys));
        expect(
          (writes.single.value['tracks'] as List).map((track) => track['key']),
          unorderedEquals(keys),
        );

        await tester.tap(more);
        await tester.pumpAndSettle();
        await tester.tap(favoriteAll);
        await tester.pumpAndSettle();
        expect(find.text('歌单里的歌曲已全部收藏'), findsOneWidget);
        expect(writes, hasLength(1));

        final favorites = find.text('我的收藏');
        await tester.scrollUntilVisible(favorites, -80);
        await tester.pumpAndSettle();
        await tester.tap(favorites);
        await tester.pumpAndSettle();
        expect(find.byType(FavoritesPage), findsOneWidget);
        expect(find.text('共收藏 3 首'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
