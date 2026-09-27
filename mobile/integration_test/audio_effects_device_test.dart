import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';

// Silence exercises the real PCM session without changing the user's volume.
Uint8List silence() {
  const dataLength = 44100 * 2 * 2;
  final bytes = Uint8List(44 + dataLength);
  final data = ByteData.sublistView(bytes);
  void tag(int offset, String value) =>
      bytes.setRange(offset, offset + value.length, value.codeUnits);
  tag(0, 'RIFF');
  data.setUint32(4, 36 + dataLength, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 2, Endian.little);
  data.setUint32(24, 44100, Endian.little);
  data.setUint32(28, 44100 * 4, Endian.little);
  data.setUint16(32, 4, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, dataLength, Endian.little);
  return bytes;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'real Android session applies EQ DSP and releases on replacement',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final directory = await Directory.systemTemp.createTemp('nora-effects');
      final file = await File('${directory.path}/silence.wav')
          .writeAsBytes(silence());
      final gateway = AndroidAudioEffectGateway();
      var player = AudioPlayer();
      try {
        await player.setVolume(0);
        await player
            .setFilePath(file.path)
            .timeout(const Duration(seconds: 10));
        final session = player.androidAudioSessionId;
        expect(session, isNotNull);
        final settings = AudioEffectSettings(
          bands: equalizerPresets['摇滚']!,
          bass: true,
          balanceEnabled: true,
          balance: -0.5,
          compressor: true,
        );
        final capabilities = await gateway.apply(session, settings);
        expect(capabilities.equalizer, true);
        expect(capabilities.balance, true);
        expect(capabilities.compressor, true);
        await expectLater(
          const MethodChannel('noramusic/audio_effects')
              .invokeMethod<void>('apply', {
                ...settings.toJson(),
                'sessionId': session,
                'revision': 0,
                'deadline': 0,
              }),
          throwsA(
            isA<PlatformException>().having(
              (error) => error.code,
              'code',
              'STALE_AUDIO_EFFECT',
            ),
          ),
        );
        // Reverb is intentionally conditional on an insert-capable implementation.
        if (capabilities.reverb) {
          await gateway.apply(session, settings.copyWith(reverb: true));
        }
        await gateway.apply(session, settings.copyWith(balance: 1));
        await gateway.apply(session, AudioEffectSettings());
        await player.dispose();
        player = AudioPlayer();
        await player.setVolume(0);
        await player
            .setFilePath(file.path)
            .timeout(const Duration(seconds: 10));
        expect(
          (await gateway.apply(
            player.androidAudioSessionId,
            settings,
          )).equalizer,
          true,
        );
        expect(
          (await gateway.apply(null, AudioEffectSettings())).equalizer,
          false,
        );
      } finally {
        await player.dispose();
        await gateway.apply(null, AudioEffectSettings());
        await directory.delete(recursive: true);
      }
    },
  );
}
