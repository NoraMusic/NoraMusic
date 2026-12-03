import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/audio_effects_page.dart';
import 'package:noramusic/features/player/presentation/player_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_bottom_controls.dart';
import 'package:noramusic/features/player/presentation/player_glass_panel.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/player/presentation/song_metadata.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/features/settings/presentation/remaining_pages.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';
import 'package:noramusic/infrastructure/audio/audio_route_gateway.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';

class _TestPlayer extends PlayerNotifier {
  _TestPlayer(this._initial);

  final PlayerState _initial;

  @override
  PlayerState build() => _initial;
}

class _TestAudioEffectsController extends AudioEffectsController {
  @override
  AudioEffectsState build() => AudioEffectsState(
    settings: AudioEffectSettings(),
    preferences: AudioEffectPreferences(),
    route: const AudioRouteSnapshot(
      kind: AudioOutputKind.builtinSpeaker,
      key: 'v2417a',
      name: 'V2417A',
    ),
    activeProfile: AudioProfileId.flat,
    profileSource: '设备绑定',
    capabilities: const AudioEffectCapabilities(
      equalizer: true,
      reverb: true,
      compressor: true,
    ),
    sessionId: 1,
  );
}

PlayerState _samplePlayerState() {
  final track = Track(
    key: SongKey(sourceCode: SourceCode('kg'), remoteSongId: 'song_1'),
    title: '慌啥子嘛',
    artists: const [ArtistRef(name: '赵本山')],
    album: const AlbumRef(title: '慌啥子嘛 (赵本山版)'),
    duration: const Duration(minutes: 3, seconds: 9),
    sourceLabel: 'kg',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
  final item = PlaybackQueueItem(track: track, catalogTrack: track);
  return PlayerState(
    currentTrack: item,
    catalogTrack: track,
    catalogTracks: {item.id: track},
    queue: [item],
    isPlaying: true,
  );
}

SongMetadata _sampleSongMetadata(PlayerState state) {
  final item = state.currentTrack!;
  return SongMetadata(
    track: item,
    catalog: state.catalogTrack,
    file: const SongFileMetadata(
      path: '/music/cache/song_1.mp3',
      origin: SongFileOrigin.playbackCache,
      sizeBytes: 7500000,
      container: 'MP3',
      header: LocalAudioHeader(
        encoding: 'MPEG-1 Layer 3',
        bitrateKbps: '320',
        sampleRateHz: '44100',
        bitsPerSample: '16',
      ),
    ),
  );
}

Widget _wrapPage({
  required bool dark,
  required double textScale,
  Widget? child,
  GoRouter? router,
}) {
  final appTheme = dark ? const NoraDarkTheme() : const NoraLightTheme();
  final tokens = appTheme.tokens;
  final theme = ThemeData(brightness: tokens.brightness, extensions: [tokens]);
  final state = _samplePlayerState();
  Widget applyMediaQuery(BuildContext context, Widget? child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: true,
    ),
    child: child!,
  );

  return ProviderScope(
    overrides: [
      playerProvider.overrideWith(() => _TestPlayer(state)),
      audioEffectsProvider.overrideWith(_TestAudioEffectsController.new),
      activeThemeProvider.overrideWithValue(appTheme),
      appearanceEffectiveThemeProvider.overrideWithValue(appTheme),
      songMetadataProvider.overrideWith(
        (ref, key) async => _sampleSongMetadata(state),
      ),
    ],
    child: router == null
        ? MaterialApp(theme: theme, builder: applyMediaQuery, home: child)
        : MaterialApp.router(
            theme: theme,
            builder: applyMediaQuery,
            routerConfig: router,
          ),
  );
}

