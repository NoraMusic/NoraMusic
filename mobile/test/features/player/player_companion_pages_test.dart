import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/audio_effects_page.dart';
import 'package:noramusic/features/player/presentation/player_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_companion_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/song_metadata.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/features/settings/presentation/remaining_pages.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';
import 'package:noramusic/infrastructure/audio/audio_route_gateway.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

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
  required Widget child,
}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  final state = _samplePlayerState();
  return ProviderScope(
    overrides: [
      playerProvider.overrideWith(() => _TestPlayer(state)),
      audioEffectsProvider.overrideWith(_TestAudioEffectsController.new),
      songMetadataProvider.overrideWith(
        (ref, key) async => _sampleSongMetadata(state),
      ),
    ],
    child: MaterialApp(
      theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: inner!,
      ),
      home: child,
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
    'AudioEffectsPage uses PlayerCompanionBackdrop and true glass panels without overflow',
    (tester) async {
      for (final config in viewConfigs) {
        await tester.binding.setSurfaceSize(config.size);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _wrapPage(
            dark: config.dark,
            textScale: config.textScale,
            child: const AudioEffectsPage(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(PlayerCompanionBackdrop), findsOneWidget);
        expect(find.byType(PlayerBackdrop), findsOneWidget);
        expect(find.byType(LiquidGlassBatch), findsWidgets);
        expect(find.byType(PlayerGlassPanel), findsAtLeastNWidgets(2));

        await tester.scrollUntilVisible(find.text('低音增强'), 200);
        await tester.pump();
        expect(find.byType(PlayerGlassPanel), findsAtLeastNWidgets(2));
        expect(find.text('低音增强'), findsOneWidget);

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

  testWidgets(
    'DriveModePage uses PlayerCompanionBackdrop and glass controls without overflow',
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

        expect(find.byType(PlayerCompanionBackdrop), findsOneWidget);
        expect(find.byType(PlayerBackdrop), findsOneWidget);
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
    'SongInfoPage uses PlayerCompanionBackdrop and glass metadata panels without overflow',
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

        expect(find.byType(PlayerCompanionBackdrop), findsOneWidget);
        expect(find.byType(PlayerBackdrop), findsOneWidget);
        expect(find.byType(LiquidGlassBatch), findsWidgets);
        expect(find.byType(PlayerGlassPanel), findsNWidgets(5));
        expect(find.text('基本信息'), findsOneWidget);
        expect(find.text('音频参数'), findsOneWidget);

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
}
