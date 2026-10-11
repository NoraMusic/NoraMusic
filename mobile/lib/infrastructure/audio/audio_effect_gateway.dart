import 'package:flutter/services.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';

/// 设备实际生效的音效能力集合；用于让 UI 隐藏不支持的控件。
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

/// 音效网关：把均衡/混响等设置下发到平台音频链并回报实际能力。
abstract interface class AudioEffectGateway {
  /// 对指定播放器 sessionId 应用设置；sessionId 为 null 表示尚无活动播放器。
  Future<AudioEffectCapabilities> apply(
    int? sessionId,
    AudioEffectSettings settings,
  );
}

/// Android 实现：经 MethodChannel 调用原生音效链。
class AndroidAudioEffectGateway implements AudioEffectGateway {
  static const _channel = MethodChannel('noramusic/audio_effects');
  /// 单调递增修订号：随每次 apply 携带，供原生侧区分请求的先后次序；
  /// 种子取当前时间戳，起点随实例创建时间前移。
  int _revision = DateTime.now().microsecondsSinceEpoch;

  /// 下发音效设置；通道 3s 无回包即本地超时，deadline 同步告知原生同一预算。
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
