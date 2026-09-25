import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:noramusic/core/services/service_support.dart';

final thirdPartyProvider = Provider<ThirdPartyRepository>((ref) {
  final repository = ThirdPartyRepository(const DeviceSecretStore());
  ref.onDispose(repository.dispose);
  return repository;
});

class ThirdPartyConfig {
  ThirdPartyConfig({
    required this.base,
    required this.key,
    this.model = '',
    this.consent = false,
  });
  final Uri base;
  final String key;
  final String model;
  final bool consent;
  Map<String, dynamic> toJson() => {
    'base': base.toString(),
    'key': key,
    'model': model,
    'consent': consent,
  };
  factory ThirdPartyConfig.fromJson(Map<String, dynamic> json) =>
      ThirdPartyConfig(
        base: serviceBase(json['base'] as String),
        key: json['key'] as String,
        model: json['model'] as String? ?? '',
        consent: json['consent'] == true,
      );
}

/// OpenAI-compatible chat completions and AudD multipart are separate adapters.
class ThirdPartyRepository {
  ThirdPartyRepository(this.secrets, {Dio? ai, Dio? recognition})
    : ai = ai ?? isolatedDio(),
      recognition = recognition ?? isolatedDio();
  final SecretStore secrets;
  final Dio ai;
  final Dio recognition;
  final _active = <String, Set<ServiceCall>>{};
  final _generation = <String, int>{};
  Future<void> _writes = Future.value();
  AudioRecorder? _recorder;
  bool _recording = false;

  Future<ThirdPartyConfig?> config(String kind) async {
    final raw = await secrets.read('third-party:$kind');
    return raw == null
        ? null
        : ThirdPartyConfig.fromJson(object(jsonDecode(raw)));
  }

  Future<void> save(String kind, ThirdPartyConfig value) async {
    _generation[kind] = (_generation[kind] ?? 0) + 1;
    for (final call in _active[kind] ?? <ServiceCall>{}) {
      call.cancel();
    }
    final write = _writes.then(
      (_) => secrets.write('third-party:$kind', jsonEncode(value.toJson())),
    );
    _writes = write.catchError((Object _) {});
    await write;
  }

  void _check(String kind, int generation, ServiceCall call) {
    call.check();
    if ((_generation[kind] ?? 0) != generation) {
      throw const ServiceFailure('CANCELLED');
    }
  }

  Future<List<Map<String, String>>> conversation() async {
    final raw = await secrets.read('ai-conversation');
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((entry) => Map<String, String>.from(entry as Map))
        .toList();
  }