void main() {
  final viewConfigs = [
    (size: const Size(375, 812), dark: false, textScale: 1.35),
    (size: const Size(375, 812), dark: true, textScale: 1.35),
    (size: const Size(812, 375), dark: false, textScale: 1.0),
  ];

  testWidgets(
    'AudioEffectsPage keeps its header transparent above the scrolling panels',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.reset);
      for (final config in viewConfigs) {
        tester.view.physicalSize = config.size;

        await tester.pumpWidget(
          _wrapPage(
            dark: config.dark,
            textScale: config.textScale,
            child: const AudioEffectsPage(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(NoraPageBackdrop), findsOneWidget);
        expect(find.byType(PlayerBackdrop), findsNothing);
        expect(find.byType(LiquidGlassBatch), findsWidgets);
        expect(find.byType(PlayerGlassPanel), findsWidgets);

        final title = find.text('当前歌曲音效');
        final titleBounds = tester.getRect(title);
        final list = find.byType(ListView);
        final listTop = tester.getTopLeft(list).dy;
        final frostedHeader = find.ancestor(
          of: title,
          matching: find.byType(BackdropFilter),
        );
        expect(titleBounds.center.dx, closeTo(config.size.width / 2, 0.001));
        expect(titleBounds.top, greaterThan(24));
        expect(listTop, greaterThan(titleBounds.bottom));
        expect(frostedHeader, findsNothing);

        final scrollable = find.descendant(
          of: list,
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pump();
        expect(find.text('低音增强'), findsOneWidget);
        expect(tester.getRect(title), titleBounds);
        expect(tester.getTopLeft(list).dy, listTop);
        expect(frostedHeader, findsNothing);
        expect(find.byTooltip('重置临时音效').hitTestable(), findsOneWidget);

        final panels = tester.widgetList<NoraLiquidGlassSurface>(
          find.descendant(
            of: find.byType(PlayerGlassPanel),
            matching: find.byType(NoraLiquidGlassSurface),
          ),
        );
        expect(panels, isNotEmpty);
        for (final surface in panels) {
          expect(surface.lite, isFalse);
          expect(surface.enableBlur, isTrue);
        }
        position.jumpTo(0);
        await tester.pump();
        expect(frostedHeader, findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets(
    'DriveModePage has a standard page background and glass controls without overflow',
    (tester) async {
      for (final config in viewConfigs) {
        await tester.binding.setSurfaceSize(config.size);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _wrapPage(
            dark: config.dark,
            textScale: config.textScale,
            child: const DriveModePage(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(NoraPageBackdrop), findsOneWidget);
        expect(find.byType(PlayerBackdrop), findsNothing);
        expect(find.byType(LiquidGlassBatch), findsWidgets);
        expect(find.byType(PlayerGlassPanel), findsNWidgets(2));
        expect(find.text('驾驶模式'), findsOneWidget);
        expect(find.text('专注驾驶，注意安全'), findsOneWidget);

        final glassSurfaces = tester.widgetList<NoraLiquidGlassSurface>(
          find.descendant(
            of: find.byType(PlayerGlassPanel),
            matching: find.byType(NoraLiquidGlassSurface),
          ),
        );
        for (final surface in glassSurfaces) {
          expect(surface.lite, isFalse);
          expect(surface.enableBlur, isTrue);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'SongInfoPage has a standard page background and glass metadata panels without overflow',
    (tester) async {
      for (final config in viewConfigs) {
        await tester.binding.setSurfaceSize(config.size);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _wrapPage(
            dark: config.dark,
            textScale: config.textScale,
            child: const SongInfoPage(trackKey: 'kg:song_1'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(NoraPageBackdrop), findsOneWidget);
        expect(find.byType(PlayerBackdrop), findsNothing);
        expect(find.byType(LiquidGlassBatch), findsWidgets);
        expect(find.byType(PlayerGlassPanel), findsNWidgets(5));
        expect(find.text('基本信息'), findsOneWidget);
        expect(find.text('音频参数'), findsOneWidget);
        expect(
          tester.getTopLeft(find.byType(ListView)).dy,
          greaterThan(tester.getBottomLeft(find.text('歌曲信息')).dy),
        );

        final panels = tester.widgetList<NoraLiquidGlassSurface>(
          find.descendant(
            of: find.byType(PlayerGlassPanel),
            matching: find.byType(NoraLiquidGlassSurface),
          ),
        );
        for (final surface in panels) {
          expect(surface.lite, isFalse);
          expect(surface.enableBlur, isTrue);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('opens player companion pages from playback options', (
    tester,
  ) async {
    final router = AppRouter.create(initialLocation: '/player');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      _wrapPage(dark: false, textScale: 1.0, router: router),
    );
    await tester.pumpAndSettle();

    final more = find.descendant(
      of: find.byType(PlayerBottomControls),
      matching: find.byIcon(Icons.more_horiz_rounded),
    );
    await tester.tap(more);
    await tester.pumpAndSettle();
    final menu = find.text('播放选项');
    final menuRoute = ModalRoute.of(tester.element(menu));
    for (final (label, page, back) in [
      ('音效', AudioEffectsPage, '返回'),
      ('驾驶模式', DriveModePage, '关闭'),
      ('歌曲信息', SongInfoPage, '返回'),
    ]) {
      final action = find.text(label);
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();

      final companion = find.byType(page);
      expect(companion, findsOneWidget);
      expect(
        find.descendant(of: companion, matching: find.byType(NoraPageBackdrop)),
        findsOneWidget,
      );
      expect(find.text('播放选项'), findsNothing);

      await tester.tap(find.byTooltip(back));
      await tester.pumpAndSettle();
      expect(find.byType(PlayerPage), findsOneWidget);
      expect(ModalRoute.of(tester.element(menu)), same(menuRoute));
    }
  });

  testWidgets('player output route places its title above the status list', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    final router = AppRouter.create(initialLocation: '/player/output');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      _wrapPage(dark: true, textScale: 1.4, router: router),
    );
    await tester.pumpAndSettle();

    final title = tester.getRect(find.text('音频输出设备'));
    expect(title.top, greaterThan(24));
    expect(
      tester.getTopLeft(find.byType(ListView)).dy,
      greaterThan(title.bottom),
    );
    expect(find.text('当前播放使用系统默认音频输出。'), findsOneWidget);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerPage), findsOneWidget);
  });
}
