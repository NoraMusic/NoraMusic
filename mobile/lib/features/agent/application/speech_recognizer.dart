import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/services/system_repository.dart';

final class SpeechEvent {
  const SpeechEvent({this.text = '', this.isFinal = false, this.error});

  final String text;
  final bool isFinal;
  final String? error;
}

abstract interface class SpeechRecognizer {
  Stream<SpeechEvent> get events;
  Future<void> start({String? locale});
  Future<void> stop();
  Future<void> dispose();
}

final class AndroidSpeechRecognizer implements SpeechRecognizer {
  AndroidSpeechRecognizer() {
    _channel.setMethodCallHandler(_onMethodCall);
  }

  static const _channel = MethodChannel('noramusic/speech');
  final _events = StreamController<SpeechEvent>.broadcast();
  Timer? _endOfSpeechTimer;

  @override
  Stream<SpeechEvent> get events => _events.stream;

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
        // Android normally delivers finalResult shortly after end. Keep the
        // composer active briefly, but surface a failure if the service never
        // sends the final callback.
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

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');

  @override
  Future<void> dispose() async {
    _endOfSpeechTimer?.cancel();
    _endOfSpeechTimer = null;
    await _events.close();
    await _channel.invokeMethod<void>('dispose');
  }
}

final speechRecognizerProvider = Provider<SpeechRecognizer>((ref) {
  final recognizer = AndroidSpeechRecognizer();
  ref.onDispose(recognizer.dispose);
  return recognizer;
});
