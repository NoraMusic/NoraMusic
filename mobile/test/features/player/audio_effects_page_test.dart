import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/presentation/audio_effects_page.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';

class _FakeEffects implements AudioEffectGateway {
  final calls = <(int?, AudioEffectSettings)>[];
  Completer<AudioEffectCapabilities>? pending;
  bool fail = false;

  @override
  Future<AudioEffectCapabilities> apply(
    int? sessionId,
    AudioEffectSettings settings,
  ) async {
    calls.add((sessionId, settings));
    if (fail) throw StateError('Unavailable');
    if (pending != null) return pending!.future;
    return const AudioEffectCapabilities(
      equalizer: true,
      reverb: true,
      balance: true,
      compressor: true,
    );
  }
}

void main() {
  testWidgets(
    'player effects apply to the current session without persistence',
    (tester) async {
      final effects = _FakeEffects();
      final container = ProviderContainer(
        overrides: [
          audioEffectGatewayProvider.overrideWithValue(effects),
          audioEffectSessionProvider.overrideWith((ref) => Stream.value(42)),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildThemeData(noraLightTokens),
            home: const AudioEffectsPage(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();

      await tester.tap(find.text('摇滚'));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();

      expect(effects.calls, isNotEmpty);
      expect(effects.calls.last.$1, 42);
      expect(effects.calls.last.$2.bands, equalizerPresets['摇滚']);
      expect(effects.calls.last.$2.quality, AudioQuality.high);
      expect(
        container.read(audioEffectsProvider).settings.bands,
        isNot(equals(equalizerPresets['摇滚'])),
      );
    },
  );

  testWidgets('switching tracks resets temporary effects', (tester) async {
    final effects = _FakeEffects();
    final tracks = StreamController<String?>();
    addTearDown(tracks.close);
    final container = ProviderContainer(
      overrides: [
        audioEffectTrackProvider.overrideWith((ref) => tracks.stream),
        audioEffectGatewayProvider.overrideWithValue(effects),
        audioEffectSessionProvider.overrideWith((ref) => Stream.value(42)),
      ],
    );
    addTearDown(container.dispose);
    // The app root keeps this controller active after the effects page closes.
    container.listen(audioEffectsProvider, (_, _) {});

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const AudioEffectsPage(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();

    await tester.tap(find.text('摇滚'));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(effects.calls.last.$2.bands, equalizerPresets['摇滚']);

    await tester.pumpWidget(const SizedBox.shrink());
    tracks.add('second');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();

    expect(effects.calls.last.$2.bands, List<int>.filled(10, 0));
    expect(effects.calls.last.$2.bass, isFalse);
    expect(effects.calls.last.$2.reverb, isFalse);
    expect(effects.calls.last.$2.compressor, isFalse);
  });

  testWidgets('cached session enables controls and reopening retains edits', (
    tester,
  ) async {
    final effects = _FakeEffects();
    final container = ProviderContainer(
      overrides: [
        audioEffectGatewayProvider.overrideWithValue(effects),
        audioEffectSessionProvider.overrideWith((ref) => Stream.value(42)),
      ],
    );
    addTearDown(container.dispose);
    container.listen(audioEffectSessionProvider, (_, _) {});
    await tester.pump();
    container.listen(audioEffectsProvider, (_, _) {});
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();

    Future<void> mount() => tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const AudioEffectsPage(),
        ),
      ),
    );
    await mount();
    expect(
      tester.widget<Slider>(find.byType(Slider).first).onChanged,
      isNotNull,
    );
    await tester.tap(find.text('人声'));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(effects.calls.last.$2.bands, equalizerPresets['人声']);
    await tester.pumpWidget(const SizedBox.shrink());
    await mount();
    expect(tester.widget<Slider>(find.byType(Slider).first).value, -2);
    await tester.pump(const Duration(milliseconds: 150));
    expect(effects.calls.last.$2.bands, equalizerPresets['人声']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'late temporary apply cannot overwrite next song global effects',
    (tester) async {
      final effects = _FakeEffects();
      final tracks = StreamController<String?>();
      addTearDown(tracks.close);
      final container = ProviderContainer(
        overrides: [
          audioEffectGatewayProvider.overrideWithValue(effects),
          audioEffectTrackProvider.overrideWith((ref) => tracks.stream),
          audioEffectSessionProvider.overrideWith((ref) => Stream.value(42)),
        ],
      );
      addTearDown(container.dispose);
      container.listen(audioEffectsProvider, (_, _) {});
      await tester.pump();
      final controller = container.read(audioEffectsProvider.notifier);
      controller.setPreset('古典');
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      final pending = effects.pending = Completer<AudioEffectCapabilities>();
      controller.setTemporary(
        AudioEffectSettings(bass: true, compressor: true),
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      tracks.add('next-song');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      effects.pending = null;
      pending.complete(const AudioEffectCapabilities(equalizer: true));
      await tester.pump();
      expect(effects.calls.last.$2.bands, equalizerPresets['古典']);
      expect(effects.calls.last.$2.bass, isFalse);
      expect(effects.calls.last.$2.compressor, isFalse);
      expect(container.read(audioEffectsProvider).temporarySettings, isNull);
    },
  );

  testWidgets('failed temporary apply can retry without losing edits', (
    tester,
  ) async {
    final effects = _FakeEffects();
    final container = ProviderContainer(
      overrides: [
        audioEffectGatewayProvider.overrideWithValue(effects),
        audioEffectSessionProvider.overrideWith((ref) => Stream.value(42)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const AudioEffectsPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    effects.fail = true;
    await tester.tap(find.text('摇滚'));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('重试应用'), findsOneWidget);
    effects.fail = false;
    await tester.tap(find.text('重试应用'));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('重试应用'), findsNothing);
    expect(effects.calls.last.$2.bands, equalizerPresets['摇滚']);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
