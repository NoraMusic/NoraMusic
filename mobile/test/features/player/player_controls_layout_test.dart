import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/centered_lyrics.dart';
import 'package:noramusic/features/player/presentation/player_bottom_controls.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/player/presentation/player_transport_controls.dart';
import 'package:noramusic/features/player/presentation/vinyl_record.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/tokens/motion_tokens.dart';

const _title = '一首用来验证长标题渐隐与按钮对齐的歌曲（带有很长的现场演出版名称和额外曲目信息）';
const _artist = '测试歌手';
const _lyric = '一行很长的歌词，一行很长的歌词，一行很长的歌词，一行很长的歌词';
const _timedLyric = '可以跳播的歌词';

class _TestPlayer extends PlayerNotifier {
  _TestPlayer(this.title, this.lines);

  final String title;
  final List<LyricLine> lines;
  final seeks = <double>[];
  int resumes = 0;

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
        lines: lines,
        fetchedAt: DateTime.utc(2026),
      ),
    );
  }

  @override
  void seekTo(double fraction) => seeks.add(fraction);

  @override
  Future<void> resume() async {
    resumes++;
    state = state.copyWith(isPlaying: true);
  }

  void loadLyrics() => state = state.copyWith(lyricsLoading: true);

  void clearLyrics() =>
      state = state.copyWith(clearLyrics: true, lyricsLoading: false);
}

