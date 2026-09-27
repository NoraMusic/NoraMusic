import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('noramusic/audio_effects');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'bridge sends complete snapshots, deadlines and increasing revisions',
    () async {
      final calls = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'apply');
        calls.add(call.arguments as Map<Object?, Object?>);
        return {
          'equalizer': true,
          'balance': true,
          'compressor': true,
          'reverb': false,
        };
      });
      final gateway = AndroidAudioEffectGateway();
      final before = DateTime.now().millisecondsSinceEpoch;
      final capabilities = await gateway.apply(
        18,
        AudioEffectSettings(bass: true),
      );
      await gateway.apply(null, AudioEffectSettings());
      expect(capabilities.equalizer, true);
      expect(capabilities.reverb, false);
      expect(calls.first['sessionId'], 18);
      expect(calls.first['bass'], true);
      expect(calls.first['bands'], hasLength(10));
      expect(calls.first['deadline'] as int, greaterThan(before));
      expect(calls.last['sessionId'], isNull);
      expect(
        calls.last['revision'] as int,
        greaterThan(calls.first['revision'] as int),
      );
    },
  );

  test(
    'platform failure is not converted to a successful capability response',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'AUDIO_EFFECT_FAILED');
      });
      await expectLater(
        AndroidAudioEffectGateway().apply(18, AudioEffectSettings()),
        throwsA(isA<PlatformException>()),
      );
    },
  );
}
