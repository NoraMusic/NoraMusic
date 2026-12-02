import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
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
  final favoriteChanges = <String>[];
  int resumes = 0;
  int playToggles = 0;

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
  void setMode(PlaybackMode mode) => state = state.copyWith(mode: mode);

  @override
  void togglePlay() => playToggles++;

  @override
  void toggleFav(String id, {Track? track}) {
    favoriteChanges.add(id);
    final favorites = {...state.favorites};
    if (!favorites.remove(id)) favorites.add(id);
    state = state.copyWith(favorites: favorites);
  }

  @override
  Future<void> resume() async {
    resumes++;
    state = state.copyWith(isPlaying: true);
  }

  void loadLyrics({bool keepPrevious = false}) =>
      state = state.copyWith(lyricsLoading: true, clearLyrics: !keepPrevious);

  void clearLyrics() =>
      state = state.copyWith(clearLyrics: true, lyricsLoading: false);

  void updatePosition(Duration position) {
    state = state.copyWith(
      playbackPosition: position,
      progress: position.inSeconds,
    );
  }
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
  tester.view.padding = FakeViewPadding(
    top: 20,
    bottom: size.height > size.width ? 34 : 20,
  );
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

Finder _controlButton(IconData icon) =>
    find.ancestor(of: find.byIcon(icon), matching: find.byType(IconButton));

