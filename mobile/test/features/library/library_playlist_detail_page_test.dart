import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

class _Library extends LibraryNotifier {
  _Library(this.playlist);

  final LibraryPlaylist playlist;

  @override
  PageState<void> build() => const PageContent(null);

  @override
  LibraryPlaylist? byId(String id) => id == playlist.id ? playlist : null;
}

class _Player extends PlayerNotifier {
  List<Track> lastQueue = [];

  @override
  PlayerState build() => const PlayerState();

  @override
  void primeCatalogTracks(Iterable<Track> tracks) {}

  @override
  Future<void> playCatalogQueue(
    List<Track> tracks, {
    Track? startTrack,
    bool offlineOnly = false,
  }) async {
    lastQueue = tracks;
  }
}

Track _track(String title, {Duration? duration, String platform = 'qs'}) =>
    Track(
      key: SongKey(sourceCode: SourceCode(platform), remoteSongId: title),
      title: title,
      artists: const [ArtistRef(name: '一位名字很长的演唱者')],
      sourceLabel: platform,
      duration: duration,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

final _tracks = [
  _track('十面埋伏', duration: const Duration(minutes: 4)),
  _track('走在冷风中', duration: const Duration(minutes: 3)),
  _track('你的眼神', duration: const Duration(minutes: 3)),
];

Future<_Player> _pumpPlaylist(
  WidgetTester tester,
  LibraryPlaylist playlist, {
  required bool dark,
  required double textScale,
}) async {
  final player = _Player();
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  final router = AppRouter.create(
    initialLocation: '/library/playlists/${playlist.id}',
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerProvider.overrideWith(() => player),
        libraryProvider.overrideWith(() => _Library(playlist)),
        catalogArtworkProvider.overrideWith((ref, request) => null),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return player;
}

LibraryPlaylist _imported(List<Track> tracks, {String title = '我喜欢'}) =>
    LibraryPlaylist(
      id: 'qs:123',
      title: title,
      tracks: tracks,
      platform: 'qs',
      origins: const {PlaylistOrigin.imported},
    );

void main() {
  for (final (size, dark, scale, safeLeft, safeRight) in [
    (const Size(375, 812), false, 1.0, 0.0, 0.0),
    (const Size(320, 760), true, 2.0, 0.0, 0.0),
    (const Size(860, 480), true, 1.35, 32.0, 24.0),
    (const Size(768, 1024), false, 1.35, 0.0, 0.0),
  ]) {
    testWidgets('aligns the library playlist grid at $size, ${scale}x', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = FakeViewPadding(left: safeLeft, right: safeRight);
      addTearDown(tester.view.reset);
      final playlist = _imported(
        _tracks,
        title: scale == 2 ? '这是一张需要截断标题的长名称歌单' : '我喜欢',
      );
      await _pumpPlaylist(tester, playlist, dark: dark, textScale: scale);

      final left = safeLeft + 20;
      final right = size.width - safeRight - 20;
      final cover = tester.getRect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CoverImage &&
              widget.semanticLabel == '${playlist.title} 封面',
        ),
      );
      final infoLeft = cover.right + 16;
      final title = tester.getRect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data == playlist.title &&
              widget.overflow == TextOverflow.ellipsis,
        ),
      );
      final source = tester.getRect(find.text('汽水音乐 · 平台导入'));
      final description = find.text('暂无简介');
      final statistics = tester.getRect(find.text('3 首 · 10分'));
      final syncBadge = find.ancestor(
        of: find.text('已同步'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.padding ==
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        ),
      );
      expect(cover.size, const Size.square(112));
      expect(cover.left, left);
      expect(title.topLeft, Offset(infoLeft, cover.top));
      expect(source.left, infoLeft + 18 + 6);
      expect(tester.getTopLeft(description).dx, infoLeft);
      expect(
        tester.renderObject<RenderBox>(description).constraints.maxWidth,
        right - infoLeft,
      );
      expect(statistics.left, closeTo(infoLeft, 0.01));
      expect(tester.getRect(syncBadge).bottom, closeTo(cover.bottom, 0.01));

      final play = tester.getRect(find.widgetWithText(FilledButton, '播放全部'));
      final shuffle = tester.getRect(find.widgetWithText(FilledButton, '随机播放'));
      final manageFinder = find.byTooltip('批量管理');
      final manage = tester.getRect(manageFinder);
      final manageIcon = tester.getCenter(find.byIcon(Icons.checklist_rounded));
      expect(play.topLeft, Offset(left, cover.bottom + 20));
      expect(play.height, 44);
      expect(shuffle.size, play.size);
      expect(shuffle.left - play.right, 10);
      expect(manage.left - shuffle.right, 10);
      expect(manage.size, const Size.square(44));
      expect(manage.right, right);
      expect(manageIcon.dx, right - 22);

      final firstRow = tester.getRect(find.byType(TrackRow).first);
      expect(firstRow.top - play.bottom, 16);
      for (final (index, track) in _tracks.indexed) {
        final row = find.byType(TrackRow).at(index);
        final rank = find.descendant(
          of: row,
          matching: find.text('${index + 1}'),
        );
        final artwork = tester.getRect(
          find.descendant(of: row, matching: find.byType(CoverImage)),
        );
        final moreFinder = find.byTooltip('${track.title} 更多操作');
        final more = tester.getRect(moreFinder);
        final moreIcon = tester.getCenter(
          find.descendant(
            of: moreFinder,
            matching: find.byIcon(Icons.more_vert_rounded),
          ),
        );
        expect(tester.getSize(row).height, 64);
        expect(tester.getTopLeft(rank).dx, left);
        expect(artwork.size, const Size.square(48));
        expect(artwork.left, left + 24 + 10);
        expect(
          tester.getTopLeft(find.text(track.title)).dx,
          artwork.right + 12,
        );
        expect(more.size, const Size.square(44));
        expect(more.right, right);
        expect(moreIcon, Offset(manageIcon.dx, more.center.dy));
      }

      await tester.tap(manageFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      expect(find.text('已选 3 首'), findsOneWidget);
      expect(find.byTooltip('十面埋伏 更多操作'), findsNothing);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('批量管理'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('preserves playback and song menu entry points', (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final unavailable = _track('未匹配曲目', platform: 'import_unavailable');
    final player = await _pumpPlaylist(
      tester,
      _imported([..._tracks, unavailable]),
      dark: false,
      textScale: 1,
    );
    expect(find.text('4 首 · ≥10分'), findsOneWidget);
    expect(find.byTooltip('未匹配曲目 更多操作'), findsNothing);
    await tester.tap(find.text('播放全部'));
    expect(player.lastQueue, orderedEquals(_tracks));
    await tester.tap(find.text('随机播放'));
    expect(player.lastQueue, unorderedEquals(_tracks));
    await tester.tap(find.text('走在冷风中'));
    expect(player.lastQueue, orderedEquals(_tracks));
    await tester.tap(find.byTooltip('十面埋伏 更多操作'));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogTrackActions), findsOneWidget);
  });
}
