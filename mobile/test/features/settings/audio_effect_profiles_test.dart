import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';
import 'package:noramusic/infrastructure/audio/audio_route_gateway.dart';

class _FakeEffects implements AudioEffectGateway {
  final calls = <AudioEffectSettings>[];

  @override
  Future<AudioEffectCapabilities> apply(
    int? sessionId,
    AudioEffectSettings settings,
  ) async {
    calls.add(settings);
    return const AudioEffectCapabilities(equalizer: true);
  }
}

Future<void> settle() async {
  await Future<void>.delayed(const Duration(milliseconds: 150));
}

void main() {
  test('device profiles use the approved conservative curves', () {
    expect(deviceEqualizerPresets[AudioProfileId.phoneSpeaker], [
      -6,
      -4,
      1,
      2,
      1,
      0,
      -1,
      -2,
      -1,
      -1,
    ]);
    expect(deviceEqualizerPresets[AudioProfileId.sagitarCar], [
      -1,
      1,
      2,
      -1,
      -2,
      0,
      2,
      2,
      1,
      -1,
    ]);
  });

  test("v1 settings migrate without changing the user's curve", () {
    final legacy = AudioEffectSettings(
      preset: '摇滚',
      bands: equalizerPresets['摇滚']!,
      bass: true,
      compressor: true,
    );
    final migrated = AudioEffectPreferences.fromJson(legacy.toJson());
    expect(migrated.autoRoute, isFalse);
    expect(migrated.manualProfile, AudioProfileId.custom);
    expect(migrated.customSettings.bands, legacy.bands);
    expect(migrated.customSettings.bass, isTrue);
    expect(migrated.customSettings.compressor, isTrue);
  });

  test('v2 bindings round trip without persisting a raw address', () {
    final preferences = AudioEffectPreferences(
      bindings: const {'bluetooth:harman-kardon': AudioProfileId.harmanSpeaker},
    );
    final restored = AudioEffectPreferences.fromJson(preferences.toJson());
    expect(
      restored.bindings['bluetooth:harman-kardon'],
      AudioProfileId.harmanSpeaker,
    );
    expect(preferences.toJson().keys, isNot(contains('address')));
  });

  test('bluetooth binding overrides the generic bluetooth profile', () async {
    final effects = _FakeEffects();
    const route = AudioRouteSnapshot(
      kind: AudioOutputKind.bluetooth,
      key: 'bluetooth:harman-kardon',
      name: 'Harman Kardon',
    );
    final container = ProviderContainer(
      overrides: [
        audioEffectGatewayProvider.overrideWithValue(effects),
        audioRouteProvider.overrideWith((ref) => Stream.value(route)),
      ],
    );
    addTearDown(container.dispose);

    container.listen(audioRouteProvider, (_, _) {});
    final controller = container.read(audioEffectsProvider.notifier);
    await settle();
    expect(
      container.read(audioEffectsProvider).activeProfile,
      AudioProfileId.bluetoothHeadphone,
    );
    controller.bindCurrentRoute(AudioProfileId.harmanSpeaker);
    await settle();
    expect(
      container.read(audioEffectsProvider).activeProfile,
      AudioProfileId.harmanSpeaker,
    );
    expect(
      effects.calls.last.bands,
      deviceEqualizerPresets[AudioProfileId.harmanSpeaker],
    );
  });
}
