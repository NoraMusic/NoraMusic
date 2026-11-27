import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

class _TestPlayer extends PlayerNotifier {
  _TestPlayer(this._initial);

  final PlayerState _initial;
  int toggleCalls = 0;
  int nextCalls = 0;
  int prevCalls = 0;

  @override
  PlayerState build() => _initial;

  @override
  void togglePlay() {
    toggleCalls += 1;
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  @override
  void next({bool loop = false}) {
    nextCalls += 1;
  }

  @override
  void prev() {
    prevCalls += 1;
  }
}

PlayerState _activeState() {
  final track = Track(
    key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 't1'),
    title: '直行不转弯',
    artists: const [ArtistRef(name: '头不疼')],
    duration: const Duration(minutes: 4),
    sourceLabel: 'kw',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
  return PlayerState(
    currentTrack: PlaybackQueueItem(track: track, catalogTrack: track),
    catalogTrack: track,
    isPlaying: true,
    progress: 72,
    playbackDuration: const Duration(minutes: 4),
  );
}

Widget _wrap({
  required bool dark,
  required _TestPlayer notifier,
  double textScale = 1.0,
  bool disableMotion = false,
  int selectedIndex = 1,
  ValueChanged<int>? onChanged,
}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  return ProviderScope(
    overrides: [playerProvider.overrideWith(() => notifier)],
    child: MaterialApp(
      theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableMotion,
        ),
        child: child!,
      ),
      home: Builder(
        builder: (context) {
          final tabBar = buildNoraLiquidTabBar(
            context,
            selectedIndex: selectedIndex,
            onChanged: onChanged ?? (_) {},
          );
          return Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                const SizedBox.expand(),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 74,
                  child: GlobalPlayerBar(),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: Center(child: tabBar),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

void main() {
  testWidgets(
    'collapses mini-player when idle and renders floating LiquidGlassTabBar',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var tappedIndex = -1;
      final notifier = _TestPlayer(const PlayerState());
      await tester.pumpWidget(
        _wrap(
          dark: false,
          notifier: notifier,
          selectedIndex: 0,
          onChanged: (i) => tappedIndex = i,
        ),
      );
      await tester.pump();

      expect(tester.getSize(find.byType(GlobalPlayerBar)).height, 0.0);
      expect(find.byType(LiquidGlassTabBar), findsOneWidget);
      expect(find.text('发现'), findsWidgets);
      expect(find.text('我的'), findsWidgets);
      expect(
        tester.widget<LiquidGlassTabBar>(find.byType(LiquidGlassTabBar)).width,
        335.0,
      );

      await tester.tap(find.text('我的').first);
      await tester.pump();
      expect(tappedIndex, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'renders equal-width twin liquid glass capsules with transport controls',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final notifier = _TestPlayer(_activeState());
      await tester.pumpWidget(_wrap(dark: false, notifier: notifier));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('直行不转弯'), findsOneWidget);
      expect(find.text('头不疼'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final tabBar = tester.widget<LiquidGlassTabBar>(
        find.byType(LiquidGlassTabBar),
      );
      final miniPlayer = find.descendant(
        of: find.byType(GlobalPlayerBar),
        matching: find.byType(NoraLiquidGlassSurface),
      );
      final miniPlayerSurface = tester.widget<NoraLiquidGlassSurface>(
        miniPlayer,
      );
      expect(tabBar.width, 335.0);
      expect(tester.getSize(miniPlayer).width, tabBar.width);
      expect(tabBar.pillStyle.animated, isTrue);
      expect(tabBar.effectiveBarStyle.blur, greaterThan(0.0));
      expect(tabBar.effectiveBarStyle.color, const Color(0x8FFFFFFF));
      expect(miniPlayerSurface.enableBlur, isTrue);
      expect(miniPlayerSurface.lite, isFalse);
      expect(miniPlayerSurface.interactiveTouch, isTrue);
      expect(miniPlayerSurface.tint, tabBar.effectiveBarStyle.color);

      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pump();
      expect(notifier.toggleCalls, 1);

      await tester.tap(find.byIcon(Icons.skip_next_rounded));
      await tester.pump();
      expect(notifier.nextCalls, 1);

      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    for (final size in [const Size(375, 812), const Size(768, 1024)]) {
      testWidgets(
        'keeps both glass capsules with reduced motion dark=$dark size=$size',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          final notifier = _TestPlayer(_activeState());
          await tester.pumpWidget(
            _wrap(
              dark: dark,
              notifier: notifier,
              textScale: 1.35,
              disableMotion: true,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('直行不转弯'), findsOneWidget);
          expect(find.text('发现'), findsWidgets);
          expect(find.text('我的'), findsWidgets);
          final tabBar = tester.widget<LiquidGlassTabBar>(
            find.byType(LiquidGlassTabBar),
          );
          final miniPlayerSurface = tester.widget<NoraLiquidGlassSurface>(
            find.descendant(
              of: find.byType(GlobalPlayerBar),
              matching: find.byType(NoraLiquidGlassSurface),
            ),
          );
          expect(tabBar.pillStyle.animated, isFalse);
          expect(tabBar.effectiveBarStyle.blur, greaterThan(0.0));
          expect(tabBar.effectiveBarStyle.color.a, lessThan(1.0));
          expect(miniPlayerSurface.enableBlur, isTrue);
          expect(miniPlayerSurface.interactiveTouch, isFalse);
          expect(miniPlayerSurface.tint, tabBar.effectiveBarStyle.color);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
