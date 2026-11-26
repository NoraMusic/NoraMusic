import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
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
}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  return ProviderScope(
    overrides: [playerProvider.overrideWith(() => notifier)],
    child: MaterialApp(
      theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: const SizedBox.expand(),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const GlobalPlayerBar(),
              GlassBottomBar(
                child: GlassSlidingNavRow(
                  selectedIndex: 1,
                  leftItem: GlassBottomBarItem(
                    icon: Icons.explore_outlined,
                    filledIcon: Icons.explore_rounded,
                    label: '发现',
                    active: false,
                    showActivePill: false,
                    onTap: () {},
                  ),
                  rightItem: GlassBottomBarItem(
                    icon: Icons.person_outline_rounded,
                    filledIcon: Icons.person_rounded,
                    label: '我的',
                    active: true,
                    showActivePill: false,
                    onTap: () {},
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'collapses mini-player when idle and renders compact centered nav bar',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final notifier = _TestPlayer(const PlayerState());
      await tester.pumpWidget(_wrap(dark: false, notifier: notifier));
      await tester.pump();

      expect(tester.getSize(find.byType(GlobalPlayerBar)).height, 0.0);
      expect(find.text('发现'), findsOneWidget);
      expect(find.text('我的'), findsOneWidget);
      expect(tester.getSize(find.byType(GlassBottomBar)).width, 375.0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'renders floating mini-player with transport controls and no BlurStyle.outer',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final notifier = _TestPlayer(_activeState());
      await tester.pumpWidget(_wrap(dark: false, notifier: notifier));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('直行不转弯'), findsOneWidget);
      expect(find.text('头不疼'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pump();
      expect(notifier.toggleCalls, 1);

      await tester.tap(find.byIcon(Icons.skip_next_rounded));
      await tester.pump();
      expect(notifier.nextCalls, 1);

      final decoratedBoxes = tester.widgetList<DecoratedBox>(
        find.byType(DecoratedBox),
      );
      for (final box in decoratedBoxes) {
        final decoration = box.decoration;
        if (decoration is BoxDecoration && decoration.boxShadow != null) {
          for (final shadow in decoration.boxShadow!) {
            expect(shadow.blurStyle, isNot(BlurStyle.outer));
          }
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    for (final size in [const Size(375, 812), const Size(768, 1024)]) {
      testWidgets(
        'renders stacked mini-player and compact nav without overflow dark=$dark size=$size',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          final notifier = _TestPlayer(_activeState());
          await tester.pumpWidget(
            _wrap(dark: dark, notifier: notifier, textScale: 1.35),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('直行不转弯'), findsOneWidget);
          expect(find.text('发现'), findsOneWidget);
          expect(find.text('我的'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
