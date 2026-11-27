import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/features/settings/presentation/audio_effects_page.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';
import 'package:noramusic/infrastructure/audio/audio_route_gateway.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

class _FakeAudioEffectGateway implements AudioEffectGateway {
  _FakeAudioEffectGateway({
    this.capabilities = const AudioEffectCapabilities(),
  });

  AudioEffectCapabilities capabilities;
  final List<(int?, AudioEffectSettings)> calls = [];

  @override
  Future<AudioEffectCapabilities> apply(
    int? sessionId,
    AudioEffectSettings settings,
  ) async {
    calls.add((sessionId, settings));
    return capabilities;
  }
}

class _FakeAudioRouteGateway implements AudioRouteGateway {
  final StreamController<AudioRouteSnapshot> _controller =
      StreamController<AudioRouteSnapshot>.broadcast();
  AudioRouteSnapshot? _current;

  @override
  Stream<AudioRouteSnapshot> get routes => _controller.stream;

  @override
  Future<AudioRouteSnapshot?> current() async => _current;

  Future<void> dispose() => _controller.close();
}

Future<void> _pumpUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Widget _buildTestApp({
  required LibraryPersistence persistence,
  required _FakeAudioEffectGateway effectGateway,
  required _FakeAudioRouteGateway routeGateway,
  int? sessionId,
  AudioRouteSnapshot? initialRoute,
  bool dark = false,
  double textScale = 1.0,
}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  final router = GoRouter(
    initialLocation: '/settings/effects',
    routes: [
      GoRoute(
        path: '/settings',
        builder: (context, state) => const Scaffold(body: Text('settings')),
      ),
      GoRoute(
        path: '/settings/effects',
        builder: (context, state) => const AudioEffectsPage(),
      ),
      GoRoute(
        path: '/settings/output',
        builder: (context, state) => const Scaffold(body: Text('output')),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      libraryPersistenceProvider.overrideWithValue(persistence),
      audioEffectGatewayProvider.overrideWithValue(effectGateway),
      audioRouteGatewayProvider.overrideWithValue(routeGateway),
      audioEffectSessionProvider.overrideWith(
        (ref) =>
            sessionId == null ? const Stream.empty() : Stream.value(sessionId),
      ),
      audioRouteProvider.overrideWith((ref) async* {
        if (initialRoute != null) yield initialRoute;
        yield* routeGateway.routes;
      }),
    ],
    child: MaterialApp.router(
      theme: ThemeData(
        brightness: tokens.brightness,
        useMaterial3: true,
        extensions: [tokens],
      ),
      builder: (context, child) {
        final data = MediaQuery.of(context);
        return MediaQuery(
          data: data.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      routerConfig: router,
    ),
  );
}

void main() {
  testWidgets(
    'idle session renders streamlined quality tiles, inline route bar, studio EQ, and 2x2 DSP grid without verbose copy',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      final effectGateway = _FakeAudioEffectGateway();
      final routeGateway = _FakeAudioRouteGateway();
      addTearDown(routeGateway.dispose);

      await tester.pumpWidget(
        _buildTestApp(
          persistence: persistence,
          effectGateway: effectGateway,
          routeGateway: routeGateway,
        ),
      );
      await _pumpUi(tester);

      expect(find.text('音质与音效'), findsOneWidget);
      expect(find.text('音质'), findsOneWidget);
      expect(find.text('流畅'), findsOneWidget);
      expect(find.text('128 kbps'), findsOneWidget);
      expect(find.text('高品'), findsOneWidget);
      expect(find.text('320 kbps'), findsOneWidget);
      expect(find.text('无损'), findsOneWidget);
      expect(find.text('FLAC'), findsOneWidget);
      expect(find.text('本机输出'), findsOneWidget);
      expect(find.text('自动切换'), findsOneWidget);
      expect(find.text('均衡器'), findsOneWidget);
      expect(find.text('播放后可调'), findsOneWidget);
      expect(find.text('音效增强'), findsOneWidget);
      expect(find.text('低音增强'), findsOneWidget);
      expect(find.text('环绕混响'), findsOneWidget);
      expect(find.text('声道平衡'), findsOneWidget);
      expect(find.text('动态压缩'), findsOneWidget);
      expect(find.text('输出设备 A/B 对比'), findsOneWidget);

      // Repetitive prose must not appear.
      expect(find.text('等待播放会话'), findsNothing);
      expect(find.textContaining('资源不可用时逐级尝试'), findsNothing);

      // All 3 quality tiles share identical rendered height.
      final card1 = tester.getSize(
        find.ancestor(of: find.text('流畅'), matching: find.byType(InkWell)).first,
      );
      final card2 = tester.getSize(
        find.ancestor(of: find.text('高品'), matching: find.byType(InkWell)).first,
      );
      final card3 = tester.getSize(
        find.ancestor(of: find.text('无损'), matching: find.byType(InkWell)).first,
      );
      expect(card1.height, card2.height);
      expect(card2.height, card3.height);

      // Tapping 无损 persists lossless quality.
      await tester.tap(find.text('无损'));
      await _pumpUi(tester);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AudioEffectsPage)),
      );
      expect(
        container.read(audioEffectsProvider).settings.quality,
        AudioQuality.lossless,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'active session supports EQ presets, quick zeroing, direct DSP bento toggle, and header reset dialog',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      final effectGateway = _FakeAudioEffectGateway(
        capabilities: const AudioEffectCapabilities(
          equalizer: true,
          reverb: true,
          balance: true,
          compressor: true,
        ),
      );
      final routeGateway = _FakeAudioRouteGateway();
      addTearDown(routeGateway.dispose);

      await tester.pumpWidget(
        _buildTestApp(
          persistence: persistence,
          effectGateway: effectGateway,
          routeGateway: routeGateway,
          sessionId: 42,
        ),
      );
      await _pumpUi(tester);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AudioEffectsPage)),
      );
      expect(container.read(audioEffectsProvider).capabilities.equalizer, isTrue);

      // Select genre preset 摇滚 -> shows 归零 pill button and updates bands.
      await tester.ensureVisible(find.text('摇滚'));
      await tester.tap(find.text('摇滚'));
      await _pumpUi(tester);

      expect(
        container.read(audioEffectsProvider).settings.bands,
        equalizerPresets['摇滚'],
      );
      expect(find.text('归零'), findsOneWidget);

      // Tap 归零 -> resets bands to flat and hides 归零.
      await tester.ensureVisible(find.text('归零'));
      await tester.tap(find.text('归零'));
      await _pumpUi(tester);

      expect(
        container.read(audioEffectsProvider).settings.bands,
        List.filled(10, 0),
      );
      expect(find.text('归零'), findsNothing);

      // Select device profile 手机外放.
      await tester.ensureVisible(find.text('手机外放'));
      await tester.tap(find.text('手机外放'));
      await _pumpUi(tester);
      expect(
        container.read(audioEffectsProvider).activeProfile,
        AudioProfileId.phoneSpeaker,
      );

      // Tap 声道平衡 Bento tile directly -> reveals balance slider.
      await tester.ensureVisible(find.text('声道平衡'));
      await tester.tap(find.text('声道平衡'));
      await _pumpUi(tester);
      expect(find.byKey(const ValueKey('audio-balance')), findsOneWidget);

      // Tap header 全部重置 icon button and confirm dialog.
      await tester.tap(find.byTooltip('全部重置'));
      await _pumpUi(tester);

      expect(find.text('重置音质与音效？'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '重置'));
      await _pumpUi(tester);

      final resetState = container.read(audioEffectsProvider);
      expect(resetState.settings.quality, AudioQuality.high);
      expect(resetState.settings.balanceEnabled, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'unknown bluetooth route triggers binding dialog and multi-viewport/theme layouts do not overflow',
    (tester) async {
      final scenarios = <({bool dark, Size size, double textScale})>[
        (dark: false, size: const Size(375, 812), textScale: 1.0),
        (dark: true, size: const Size(375, 812), textScale: 1.6),
        (dark: true, size: const Size(812, 375), textScale: 1.0),
      ];

      for (final scenario in scenarios) {
        await tester.binding.setSurfaceSize(scenario.size);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final persistence = LibraryPersistence();
        addTearDown(persistence.dispose);
        final effectGateway = _FakeAudioEffectGateway(
          capabilities: const AudioEffectCapabilities(equalizer: true),
        );
        final routeGateway = _FakeAudioRouteGateway();
        addTearDown(routeGateway.dispose);

        await tester.pumpWidget(
          _buildTestApp(
            persistence: persistence,
            effectGateway: effectGateway,
            routeGateway: routeGateway,
            sessionId: 7,
            initialRoute: const AudioRouteSnapshot(
              kind: AudioOutputKind.bluetooth,
              key: 'bt:airpods',
              name: 'AirPods Pro',
            ),
            dark: scenario.dark,
            textScale: scenario.textScale,
          ),
        );
        await _pumpUi(tester);

        expect(find.text('这个蓝牙设备用于？'), findsOneWidget);
        await tester.tap(find.text(AudioProfileId.bluetoothHeadphone.label).last);
        await _pumpUi(tester);

        expect(find.text('绑定设备音色'), findsNothing);
        expect(find.text('AirPods Pro'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
