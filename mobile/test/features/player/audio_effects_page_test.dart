import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/presentation/audio_effects_page.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';

class _FakeEffects implements AudioEffectGateway {
  final calls = <(int?, AudioEffectSettings)>[];

  @override
  Future<AudioEffectCapabilities> apply(
    int? sessionId,
    AudioEffectSettings settings,
  ) async {
    calls.add((sessionId, settings));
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
            theme: NoraTheme.dark,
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
      expect(effects.calls.last.$2.quality, AudioQuality.lossless);
      expect(
        container.read(audioEffectsProvider).settings.bands,
        isNot(equals(equalizerPresets['摇滚'])),
      );
    },
  );
}