final _sequenceIcon = find.byKey(const ValueKey('sequence-playback-icon'));
final _sequenceButton = find.ancestor(
  of: _sequenceIcon,
  matching: find.byType(IconButton),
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
  testWidgets('lyric preview only animates when the line changes', (
    tester,
  ) async {
    final player = _TestPlayer(_title, [
      LyricLine(start: Duration.zero, text: _lyric),
      LyricLine(start: const Duration(seconds: 50), text: _timedLyric),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [playerProvider.overrideWith(() => player)],
        child: MaterialApp(
          theme: const NoraLightTheme().build(),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, child) => PlayerBottomControls(
                track: ref.watch(playerProvider.select((s) => s.currentTrack))!,
                darkBackdrop: false,
                onShowMore: () {},
              ),
            ),
          ),
        ),
      ),
    );

    await player.resume();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(_lyric), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);

    player.updatePosition(const Duration(seconds: 50));
    await tester.pump();
    expect(find.text(_lyric), findsOneWidget);
    expect(find.text(_timedLyric), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text(_lyric), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  const configurations = [
    (size: Size(320, 640), theme: NoraLightTheme(), textScale: 2.0),
    (size: Size(375, 812), theme: NoraDarkTheme(), textScale: 1.4),
    (size: Size(390, 844), theme: NoraLightTheme(), textScale: 1.0),
    (size: Size(430, 932), theme: NoraDarkTheme(), textScale: 1.0),
    (size: Size(812, 375), theme: NoraDarkTheme(), textScale: 2.0),
    (size: Size(800, 1024), theme: NoraDarkTheme(), textScale: 1.0),
  ];

  for (final configuration in configurations) {
    final (:size, :theme, :textScale) = configuration;
    testWidgets('playback groups at ${size.width}', (tester) async {
      await _pumpPlayer(tester, size: size, theme: theme, textScale: textScale);
      Rect button(IconData icon) => tester.getRect(_controlButton(icon));
      Rect glyph(IconData icon) => tester.getRect(find.byIcon(icon));

      final heart = button(Icons.favorite_border_rounded);
      final more = button(Icons.more_horiz_rounded);
      final previous = button(Icons.skip_previous_rounded);
      final next = button(Icons.skip_next_rounded);
      final queue = button(Icons.queue_music_rounded);
      final mode = tester.getRect(_sequenceButton);
      final play = button(Icons.play_arrow_rounded);
      final title = _inBottomControls(find.text(_title));
      final artist = find.text(_artist);
      final lyric = _inBottomControls(find.text(_lyric));
      final rail = tester.getRect(_rail);
      final elapsed = tester.getRect(find.text('0:42'));
      final total = tester.getRect(find.text('3:30'));

      expect(
        glyph(Icons.more_horiz_rounded).center.dx,
        closeTo(glyph(Icons.queue_music_rounded).center.dx, 0.001),
      );
      expect(
        glyph(Icons.favorite_border_rounded).center.dx,
        closeTo(glyph(Icons.skip_next_rounded).center.dx, 0.001),
      );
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
      final lyricRow = _inBottomControls(
        find.byKey(const ValueKey('player-lyric-preview')),
      );
      final lyricBounds = tester.getRect(lyricRow);
      expect(lyricBounds.left, closeTo(28, 0.001));
      expect(lyricBounds.bottom, lessThan(tester.getTopLeft(title).dy));
      expect(tester.widget<Text>(lyric).maxLines, 1);
      expect(
        find.ancestor(of: title, matching: find.byType(ShaderMask)),
        findsOneWidget,
      );
      expect(rail.left, closeTo(28, 0.001));
      expect(rail.right, closeTo(size.width - 28, 0.001));
      expect(tester.getRect(_sequenceIcon).left, closeTo(rail.left, 0.001));
      expect(glyph(Icons.more_horiz_rounded).right, closeTo(rail.right, 0.001));
      expect(
        glyph(Icons.queue_music_rounded).right,
        closeTo(rail.right, 0.001),
      );
      expect(elapsed.left, closeTo(rail.left, 0.001));
      expect(total.right, closeTo(rail.right, 0.001));
      expect(elapsed.top, greaterThan(rail.bottom));
      expect(total.top, elapsed.top);

      for (final target in [heart, more, previous, next, mode, queue]) {
        expect(target.width, greaterThanOrEqualTo(44));
        expect(target.height, greaterThanOrEqualTo(44));
      }
      expect(play.width, inInclusiveRange(64, 68));
      expect(play.height, play.width);
      expect(play.center.dx, closeTo(size.width / 2, 0.001));
      expect(
        play.left - previous.right,
        closeTo(next.left - play.right, 0.001),
      );
      expect(
        previous.left - mode.right,
        greaterThan(play.left - previous.right),
      );
      expect(queue.left - next.right, greaterThan(next.left - play.right));
      expect(
        _inBottomControls(find.byType(NoraLiquidGlassSurface)),
        findsNothing,
      );
      if (size.width >= 375 && size.width <= 430) {
        expect(
          play.left - glyph(Icons.skip_previous_rounded).right,
          inInclusiveRange(24, 28),
        );
        expect(
          tester.getTopLeft(title).dy - lyricBounds.bottom,
          greaterThanOrEqualTo(12),
        );
        expect(
          size.height - play.bottom,
          greaterThanOrEqualTo(tester.view.padding.bottom + 16),
        );
      }

      final toolbar = tester.getRect(_toolbar);
      final appearance = ProviderScope.containerOf(
        tester.element(_bottomControls),
      ).read(appearanceControllerProvider.notifier);
      await appearance.setPlaybackControlsStyle(PlaybackControlsStyle.classic);
      await tester.pumpAndSettle();

      Rect glassButton(IconData icon) => tester.getRect(
        _inBottomControls(
          find.ancestor(
            of: find.byIcon(icon),
            matching: find.byType(NoraLiquidGlassSurface),
          ),
        ),
      );

      final classicPlay = glassButton(Icons.play_arrow_rounded);
      expect(classicPlay.size, const Size.square(66));
      expect(glassButton(Icons.east_rounded).left, closeTo(rail.left, 0.001));
      expect(
        glassButton(Icons.queue_music_rounded).right,
        closeTo(rail.right, 0.001),
      );
      expect(
        glassButton(Icons.favorite_border_rounded).center.dx,
        closeTo(glassButton(Icons.skip_next_rounded).center.dx, 0.001),
      );
      expect(tester.getRect(_toolbar), toolbar);
      expect(
        size.height - classicPlay.bottom,
        greaterThan(tester.view.padding.bottom),
      );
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
          _sequenceButton,
          for (final icon in [
            Icons.favorite_border_rounded,
            Icons.more_horiz_rounded,
            Icons.skip_previous_rounded,
            Icons.play_arrow_rounded,
            Icons.skip_next_rounded,
            Icons.queue_music_rounded,
          ])
            _controlButton(icon),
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
          player.loadLyrics(keepPrevious: true);
          await tester.pump(const Duration(milliseconds: 16));
          expect(_lyricsViewport, findsOneWidget);
          expect(find.byType(NoraSkeletonLine), findsNothing);

          player.loadLyrics();
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            find.descendant(
              of: find.byType(PageView),
              matching: find.byType(NoraSkeletonLine),
            ),
            findsOneWidget,
          );
          expect(find.byType(CircularProgressIndicator), findsNothing);

          player.clearLyrics();
          await tester.pump();
          await tester.pump(MotionDurations.contentFade);
          expect(
            find.descendant(
              of: find.byType(PageView),
              matching: find.text('暂无歌词'),
            ),
            findsOneWidget,
          );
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

  testWidgets('favorite and mode controls follow player state', (tester) async {
    final player = await _pumpPlayer(
      tester,
      size: const Size(430, 932),
      theme: const NoraDarkTheme(),
      textScale: 1,
      lines: const [],
    );
    expect(_inBottomControls(find.text('暂无歌词')), findsOneWidget);

    final favorite = _inBottomControls(find.byTooltip('收藏歌曲'));
    final unfavorite = _inBottomControls(find.byTooltip('取消收藏'));
    await tester.tap(favorite);
    await tester.pumpAndSettle();
    final heart = _inBottomControls(_controlButton(Icons.favorite_rounded));
    expect(heart, findsOneWidget);
    expect(tester.widget<IconButton>(heart).isSelected, isTrue);
    await tester.tap(unfavorite);
    await tester.pumpAndSettle();
    expect(favorite, findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            _inBottomControls(_controlButton(Icons.favorite_border_rounded)),
          )
          .isSelected,
      isFalse,
    );
    expect(player.favoriteChanges, ['local:controls', 'local:controls']);

    final modeSize = tester.getSize(_sequenceIcon);
    final modeButton = _inBottomControls(find.byTooltip(RegExp(r'^切换播放模式')));
    for (final nextGlyph in [
      find.byIcon(Icons.repeat_rounded),
      find.byIcon(Icons.shuffle_rounded),
      find.byIcon(Icons.repeat_one_rounded),
      _sequenceIcon,
    ]) {
      await tester.tap(modeButton);
      await tester.pump();
      final glyph = _inBottomControls(nextGlyph);
      expect(glyph, findsOneWidget);
      expect(tester.getSize(glyph), modeSize);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('play button responds before a quick tap is released', (
    tester,
  ) async {
    final player = await _pumpPlayer(
      tester,
      size: const Size(375, 812),
      theme: const NoraDarkTheme(),
      textScale: 1,
      disableAnimations: false,
    );
    await tester.pumpAndSettle();
    final icon = _inBottomControls(find.byIcon(Icons.play_arrow_rounded));
    final restWidth = tester.getRect(icon).width;
    final tap = await tester.startGesture(tester.getCenter(icon));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getRect(icon).width / restWidth, closeTo(0.94, 0.01));
    expect(player.playToggles, 0);

    await tap.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(icon).width, restWidth);
    expect(player.playToggles, 1);
  });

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
    final pageIndicator = find.byKey(const ValueKey('player-page-indicator'));
    expect(pageIndicator.hitTestable(), findsOneWidget);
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
      layerOpacities(pageIndicator),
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
    expect(pageIndicator.hitTestable(), findsNothing);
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

  testWidgets(
    'hidden lyrics catch up after opening and rebuild on line changes',
    (tester) async {
      final player = await _pumpPlayer(
        tester,
        size: const Size(375, 812),
        theme: const NoraDarkTheme(),
        textScale: 1,
        lines: [
          LyricLine(start: Duration.zero, text: _lyric),
          LyricLine(start: const Duration(seconds: 45), text: _timedLyric),
          LyricLine(start: const Duration(seconds: 80), text: '第三行歌词'),
        ],
      );
      await tester.pumpAndSettle();
      final lyrics = find.byType(CenteredLyrics, skipOffstage: false);
      final hidden = tester.widget<CenteredLyrics>(lyrics);
      expect(hidden.followPlayback, isFalse);
      expect(hidden.activeIndex, 0);

      player.updatePosition(const Duration(seconds: 60));
      await tester.pump();
      expect(tester.widget<CenteredLyrics>(lyrics), same(hidden));

      await tester.drag(find.byType(VinylRecord), const Offset(-245, 0));
      await tester.pumpAndSettle();
      final visible = tester.widget<CenteredLyrics>(lyrics);
      expect(visible.followPlayback, isTrue);
      expect(visible.activeIndex, 1);

      player.updatePosition(const Duration(milliseconds: 60350));
      await tester.pump();
      expect(tester.widget<CenteredLyrics>(lyrics), same(visible));

      player.updatePosition(const Duration(seconds: 80));
      await tester.pumpAndSettle();
      expect(tester.widget<CenteredLyrics>(lyrics).activeIndex, 2);
    },
  );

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
      disableAnimations: false,
    );
    final appearance = ProviderScope.containerOf(
      tester.element(_bottomControls),
    ).read(appearanceControllerProvider.notifier);
    final thumb = find.byKey(const ValueKey('progress-thumb'));
    for (final style in PlaybackControlsStyle.values) {
      await appearance.setPlaybackControlsStyle(style);
      await tester.pumpAndSettle();
      final classic = style == PlaybackControlsStyle.classic;
      final rail = tester.getRect(_rail);
      final restSize = tester.getSize(thumb);
      expect(rail.height, classic ? 4.0 : inInclusiveRange(3, 4));
      expect(restSize.width, inInclusiveRange(10, 12));
      expect(restSize.height, restSize.width);

      player.seeks.clear();
      await tester.tapAt(Offset(rail.left + 1, rail.center.dy));
      expect(player.seeks.single, closeTo(1 / rail.width, 0.001));
      await tester.pumpAndSettle();

      final drag = await tester.startGesture(rail.center);
      await drag.moveBy(const Offset(24, 0));
      await drag.moveTo(Offset(rail.right + 10, rail.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('3:30'), findsNWidgets(2));
      expect(tester.getSize(_rail).height, classic ? 6.0 : rail.height);
      final dragSize = tester.getSize(thumb);
      expect(dragSize.width, inInclusiveRange(14, 16));
      await drag.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(
        tester.getSize(thumb).width,
        inExclusiveRange(restSize.width, dragSize.width),
      );
      await tester.pumpAndSettle();

      expect(player.seeks, [closeTo(1 / rail.width, 0.001), 1.0]);
      expect(tester.getSize(thumb), restSize);
      expect(tester.takeException(), isNull);
    }
  });
}
