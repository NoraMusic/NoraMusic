import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/player_bottom_controls.dart';
import 'package:noramusic/features/player/presentation/player_lyrics_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/player/presentation/player_transport_controls.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';

const _title = '一首用来验证长标题渐隐与按钮对齐的歌曲（带有很长的现场演出版名称和额外曲目信息）';
const _artist = '测试歌手';
const _lyric = '一行很长的歌词，一行很长的歌词，一行很长的歌词，一行很长的歌词';

class _TestPlayer extends PlayerNotifier {
  _TestPlayer(this.title);

  final String title;
  final seeks = <double>[];

  @override
  PlayerState build() {
    final track = Track(
      key: SongKey(sourceCode: SourceCode.local, remoteSongId: 'controls'),
      title: title,
      artists: const [ArtistRef(name: _artist)],
      sourceLabel: 'Local',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    return PlayerState(
      currentTrack: PlaybackQueueItem(track: track),
      progress: 42,
      playbackDuration: const Duration(minutes: 3, seconds: 30),
      lyrics: LyricsDocument(
        trackKey: track.key,
        lines: [LyricLine(start: Duration.zero, text: _lyric)],
        fetchedAt: DateTime.utc(2026),
      ),
    );
  }

  @override
  void seekTo(double fraction) => seeks.add(fraction);

  void clearLyrics() => state = state.copyWith(clearLyrics: true);
}

Future<_TestPlayer> _pumpPlayer(
  WidgetTester tester, {
  required Size size,
  required AppTheme theme,
  required double textScale,
  String title = _title,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.padding = const FakeViewPadding(top: 20, bottom: 20);
  addTearDown(tester.view.reset);

  final player = _TestPlayer(title);
  final router = GoRouter(
    initialLocation: '/player',
    routes: [
      GoRoute(
        path: '/player',
        pageBuilder: (context, state) =>
            NoraModalSheetPage(key: state.pageKey, child: const PlayerPage()),
        routes: [
          GoRoute(
            path: 'lyrics',
            pageBuilder: (context, state) => NoraCupertinoPage(
              key: state.pageKey,
              child: const PlayerLyricsPage(),
            ),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerProvider.overrideWith(() => player),
        activeThemeProvider.overrideWithValue(theme),
        appearanceEffectiveThemeProvider.overrideWithValue(theme),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: theme.build(),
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
  return player;
}

Finder _glassButton(IconData icon) => find.ancestor(
  of: find.byIcon(icon),
  matching: find.byType(NoraLiquidGlassSurface),
);

final _rail = find.descendant(
  of: find.byType(PlayerProgressBar),
  matching: find.byType(Stack),
);

void main() {
  const configurations = [
    (size: Size(320, 640), theme: NoraLightTheme(), textScale: 2.0),
    (size: Size(375, 812), theme: NoraDarkTheme(), textScale: 1.4),
    (size: Size(390, 844), theme: NoraLightTheme(), textScale: 1.0),
    (size: Size(812, 375), theme: NoraDarkTheme(), textScale: 2.0),
    (size: Size(800, 1024), theme: NoraDarkTheme(), textScale: 1.0),
  ];

  for (final configuration in configurations) {
    final (:size, :theme, :textScale) = configuration;
    testWidgets('playback controls share their columns at ${size.width}', (
      tester,
    ) async {
      await _pumpPlayer(tester, size: size, theme: theme, textScale: textScale);
      Rect button(IconData icon) => tester.getRect(_glassButton(icon));

      final heart = button(Icons.favorite_border_rounded);
      final more = button(Icons.more_horiz_rounded);
      final next = button(Icons.skip_next_rounded);
      final queue = button(Icons.queue_music_rounded);
      final mode = button(Icons.playlist_play_rounded);
      final play = button(Icons.play_arrow_rounded);
      final title = find.text(_title);
      final artist = find.text(_artist);
      final lyric = find.text(_lyric);
      final rail = tester.getRect(_rail);
      final elapsed = tester.getRect(find.text('0:42'));
      final total = tester.getRect(find.text('3:30'));

      expect(heart.center.dx, closeTo(next.center.dx, 0.001));
      expect(more.center.dx, closeTo(queue.center.dx, 0.001));
      expect(
        heart.center.dy,
        closeTo(
          (tester.getTopLeft(title).dy + tester.getBottomLeft(artist).dy) / 2,
          0.001,
        ),
      );
      for (final line in [lyric, title, artist]) {
        expect(tester.getTopLeft(line).dx, closeTo(28, 0.001));
        expect(tester.widget<Text>(line).maxLines, 1);
      }
      expect(
        find.ancestor(of: title, matching: find.byType(ShaderMask)),
        findsOneWidget,
      );
      expect(mode.left, closeTo(28, 0.001));
      expect(rail.left, closeTo(mode.left, 0.001));
      expect(rail.right, closeTo(size.width - 28, 0.001));
      expect(queue.right, closeTo(rail.right, 0.001));
      expect(elapsed.left, closeTo(rail.left, 0.001));
      expect(total.right, closeTo(rail.right, 0.001));
      expect(elapsed.top, greaterThan(rail.bottom));
      expect(total.top, elapsed.top);

      if (size.width == 390) {
        expect(heart.width, 44);
        expect(play.width, 66);
        expect(more.left - heart.right, 23);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'switching to lyrics keeps the bottom controls at ${size.width}',
      (tester) async {
        final title = size.width == 800 ? _title : '测试歌';
        final player = await _pumpPlayer(
          tester,
          size: size,
          theme: theme,
          textScale: textScale,
          title: title,
        );
        Finder panelOn(Type page) => find.descendant(
          of: find.byType(page),
          matching: find.byType(PlayerBottomControls),
        );
        Finder inPanel(Finder panel, Finder child) =>
            find.descendant(of: panel, matching: child);
        final items = [
          find.text(_lyric),
          find.text(title),
          find.text(_artist),
          _rail,
          find.text('0:42'),
          find.text('3:30'),
          for (final icon in [
            Icons.favorite_border_rounded,
            Icons.more_horiz_rounded,
            Icons.playlist_play_rounded,
            Icons.skip_previous_rounded,
            Icons.play_arrow_rounded,
            Icons.skip_next_rounded,
            Icons.queue_music_rounded,
          ])
            _glassButton(icon),
        ];
        List<Rect> bounds(Finder panel) => [
          tester.getRect(panel),
          for (final item in items) tester.getRect(inPanel(panel, item)),
        ];
        final coverPanel = panelOn(PlayerPage);
        final coverBounds = bounds(coverPanel);
        await tester.tap(inPanel(coverPanel, find.text(_lyric)));
        await tester.pumpAndSettle();

        final lyricsPage = find.byType(PlayerLyricsPage);
        final lyricsPanel = panelOn(PlayerLyricsPage);
        final toolbar = find.descendant(
          of: lyricsPage,
          matching: find.byType(NavigationToolbar),
        );
        final lyricsViewport = find.descendant(
          of: lyricsPage,
          matching: find.byKey(const ValueKey('lyrics-viewport')),
        );
        expect(tester.getTopLeft(toolbar).dy, 20);
        expect(
          tester.getTopLeft(lyricsViewport).dy,
          tester.getBottomLeft(toolbar).dy,
        );
        expect(bounds(lyricsPanel), coverBounds);
        final rail = tester.getRect(inPanel(lyricsPanel, _rail));
        await tester.tapAt(Offset(rail.left + rail.width / 4, rail.center.dy));
        expect(player.seeks.single, closeTo(0.25, 0.001));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        if (size.width == 320) {
          player.clearLyrics();
          await tester.pumpAndSettle();
          expect(find.text('暂无歌词'), findsOneWidget);
          final retry = find.text('重试');
          await tester.ensureVisible(retry);
          expect(retry.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        await tester.tap(
          find.descendant(
            of: lyricsPage,
            matching: find.byIcon(Icons.expand_more),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(PlayerLyricsPage), findsNothing);
        expect(coverPanel, findsOneWidget);
      },
    );
  }

  testWidgets('the full-width rail keeps tap and drag seeking', (tester) async {
    final player = await _pumpPlayer(
      tester,
      size: const Size(812, 375),
      theme: const NoraDarkTheme(),
      textScale: 2,
    );
    final rail = tester.getRect(_rail);

    await tester.tapAt(Offset(rail.left + 1, rail.center.dy));
    expect(player.seeks.single, closeTo(1 / rail.width, 0.001));
    await tester.pumpAndSettle();

    final drag = await tester.startGesture(rail.center);
    await drag.moveBy(const Offset(24, 0));
    await drag.moveTo(Offset(rail.right + 10, rail.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('3:30'), findsNWidgets(2));
    await drag.up();

    expect(player.seeks, [closeTo(1 / rail.width, 0.001), 1.0]);
    expect(tester.takeException(), isNull);
  });
}
