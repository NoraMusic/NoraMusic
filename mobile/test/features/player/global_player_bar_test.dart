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

  void updatePlayback(PlayerState playback) {
    state = playback;
  }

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

PlayerState _activeState({String trackId = 't1'}) {
  final track = Track(
    key: SongKey(sourceCode: SourceCode.kw, remoteSongId: trackId),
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
      expect(
        tabBar.effectiveBarStyle.color,
        noraFloatingCapsuleTint(noraLightTokens),
      );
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

  testWidgets('rotates artwork and interpolates only normal playback updates', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(812, 375));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final initial = _activeState();
    final notifier = _TestPlayer(initial);
    await tester.pumpWidget(_wrap(dark: true, notifier: notifier));
    final bar = find.byType(GlobalPlayerBar);
    final rotation = find.descendant(
      of: bar,
      matching: find.byType(RotationTransition),
    );
    final ring = find.descendant(
      of: bar,
      matching: find.byType(CircularProgressIndicator),
    );
    double turns() => tester.widget<RotationTransition>(rotation).turns.value;
    double progress() => tester.widget<CircularProgressIndicator>(ring).value!;

    final initialTurns = turns();
    final updated = initial.copyWith(
      playbackPosition: const Duration(milliseconds: 72200),
    );
    notifier.updatePlayback(updated);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(turns(), greaterThan(initialTurns));
    expect(progress(), closeTo(72.1 / 240, 0.000001));

    notifier.updatePlayback(updated.copyWith(isPlaying: false));
    await tester.pump();
    final pausedTurns = turns();
    await tester.pump(const Duration(milliseconds: 300));
    expect(turns(), pausedTurns);
    expect(progress(), closeTo(72.2 / 240, 0.000001));

    notifier.updatePlayback(updated);
    await tester.pump();
    expect(turns(), pausedTurns);
    await tester.pump(const Duration(milliseconds: 100));
    expect(turns(), greaterThan(pausedTurns));

    final seek = updated.copyWith(
      playbackPosition: const Duration(seconds: 90),
    );
    notifier.updatePlayback(seek);
    await tester.pump();
    expect(progress(), 90 / 240);

    notifier.updatePlayback(seek.copyWith(isLoading: true));
    await tester.pump();
    final bufferingTurns = turns();
    await tester.pump(const Duration(milliseconds: 300));
    expect(turns(), bufferingTurns);

    notifier.updatePlayback(_activeState(trackId: 't2').copyWith(progress: 0));
    await tester.pump();
    expect(turns(), 0.0);
    expect(progress(), 0.0);
    expect(tester.takeException(), isNull);
  });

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
          expect(
            find.descendant(
              of: find.byType(GlobalPlayerBar),
              matching: find.byType(RotationTransition),
            ),
            findsNothing,
          );
          notifier.updatePlayback(
            _activeState().copyWith(
              playbackPosition: const Duration(milliseconds: 72200),
            ),
          );
          await tester.pump();
          expect(
            tester
                .widget<CircularProgressIndicator>(
                  find.byType(CircularProgressIndicator),
                )
                .value,
            closeTo(72.2 / 240, 0.000001),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
