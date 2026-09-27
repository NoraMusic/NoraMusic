import 'package:flutter/services.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';

class AudioEffectCapabilities {
  const AudioEffectCapabilities({
    this.equalizer = false,
    this.reverb = false,
    this.balance = false,
    this.compressor = false,
  });
  final bool equalizer;
  final bool reverb;
  final bool balance;
  final bool compressor;
}

abstract interface class AudioEffectGateway {
  Future<AudioEffectCapabilities> apply(
    int? sessionId,
    AudioEffectSettings settings,
  );
}

class AndroidAudioEffectGateway implements AudioEffectGateway {
  static const _channel = MethodChannel('noramusic/audio_effects');
  int _revision = DateTime.now().microsecondsSinceEpoch;

  @override
  Future<AudioEffectCapabilities> apply(
    int? sessionId,
    AudioEffectSettings settings,
  ) async {
    final result = await _channel
        .invokeMapMethod<String, dynamic>('apply', {
          ...settings.toJson(),
          'sessionId': sessionId,
          'revision': ++_revision,
          'deadline': DateTime.now()
              .add(const Duration(seconds: 3))
              .millisecondsSinceEpoch,
        })
        .timeout(const Duration(seconds: 3));
    return AudioEffectCapabilities(
      equalizer: result?['equalizer'] == true,
      reverb: result?['reverb'] == true,
      balance: result?['balance'] == true,
      compressor: result?['compressor'] == true,
    );
  }
}
