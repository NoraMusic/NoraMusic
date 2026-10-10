import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/services/system_repository.dart';

/// 语音识别的一次事件：中间或最终识别文本，或错误信息。
final class SpeechEvent {
  /// 以指定文本、是否最终结果与错误创建识别事件。
  const SpeechEvent({this.text = '', this.isFinal = false, this.error});

  final String text;
  final bool isFinal;
  final String? error;
}

/// 语音识别引擎接口：暴露识别事件流，提供启动、停止与释放能力。
abstract interface class SpeechRecognizer {
  /// 识别结果事件流。
  Stream<SpeechEvent> get events;
  /// 开始识别，可指定语言区域。
  Future<void> start({String? locale});
  /// 停止识别。
  Future<void> stop();
  /// 释放底层识别资源。
  Future<void> dispose();
}

/// 基于 Android 原生语音识别的 SpeechRecognizer 实现，经 MethodChannel 与原生侧通信。
final class AndroidSpeechRecognizer implements SpeechRecognizer {
  /// 构造时注册原生侧回调处理器。
  AndroidSpeechRecognizer() {
    _channel.setMethodCallHandler(_onMethodCall);
  }

  static const _channel = MethodChannel('noramusic/speech');
  final _events = StreamController<SpeechEvent>.broadcast();
  Timer? _endOfSpeechTimer;

  /// 原生识别事件转发的广播流。
  @override
  Stream<SpeechEvent> get events => _events.stream;

  /// 处理原生侧回调：中间结果、最终结果、错误与结束事件。
  Future<dynamic> _onMethodCall(MethodCall call) async {
    final args = call.arguments is Map
        ? Map<String, dynamic>.from(call.arguments as Map)
        : const <String, dynamic>{};
    switch (call.method) {
      case 'partialResult':
        _events.add(SpeechEvent(text: args['text']?.toString() ?? ''));
      case 'finalResult':
        _endOfSpeechTimer?.cancel();
        final text = args['text']?.toString().trim() ?? '';
        _events.add(
          text.isEmpty
              ? const SpeechEvent(
                  isFinal: true,
                  error: '没有识别到语音内容，请确认麦克风未被录屏或其他应用占用',
                )
              : SpeechEvent(text: text, isFinal: true),
        );
      case 'error':
        _endOfSpeechTimer?.cancel();
        _events.add(
          SpeechEvent(error: args['message']?.toString() ?? '语音识别失败'),
        );
      case 'end':
        // Android 通常在 end 后很快回传 finalResult。这里短暂等待，
        // 但若识别服务始终没有回调最终结果，则主动上报一次失败，
        // 让输入框不至于无限期停留在等待状态。
        _endOfSpeechTimer?.cancel();
        _endOfSpeechTimer = Timer(const Duration(seconds: 2), () {
          if (!_events.isClosed) {
            _events.add(
              const SpeechEvent(isFinal: true, error: '语音识别没有返回文字，请再试一次'),
            );
          }
        });
        break;
    }
    return null;
  }

  /// 确认麦克风权限（必要时先申请）后启动原生识别。
  @override
  Future<void> start({String? locale}) async {
    final system = const SystemRepository();
    final status = await system.permissionStatus();
    if (!status.microphone) await system.ensureMicrophonePermission();
    final afterRequest = await system.permissionStatus();
    if (!afterRequest.microphone) {
      throw PlatformException(code: 'MIC_PERMISSION_REQUIRED');
    }
    await _channel.invokeMethod<void>('start', {'locale': locale});
  }

  /// 停止原生识别。
  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');

  /// 取消结束超时定时器、关闭事件流并释放原生识别资源。
  @override
  Future<void> dispose() async {
    _endOfSpeechTimer?.cancel();
    _endOfSpeechTimer = null;
    await _events.close();
    await _channel.invokeMethod<void>('dispose');
  }
}

/// 语音识别引擎的全局 provider，随 provider 销毁自动释放识别资源。
final speechRecognizerProvider = Provider<SpeechRecognizer>((ref) {
  final recognizer = AndroidSpeechRecognizer();
  ref.onDispose(recognizer.dispose);
  return recognizer;
});