Future<_TestPlayer> _pumpPlayer(
  WidgetTester tester, {
  required Size size,
  required AppTheme theme,
  required double textScale,
  String title = _title,
  bool disableAnimations = true,
  String initialLocation = '/player',
  List<LyricLine>? lines,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.padding = const FakeViewPadding(top: 20, bottom: 20);
  addTearDown(tester.view.reset);

  final player = _TestPlayer(
    title,
    lines ?? [LyricLine(start: Duration.zero, text: _lyric)],
  );
  final router = AppRouter.create(initialLocation: initialLocation);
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
            disableAnimations: disableAnimations,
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

final _bottomControls = find.byType(PlayerBottomControls);
final _toolbar = find.byType(NavigationToolbar);
final _lyricsViewport = find.byKey(const ValueKey('lyrics-viewport'));

Finder _inBottomControls(Finder child) =>
    find.descendant(of: _bottomControls, matching: child);

Finder _toolbarTitle(String title) =>
    find.descendant(of: _toolbar, matching: find.text(title));

PageController _pages(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView)).controller!;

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
      final title = _inBottomControls(find.text(_title));
      final artist = find.text(_artist);
      final lyric = _inBottomControls(find.text(_lyric));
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
      for (final line in [title, artist]) {
        expect(tester.getTopLeft(line).dx, closeTo(28, 0.001));
        expect(tester.widget<Text>(line).maxLines, 1);
      }
      final lyricBounds = tester.getRect(lyric);
      expect(lyricBounds.left, closeTo(28, 0.001));
      expect(lyricBounds.bottom, lessThan(tester.getTopLeft(title).dy));
      expect(tester.widget<Text>(lyric).maxLines, 1);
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
        List<Rect> bounds() => [
          tester.getRect(_bottomControls),
          for (final item in items) tester.getRect(_inBottomControls(item)),
        ];
        final controls = tester.element(_bottomControls);
        final coverBounds = bounds();
        expect(
          tester.getRect(find.byType(PageView)).bottom,
          coverBounds.first.top,
        );
        final backButton = find.byTooltip('收起播放器');
        final backBounds = tester.getRect(backButton);
        final preview = _inBottomControls(find.text(_lyric));
        await tester.tap(preview);
        await tester.pump();

        expect(_pages(tester).page, 1);
        expect(preview.hitTestable(), findsNothing);
        expect(
          tester
              .widgetList<Opacity>(
                find.ancestor(of: preview, matching: find.byType(Opacity)),
              )
              .map((widget) => widget.opacity),
          contains(0.0),
        );
        expect(find.byType(PlayerPage), findsOneWidget);
        expect(tester.getRect(backButton), backBounds);
        expect(
          tester.getTopLeft(_lyricsViewport).dy,
          tester.getBottomLeft(_toolbar).dy,
        );
        expect(tester.element(_bottomControls), same(controls));
        expect(bounds(), coverBounds);
        final rail = tester.getRect(_rail);
        await tester.tapAt(Offset(rail.left + rail.width / 4, rail.center.dy));
        expect(player.seeks.single, closeTo(0.25, 0.001));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        if (size.width == 320) {
          player.loadLyrics();
          await tester.pump();
          expect(find.byType(CircularProgressIndicator), findsOneWidget);

          player.clearLyrics();
          await tester.pumpAndSettle();
          expect(find.text('暂无歌词'), findsOneWidget);
          final retry = find.text('重试');
          await tester.ensureVisible(retry);
          expect(retry.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        await tester.tap(_toolbarTitle(title).hitTestable());
        await tester.pumpAndSettle();
        expect(_pages(tester).page, 0);
        expect(_lyricsViewport.hitTestable(), findsNothing);
        expect(tester.element(_bottomControls), same(controls));
        expect(tester.getRect(_bottomControls), coverBounds.first);
      },
    );
  }

  testWidgets('both directions share the same slide and fade timing', (
    tester,
  ) async {
    const title = '转场测试';
    const currentLine = '转场前已对准的当前句';
    const sampleTime = Duration(milliseconds: 55);
    const lateSampleTime = Duration(milliseconds: 210);
    const transitionDuration = Duration(milliseconds: 350);
    await _pumpPlayer(
      tester,
      size: const Size(390, 844),
      theme: const NoraLightTheme(),
      textScale: 1,
      title: title,
      disableAnimations: false,
      lines: [
        for (var index = 0; index < 4; index++)
          LyricLine(
            start: Duration(seconds: index * 10),
            text: '已播放的歌词第 $index 行',
          ),
        LyricLine(start: const Duration(seconds: 40), text: currentLine),
      ],
    );
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    final record = find.byType(VinylRecord);
    final recordBounds = tester.getRect(record);
    final recordSize = tester.widget<VinylRecord>(record).size;
    expect(tester.getSize(record), Size.square(recordSize));
    final viewport = tester.getRect(find.byType(PageView));
    final back = find.byTooltip('收起播放器');
    final font = find.byTooltip('切换歌词字号');
    final page = find.byType(PlayerPage);
    final route = ModalRoute.of(tester.element(page));
    final controller = _pages(tester);
    final backBounds = tester.getRect(back);
    final controlsBounds = tester.getRect(_bottomControls);
    Iterable<double> layerOpacities(Finder child) => tester
        .widgetList<Opacity>(
          find.ancestor(of: child, matching: find.byType(Opacity)),
        )
        .map((widget) => widget.opacity);
    expect(_toolbarTitle('正在播放').hitTestable(), findsOneWidget);
    expect(font.hitTestable(), findsNothing);
    expect(find.bySemanticsLabel('显示封面'), findsNothing);
    expect(find.bySemanticsLabel('显示歌词'), findsNothing);

    await tester.tap(record);
    await tester.pump();
    await tester.pump(sampleTime);
    final progress = controller.page!;
    expect(
      progress,
      closeTo(
        Curves.easeOutCubic.transform(
          sampleTime.inMilliseconds / transitionDuration.inMilliseconds,
        ),
        0.01,
      ),
    );
    final movingRecord = tester.getRect(record);
    expect(
      movingRecord.width,
      closeTo(recordSize * (1 - progress * 0.12), 0.01),
    );
    final recordTravel =
        (recordBounds.center.dx - movingRecord.center.dx) /
        (viewport.width * progress);
    final lyricsTravel =
        (tester.getCenter(_lyricsViewport).dx - viewport.center.dx) /
        (viewport.width * (1 - progress));
    expect(recordTravel, inExclusiveRange(0, 1));
    expect(lyricsTravel, closeTo(recordTravel, 0.003));
    final activeLyric = find.descendant(
      of: _lyricsViewport,
      matching: find.text(currentLine),
    );
    expect(
      tester.getCenter(activeLyric).dy,
      closeTo(recordBounds.center.dy, 0.01),
    );
    final outgoingOpacity = 1 - progress * 1.45;
    final incomingOpacity = 1 - (1 - progress) * 1.45;
    expect(layerOpacities(record), contains(closeTo(outgoingOpacity, 0.001)));
    expect(
      layerOpacities(_lyricsViewport),
      contains(closeTo(incomingOpacity, 0.001)),
    );
    expect(
      layerOpacities(_toolbarTitle('正在播放')),
      contains(closeTo(outgoingOpacity, 0.001)),
    );
    expect(layerOpacities(font), contains(closeTo(incomingOpacity, 0.001)));
    expect(font.hitTestable(), findsNothing);
    expect(tester.getRect(back), backBounds);
    expect(tester.getRect(_bottomControls), controlsBounds);

    await tester.pump(lateSampleTime - sampleTime);
    expect(controller.page, inExclusiveRange(0.69, 1.0));
    expect(record, findsNothing);
    await tester.pump(transitionDuration - lateSampleTime);
    expect(controller.page, 1);
    expect(record, findsNothing);
    expect(_toolbarTitle(title).hitTestable(), findsOneWidget);
    expect(_toolbarTitle('正在播放').hitTestable(), findsNothing);
    expect(font.hitTestable(), findsOneWidget);
    expect(ModalRoute.of(tester.element(page)), same(route));

    await tester.tap(_toolbarTitle(title).hitTestable());
    await tester.pump();
    await tester.pump(sampleTime);
    expect(controller.page, closeTo(1 - progress, 0.001));
    expect(
      layerOpacities(_lyricsViewport),
      contains(closeTo(outgoingOpacity, 0.001)),
    );
    expect(layerOpacities(record), contains(closeTo(incomingOpacity, 0.001)));
    expect(
      layerOpacities(_toolbarTitle(title)),
      contains(closeTo(outgoingOpacity, 0.001)),
    );
    expect(layerOpacities(font), contains(closeTo(outgoingOpacity, 0.001)));
    expect(tester.getRect(back), backBounds);
    expect(tester.getRect(_bottomControls), controlsBounds);

    await tester.pump(lateSampleTime - sampleTime);
    expect(controller.page, inExclusiveRange(0.0, 0.31));
    expect(_lyricsViewport, findsNothing);
    await tester.pump(transitionDuration - lateSampleTime);
    expect(controller.page, 0);
    expect(font.hitTestable(), findsNothing);

    await tester.pumpAndSettle();
    await tester.tap(record);
    await tester.pumpAndSettle();
    expect(controller.page, 1);
    final lyrics = find.byType(CenteredLyrics);
    final fontSize = tester.widget<CenteredLyrics>(lyrics).fontSize;
    await tester.tap(font);
    await tester.pump();
    expect(
      tester.widget<CenteredLyrics>(lyrics).fontSize,
      greaterThan(fontSize),
    );

    await tester.tap(_toolbarTitle(title).hitTestable());
    await tester.pumpAndSettle();
    expect(controller.page, 0);
    expect(font.hitTestable(), findsNothing);
    expect(ModalRoute.of(tester.element(page)), same(route));
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('swipes turn the page and lyrics scroll and seek independently', (
    tester,
  ) async {
    final player = await _pumpPlayer(
      tester,
      size: const Size(375, 812),
      theme: const NoraDarkTheme(),
      textScale: 1,
      lines: [
        LyricLine(start: Duration.zero, text: _lyric),
        LyricLine(
          start: const Duration(milliseconds: 45432),
          text: _timedLyric,
        ),
        for (var index = 2; index < 18; index++)
          LyricLine(
            start: Duration(seconds: 45 + index * 5),
            text: '滚动测试歌词第 $index 行',
          ),
      ],
    );
    final pages = _pages(tester);
    final record = find.byType(VinylRecord);
    final playerPage = find.byType(PlayerPage);
    final route = ModalRoute.of(tester.element(playerPage));

    await tester.drag(record, const Offset(-245, 0));
    await tester.pumpAndSettle();
    expect(pages.page, 1);

    final scroll = tester
        .state<ScrollableState>(
          find.descendant(
            of: _lyricsViewport,
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    final before = scroll.pixels;
    await tester.drag(_lyricsViewport, const Offset(0, -110));
    await tester.pumpAndSettle();
    expect(scroll.pixels, greaterThan(before));
    await tester.drag(_lyricsViewport, const Offset(0, 110));
    await tester.pumpAndSettle();
    expect(pages.page, 1);
    expect(player.seeks, isEmpty);
    expect(ModalRoute.of(tester.element(playerPage)), same(route));

    await tester.drag(_lyricsViewport, const Offset(245, 0));
    await tester.pumpAndSettle();
    expect(pages.page, 0);
    await tester.drag(record, const Offset(-245, 0));
    await tester.pumpAndSettle();
    expect(pages.page, 1);

    final line = find
        .descendant(of: _lyricsViewport, matching: find.text(_timedLyric))
        .hitTestable();
    expect(line, findsOneWidget);
    await tester.tap(line);
    await tester.pump();
    expect(player.seeks.single, closeTo(45.432 / 210, 0.000001));
    expect(player.resumes, 1);
    expect(pages.page, 1);
    await tester.tap(line);
    await tester.pump();
    expect(player.seeks, hasLength(2));
    expect(player.resumes, 1);
    expect(pages.page, 1);
    expect(ModalRoute.of(tester.element(playerPage)), same(route));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the existing lyrics link opens the lyrics view of the player', (
    tester,
  ) async {
    await _pumpPlayer(
      tester,
      size: const Size(375, 812),
      theme: const NoraLightTheme(),
      textScale: 1,
      initialLocation: '/player/lyrics',
    );
    expect(_pages(tester).page, 1);
    expect(_lyricsViewport, findsOneWidget);
    expect(find.byType(PlayerPage), findsOneWidget);
    expect(_bottomControls, findsOneWidget);
  });

  testWidgets('options keep the player depth in sync with a finger drag', (
    tester,
  ) async {
    await _pumpPlayer(
      tester,
      size: const Size(390, 844),
      theme: const NoraLightTheme(),
      textScale: 1,
      disableAnimations: false,
    );
    await tester.pumpAndSettle();
    final fullWidth = tester.getRect(_bottomControls).width;
    final menu = find.text('播放选项');
    final glass = find.ancestor(
      of: menu,
      matching: find.byType(BackdropFilter),
    );
    double playerScale() => tester.getRect(_bottomControls).width / fullWidth;

    await tester.tap(find.byTooltip('更多选项'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final route = ModalRoute.of(tester.element(menu))!;
    expect(playerScale(), closeTo(1 - 0.06 * route.animation!.value, 0.0001));
    await tester.pumpAndSettle();
    expect(playerScale(), closeTo(0.94, 0.0001));
    final settled = tester.getRect(glass);
    final handle = Offset(settled.center.dx, settled.top + 16);

    final shortPull = await tester.startGesture(handle);
    await shortPull.moveBy(const Offset(0, 24));
    await shortPull.moveBy(const Offset(0, 60));
    await tester.pump();
    final dragged = tester.getRect(glass);
    expect(dragged.top, greaterThan(settled.top));
    expect(
      playerScale(),
      closeTo(
        0.94 + 0.06 * (dragged.top - settled.top) / settled.height,
        0.0001,
      ),
    );
    await shortPull.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(glass), settled);
    expect(playerScale(), closeTo(0.94, 0.0001));

    final longPull = await tester.startGesture(handle);
    await longPull.moveBy(const Offset(0, 24));
    await longPull.moveBy(Offset(0, settled.height * 0.3));
    await longPull.up();
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    expect(playerScale(), 1.0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('comments restore player depth and back shrinks it again', (
    tester,
  ) async {
    await _pumpPlayer(
      tester,
      size: const Size(812, 375),
      theme: const NoraDarkTheme(),
      textScale: 2,
      disableAnimations: false,
    );
    await tester.pumpAndSettle();
    final fullWidth = tester.getRect(_bottomControls).width;
    double playerScale() => tester.getRect(_bottomControls).width / fullWidth;
    await tester.tap(find.byTooltip('更多选项'));
    await tester.pumpAndSettle();
    expect(playerScale(), closeTo(0.94, 0.0001));

    final comments = find.text('评论');
    await tester.ensureVisible(comments);
    await tester.tap(comments);
    final sample = MotionDurations.playerOptionsTransition ~/ 3;
    final progress = Curves.easeOutCubic.transform(1 / 3);
    await tester.pump();
    await tester.pump(sample);
    expect(playerScale(), closeTo(0.94 + 0.06 * progress, 0.0001));
    await tester.pumpAndSettle();
    expect(find.text('歌曲评论'), findsOneWidget);
    expect(playerScale(), 1.0);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(sample);
    expect(playerScale(), closeTo(1.0 - 0.06 * progress, 0.0001));
    await tester.pumpAndSettle();
    expect(find.text('播放选项'), findsOneWidget);
    expect(playerScale(), closeTo(0.94, 0.0001));
    expect(comments.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('options scroll to the top before dragging the glass panel', (
    tester,
  ) async {
    await _pumpPlayer(
      tester,
      size: const Size(812, 375),
      theme: const NoraDarkTheme(),
      textScale: 2,
    );
    await tester.pumpAndSettle();
    final fullPage = tester.getRect(_bottomControls);
    await tester.tap(find.byTooltip('更多选项'));
    await tester.pumpAndSettle();
    final menu = find.text('播放选项');
    final glass = find.ancestor(
      of: menu,
      matching: find.byType(BackdropFilter),
    );
    final scrollView = find.ancestor(
      of: menu,
      matching: find.byType(SingleChildScrollView),
    );
    final position = tester
        .widget<SingleChildScrollView>(scrollView)
        .controller!
        .position;
    final settled = tester.getRect(glass);
    expect(tester.getRect(_bottomControls), fullPage);
    position.jumpTo(120);
    await tester.pumpAndSettle();

    final drag = await tester.startGesture(
      tester.getTopLeft(scrollView) + const Offset(200, 28),
    );
    await drag.moveBy(const Offset(0, 24));
    await drag.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(position.pixels, inExclusiveRange(0.0, 120.0));
    expect(tester.getRect(glass), settled);
    await drag.moveBy(Offset(0, position.pixels + 40));
    await tester.pump();
    expect(position.pixels, 0.0);
    expect(tester.getRect(glass).top, greaterThan(settled.top));
    await drag.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(tester.getRect(glass), settled);
    expect(position.pixels, greaterThan(0.0));
    await drag.up();

    await tester.tapAt(Offset(settled.center.dx, settled.top / 2));
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    expect(tester.takeException(), isNull);
  });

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
