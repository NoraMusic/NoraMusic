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
        _events.add(
          SpeechEvent(text: args['text']?.toString() ?? '', isFinal: true),
        );
      case 'error':
        _events.add(SpeechEvent(error: args['message']?.toString() ?? '语音识别失败'));
      case 'end':
        // Android may deliver the final recognition text shortly after this
        // event, so the composer remains active until finalResult/error.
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
      throw const PlatformException(code: 'MIC_PERMISSION_REQUIRED');
    }
    await _channel.invokeMethod<void>('start', {'locale': locale});
  }

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');

  @override
  Future<void> dispose() async {
    await _events.close();
    await _channel.invokeMethod<void>('dispose');
  }
}

final speechRecognizerProvider = Provider<SpeechRecognizer>((ref) {
  final recognizer = AndroidSpeechRecognizer();
  ref.onDispose(recognizer.dispose);
  return recognizer;
});