  void _status(Response<dynamic> response) {
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const ServiceFailure('THIRD_PARTY_AUTH_INVALID');
    }
    if (response.statusCode == 429) throw const ServiceFailure('RATE_LIMITED');
    if (response.statusCode! >= 300) {
      throw const ServiceFailure('THIRD_PARTY_FAILED');
    }
  }

  Stream<String> chat(
    List<Map<String, String>> messages,
    ServiceCall call, {
    ThirdPartyConfig? testConfig,
  }) async* {
    final generation = _generation['ai'] ?? 0;
    final cfg = testConfig ?? await config('ai');
    _check('ai', generation, call);
    if (cfg == null || cfg.model.isEmpty) {
      throw const ServiceFailure('THIRD_PARTY_NOT_CONFIGURED');
    }
    (_active['ai'] ??= {}).add(call);
    try {
      call.check();
      final response = await ai.postUri<ResponseBody>(
        endpoint(cfg.base, ['chat', 'completions']),
        cancelToken: call.token,
        data: {'model': cfg.model, 'messages': messages, 'stream': true},
        options: Options(
          responseType: ResponseType.stream,
          headers: {
            'Authorization': 'Bearer ${cfg.key}',
            'Accept': 'text/event-stream',
          },
        ),
      );
      _status(response);
      final event = <String>[];
      await for (final line in _bounded(
        response.data!,
        call,
      ).transform(utf8.decoder).transform(const LineSplitter())) {
        _check('ai', generation, call);
        if (line.startsWith('data:')) event.add(line.substring(5).trimLeft());
        if (line.isNotEmpty || event.isEmpty) continue;
        final payload = event.join('\n');
        event.clear();
        if (payload == '[DONE]') return;
        final data = object(jsonDecode(payload));
        if (data['error'] != null) {
          throw const ServiceFailure('THIRD_PARTY_FAILED');
        }
        for (final choice in data['choices'] as List? ?? const []) {
          final delta = object(choice['delta']);
          // No side-effect tools are exposed to the provider.
          if (delta['tool_calls'] != null) {
            throw const ServiceFailure('TOOL_CONFIRMATION_REQUIRED');
          }
          if (delta['content'] is String) yield delta['content'] as String;
        }
      }
      throw const ServiceFailure('STREAM_INTERRUPTED');
    } on DioException catch (e) {
      transportFailure(e, call);
    } finally {
      _active['ai']?.remove(call);
    }
  }

  Future<Uint8List?> pickAudio(ServiceCall call) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      withData: false,
      withReadStream: true,
    );
    call.check();
    if (result == null) return null;
    final file = result.files.single;
    if (file.size > 5 * 1024 * 1024 || file.readStream == null) {
      throw const ServiceFailure('AUDIO_TOO_LARGE');
    }
    final bytes = BytesBuilder();
    await for (final chunk in file.readStream!) {
      call.check();
      if (bytes.length + chunk.length > 5 * 1024 * 1024) {
        throw const ServiceFailure('AUDIO_TOO_LARGE');
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  Future<Uint8List> recordSample(ServiceCall call) async {
    if (_recording) throw const ServiceFailure('RECORDING_BUSY');
    _recording = true;
    final generation = _generation['recognition'] ?? 0;
    (_active['recognition'] ??= {}).add(call);
    String? path;
    try {
      final recorder = _recorder ??= AudioRecorder();
      if (!await recorder.hasPermission()) {
        throw const ServiceFailure('PERMISSION_REQUIRED');
      }
      _check('recognition', generation, call);
      final dir = await getTemporaryDirectory();
      path =
          '${dir.path}/recognition-${DateTime.now().microsecondsSinceEpoch}.wav';
      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: path,
      );
      await Future.any([
        Future<void>.delayed(const Duration(seconds: 8)),
        call.token.whenCancel,
      ]);
      call.check();
      await recorder.stop();
      return await File(path).readAsBytes();
    } finally {
      try {
        await _recorder?.cancel();
        if (path != null && await File(path).exists()) {
          await File(path).delete();
        }
      } finally {
        _recording = false;
        _active['recognition']?.remove(call);
      }
    }
  }

  Future<Map<String, dynamic>?> recognize(
    Uint8List audio,
    ServiceCall call,
  ) async {
    final generation = _generation['recognition'] ?? 0;
    final cfg = await config('recognition');
    _check('recognition', generation, call);
    if (cfg == null) throw const ServiceFailure('THIRD_PARTY_NOT_CONFIGURED');
    if (!cfg.consent) throw const ServiceFailure('CONSENT_REQUIRED');
    if (audio.isEmpty || audio.length > 5 * 1024 * 1024) {
      throw const ServiceFailure('AUDIO_TOO_LARGE');
    }
    (_active['recognition'] ??= {}).add(call);
    try {
      call.check();
      final response = await recognition.postUri<ResponseBody>(
        cfg.base,
        cancelToken: call.token,
        options: Options(responseType: ResponseType.stream),
        data: FormData.fromMap({
          'api_token': cfg.key,
          'file': MultipartFile.fromBytes(audio, filename: 'sample.wav'),
        }),
      );
      call.check();
      _status(response);
      final bytes = BytesBuilder();
      await for (final chunk in _bounded(response.data!, call)) {
        bytes.add(chunk);
      }
      _check('recognition', generation, call);
      final data = object(jsonDecode(utf8.decode(bytes.takeBytes())));
      if (data['status'] != 'success') {
        throw const ServiceFailure('RECOGNITION_FAILED');
      }
      if (data['result'] == null) return null;
      final result = object(data['result']);
      if (result['title'] is! String || result['artist'] is! String) {
        throw const ServiceFailure('INVALID_RESPONSE');
      }
      return {
        'title': result['title'],
        'artist': result['artist'],
        'album': result['album'],
      };
    } on DioException catch (e) {
      transportFailure(e, call);
    } finally {
      _active['recognition']?.remove(call);
    }
  }

  Stream<List<int>> _bounded(ResponseBody body, ServiceCall call) async* {
    var size = 0;
    await for (final chunk in body.stream) {
      call.check();
      size += chunk.length;
      if (size > 1024 * 1024) {
        throw const ServiceFailure('RESPONSE_TOO_LARGE');
      }
      yield chunk;
    }
  }

  Future<void> saveConversation(
    List<Map<String, String>> messages,
    ServiceCall call,
  ) async {
    call.check();
    final limited = messages.length > 40
        ? messages.sublist(messages.length - 40)
        : messages;
    final raw = jsonEncode(limited);
    if (utf8.encode(raw).length > 128 * 1024) return;
    await secrets.write('ai-conversation', raw);
    call.check();
  }

  void dispose() {
    for (final calls in _active.values) {
      for (final call in calls) {
        call.cancel();
      }
    }
    ai.close(force: true);
    recognition.close(force: true);
    final recorder = _recorder;
    if (recorder != null) unawaited(recorder.dispose());
  }
}
