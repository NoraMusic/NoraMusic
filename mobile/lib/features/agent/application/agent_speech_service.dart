import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/features/agent/application/agent_settings.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';
import 'package:path_provider/path_provider.dart';

final class AgentSpeechException implements Exception {
  const AgentSpeechException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum AgentSpeechPhase {
  idle,
  recording,
  finalizing,
  preparing,
  uploading,
  transcribing,
}

final class AgentSpeechProgress {
  const AgentSpeechProgress({
    this.phase = AgentSpeechPhase.idle,
    this.progress,
    this.elapsed = Duration.zero,
    this.bytesSent,
    this.totalBytes,
  });

  final AgentSpeechPhase phase;
  final double? progress;
  final Duration elapsed;
  final int? bytesSent;
  final int? totalBytes;

  bool get active => phase != AgentSpeechPhase.idle;

  String get label => switch (phase) {
    AgentSpeechPhase.idle => '',
    AgentSpeechPhase.recording => '正在录音',
    AgentSpeechPhase.finalizing => '正在整理语音',
    AgentSpeechPhase.preparing => '正在准备识别',
    AgentSpeechPhase.uploading => '正在发送语音',
    AgentSpeechPhase.transcribing => '正在识别语音',
  };

  AgentSpeechProgress copyWith({
    AgentSpeechPhase? phase,
    double? progress,
    bool clearProgress = false,
    Duration? elapsed,
    int? bytesSent,
    int? totalBytes,
  }) => AgentSpeechProgress(
    phase: phase ?? this.phase,
    progress: clearProgress ? null : (progress ?? this.progress),
    elapsed: elapsed ?? this.elapsed,
    bytesSent: bytesSent ?? this.bytesSent,
    totalBytes: totalBytes ?? this.totalBytes,
  );
}

/// Records raw PCM through Android's stable AudioRecord API. It deliberately
/// does not use SpeechRecognizer, whose backend varies by device vendor.
final class AndroidPcmRecorder {
  static const _channel = MethodChannel('noramusic/audio_capture');

  Future<void> start() async {
    final system = const SystemRepository();
    final status = await system.permissionStatus();
    if (!status.microphone) await system.ensureMicrophonePermission();
    final afterRequest = await system.permissionStatus();
    if (!afterRequest.microphone) {
      throw const AgentSpeechException('没有麦克风权限，请在系统设置中允许 NoraMusic 使用麦克风');
    }
    try {
      await _channel.invokeMethod<void>('start');
    } on PlatformException catch (error) {
      throw AgentSpeechException(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : '录音启动失败，请检查麦克风是否被其他应用占用',
      );
    }
  }

  Future<File> stop() async {
    try {
      final path = await _channel.invokeMethod<String>('stop');
      if (path == null || path.trim().isEmpty) {
        throw const AgentSpeechException('录音没有生成音频文件');
      }
      final file = File(path);
      if (!await file.exists() || await file.length() <= 44) {
        throw const AgentSpeechException('没有录到有效语音，请再试一次');
      }
      return file;
    } on PlatformException catch (error) {
      throw AgentSpeechException(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : '录音停止失败，请再试一次',
      );
    }
  }

  Future<void> cancel() => _channel.invokeMethod<void>('cancel');
}

/// Small OpenAI-compatible audio adapter. It accepts any provider exposing
/// /audio/transcriptions and /audio/speech, including a self-hosted gateway.
final class AgentSpeechClient {
  AgentSpeechClient({
    required this.asrBaseUrl,
    required this.asrModel,
    required this.ttsBaseUrl,
    required this.ttsModel,
    required this.ttsVoice,
    this.asrApiKey,
    this.ttsApiKey,
    Dio? dio,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               sendTimeout: const Duration(seconds: 60),
               receiveTimeout: const Duration(seconds: 90),
             ),
           ),
       _ownsDio = dio == null;

  final String asrBaseUrl;
  final String asrModel;
  final String ttsBaseUrl;
  final String ttsModel;
  final String ttsVoice;
  final String? asrApiKey;
  final String? ttsApiKey;
  final Dio _dio;
  final bool _ownsDio;

  Map<String, dynamic> _headers(String? key) => {
    if (key?.trim().isNotEmpty == true)
      'authorization': 'Bearer ${key!.trim()}',
  };

  Uri _endpoint(String base, String suffix) {
    final raw = base.trim().replaceFirst(RegExp(r'/+$'), '');
    if (raw.isEmpty) throw const AgentSpeechException('请先填写语音 API Base URL');
    final uri = Uri.tryParse(raw);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme.toLowerCase())) {
      throw const AgentSpeechException('语音 API Base URL 必须是有效的 HTTP(S) 地址');
    }
    final normalizedSuffix = '/${suffix.replaceFirst(RegExp(r'^/+'), '')}';
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    if (path.endsWith(normalizedSuffix)) return uri;
    return uri.replace(path: '$path$normalizedSuffix');
  }

  Future<String> transcribe(
    File audioFile, {
    void Function(int sent, int total)? onSendProgress,
  }) async {
    if (asrModel.trim().isEmpty) {
      throw const AgentSpeechException('请先填写 ASR 模型名称');
    }
    try {
      final response = await _dio.post<Object?>(
        _endpoint(asrBaseUrl, 'audio/transcriptions').toString(),
        data: FormData.fromMap({
          'file': await MultipartFile.fromFile(
            audioFile.path,
            filename: 'nora-recording.wav',
          ),
          'model': asrModel.trim(),
        }),
        options: Options(
          headers: _headers(asrApiKey),
          responseType: ResponseType.json,
        ),
        onSendProgress: onSendProgress,
      );
      final data = response.data;
      final text = data is Map ? data['text']?.toString().trim() ?? '' : '';
      if (text.isEmpty) {
        throw const AgentSpeechException('ASR 没有识别到文字，请说得更清楚后重试');
      }
      return text;
    } on AgentSpeechException {
      rethrow;
    } on DioException catch (error) {
      throw AgentSpeechException(_messageFor(error, 'ASR 请求失败'));
    }
  }

  Future<File> synthesize(String text) async {
    if (ttsModel.trim().isEmpty) {
      throw const AgentSpeechException('请先填写 TTS 模型名称');
    }
    if (ttsVoice.trim().isEmpty) {
      throw const AgentSpeechException('请先填写 TTS 音色名称');
    }
    try {
      final response = await _dio.post<List<int>>(
        _endpoint(ttsBaseUrl, 'audio/speech').toString(),
        data: {
          'model': ttsModel.trim(),
          'voice': ttsVoice.trim(),
          'input': text,
          'response_format': 'mp3',
        },
        options: Options(
          headers: {..._headers(ttsApiKey), 'content-type': 'application/json'},
          responseType: ResponseType.bytes,
        ),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        throw const AgentSpeechException('TTS 返回了空音频');
      }
      final contentType = response.headers.value('content-type') ?? '';
      if (contentType.isNotEmpty &&
          !contentType.toLowerCase().contains('audio/') &&
          !contentType.toLowerCase().contains('octet-stream')) {
        final detail = _safeDetail(bytes);
        throw AgentSpeechException(
          detail.isEmpty ? 'TTS 服务没有返回音频' : 'TTS 服务返回错误：$detail',
        );
      }
      final directory = await getTemporaryDirectory();
      final extension = _audioExtension(contentType);
      final file = File(
        '${directory.path}/nora-agent-tts-${DateTime.now().microsecondsSinceEpoch}.$extension',
      );
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } on AgentSpeechException {
      rethrow;
    } on DioException catch (error) {
      throw AgentSpeechException(_messageFor(error, 'TTS 请求失败'));
    }
  }

  String _messageFor(DioException error, String prefix) {
    final status = error.response?.statusCode;
    final detail = _safeDetail(error.response?.data);
    if (status == null) return '$prefix，请检查网络和语音服务地址';
    if (detail.isEmpty) return '$prefix（HTTP $status）';
    return '$prefix（HTTP $status）：$detail';
  }

  String _audioExtension(String? contentType) {
    final value = contentType?.toLowerCase() ?? '';
    if (value.contains('wav')) return 'wav';
    if (value.contains('ogg') || value.contains('opus')) return 'ogg';
    if (value.contains('aac')) return 'aac';
    return 'mp3';
  }

  String _safeDetail(Object? data) {
    Object? value = data;
    if (value is List<int>) {
      value = utf8.decode(value, allowMalformed: true);
    }
    if (value is Map) {
      value = value['error'] ?? value['message'] ?? value['detail'];
      if (value is Map) value = value['message'] ?? value['detail'];
    }
    final text = value?.toString().trim() ?? '';
    return text.length > 240 ? text.substring(0, 240) : text;
  }

  void close() {
    if (_ownsDio) _dio.close(force: true);
  }
}

abstract interface class AgentNarrator {
  Future<void> speak(String text, {bool waitForCompletion = true});
  Future<void> stopSpeaking();
}

final class AgentSpeechService implements AgentNarrator {
  AgentSpeechService(this._ref);

  final Ref _ref;
  final AndroidPcmRecorder _recorder = AndroidPcmRecorder();
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 90),
    ),
  );
  final AudioPlayer _ttsPlayer = AudioPlayer();
  final ValueNotifier<AgentSpeechProgress> _progress = ValueNotifier(
    const AgentSpeechProgress(),
  );
  Timer? _progressTicker;
  Stopwatch? _progressClock;
  Future<String?>? _asrApiKeyFuture;
  Future<void>? _warmUpFuture;
  bool _disposed = false;
  File? _lastTtsFile;

  ValueListenable<AgentSpeechProgress> get progress => _progress;

  /// Starts the work that is safe to do at app startup without opening the
  /// microphone. The future is shared so repeated widget rebuilds do not
  /// trigger another secure-storage or platform-channel read.
  Future<void> warmUp() => _warmUpFuture ??= _warmUpInternal();

  Future<void> _warmUpInternal() async {
    final watch = Stopwatch()..start();
    final settings = _ref.read(agentSettingsProvider).settings;
    await Future.wait<Object?>([
      _warmPermissionChannel(),
      if (settings.asrBaseUrl.trim().isNotEmpty &&
          settings.asrModel.trim().isNotEmpty)
        (_asrApiKeyFuture ??= _readAsrApiKeySafely()),
    ]);
    watch.stop();
    _speechTiming(
      'ASR startup warm-up finished in ${watch.elapsedMilliseconds} ms',
    );
  }

  Future<void> _warmPermissionChannel() async {
    try {
      await const SystemRepository().permissionStatus();
    } catch (error) {
      // Permission status is checked again when recording starts. A missing
      // platform channel must never make application startup fail.
      _speechTiming('permission channel warm-up skipped: $error');
    }
  }

  Future<void> startRecording() async {
    _setProgress(AgentSpeechPhase.recording, clearProgress: true);
    // Secure storage can be noticeably slower on the first access. Start it
    // while the user is speaking so it does not extend the stop-to-upload gap.
    _asrApiKeyFuture = _readAsrApiKeySafely();
    try {
      await _recorder.start();
    } catch (_) {
      _resetProgress();
      _asrApiKeyFuture = null;
      rethrow;
    }
  }

  Future<String> stopAndTranscribe() async {
    final total = Stopwatch()..start();
    _speechTiming('stop requested');
    _setProgress(AgentSpeechPhase.finalizing, clearProgress: true);
    File? file;
    try {
      final stopWatch = Stopwatch()..start();
      final recordedFile = await _recorder.stop();
      file = recordedFile;
      stopWatch.stop();
      _speechTiming(
        'recording stopped in ${stopWatch.elapsedMilliseconds} ms, bytes=${await recordedFile.length()}',
      );
      _setProgress(AgentSpeechPhase.preparing, clearProgress: true);
      final keyWatch = Stopwatch()..start();
      final settings = _ref.read(agentSettingsProvider);
      final key = await (_asrApiKeyFuture ??= _readAsrApiKeySafely());
      keyWatch.stop();
      _speechTiming(
        'ASR settings/key ready in ${keyWatch.elapsedMilliseconds} ms',
      );
      final requestWatch = Stopwatch()..start();
      var uploadFinished = false;
      try {
        _setProgress(AgentSpeechPhase.uploading, clearProgress: true);
        final text = await _client(settings.settings, asrApiKey: key).transcribe(
          recordedFile,
          onSendProgress: (sent, totalBytes) {
            final fraction = totalBytes > 0
                ? (sent / totalBytes).clamp(0.0, 1.0).toDouble()
                : null;
            if (!uploadFinished && totalBytes > 0 && sent >= totalBytes) {
              uploadFinished = true;
              _speechTiming(
                'ASR upload finished in ${requestWatch.elapsedMilliseconds} ms, '
                'bytes=$sent',
              );
              _setProgress(AgentSpeechPhase.transcribing, clearProgress: true);
            } else {
              _setProgress(
                AgentSpeechPhase.uploading,
                progress: fraction,
                bytesSent: sent,
                totalBytes: totalBytes > 0 ? totalBytes : null,
              );
            }
          },
        );
        if (!uploadFinished) {
          _setProgress(AgentSpeechPhase.transcribing, clearProgress: true);
        }
        return text;
      } finally {
        requestWatch.stop();
        _speechTiming(
          'ASR request finished in ${requestWatch.elapsedMilliseconds} ms',
        );
      }
    } finally {
      final recordedFile = file;
      if (recordedFile != null) {
        try {
          await recordedFile.delete();
        } catch (_) {
          // Temporary audio is best-effort cleanup.
        }
      }
      total.stop();
      _speechTiming('ASR total ${total.elapsedMilliseconds} ms');
      _resetProgress();
      _asrApiKeyFuture = null;
    }
  }

  Future<void> cancelRecording() async {
    await _recorder.cancel();
    _resetProgress();
    _asrApiKeyFuture = null;
  }

  @override
  Future<void> speak(String text, {bool waitForCompletion = true}) async {
    final value = text.trim();
    if (value.isEmpty) return;
    final settings = _ref.read(agentSettingsProvider);
    final key = await _ref.read(agentSettingsProvider.notifier).readTtsApiKey();
    final client = _client(settings.settings, ttsApiKey: key);
    try {
      await _ttsPlayer.stop();
      final file = await client.synthesize(value);
      try {
        await _lastTtsFile?.delete();
      } catch (_) {
        // Temporary audio is best-effort cleanup.
      }
      _lastTtsFile = file;
      await _ttsPlayer.setFilePath(file.path);
      final playback = _ttsPlayer.play();
      if (waitForCompletion) {
        await playback;
      } else {
        // Tool execution finishes when audio starts, so later commands such as
        // stopping narration remain available while the utterance is playing.
        final started = Completer<void>();
        final subscription = _ttsPlayer.playerStateStream.listen((state) {
          if (state.playing && !started.isCompleted) started.complete();
        });
        try {
          await Future.any<void>([playback, started.future])
              .timeout(const Duration(seconds: 5));
        } finally {
          await subscription.cancel();
        }
      }
    } finally {
      client.close();
    }
  }

  @override
  Future<void> stopSpeaking() => _ttsPlayer.stop();

  AgentSpeechClient _client(
    AgentSettings settings, {
    String? asrApiKey,
    String? ttsApiKey,
  }) => AgentSpeechClient(
    asrBaseUrl: settings.asrBaseUrl,
    asrModel: settings.asrModel,
    ttsBaseUrl: settings.ttsBaseUrl,
    ttsModel: settings.ttsModel,
    ttsVoice: settings.ttsVoice,
    asrApiKey: asrApiKey,
    ttsApiKey: ttsApiKey,
    dio: _dio,
  );

  Future<void> dispose() async {
    if (_disposed) return;
    _resetProgress();
    _disposed = true;
    _progress.dispose();
    await _recorder.cancel().catchError((_) {});
    await _ttsPlayer.dispose();
    _dio.close(force: true);
    try {
      await _lastTtsFile?.delete();
    } catch (_) {
      // Temporary audio is best-effort cleanup.
    }
  }

  Future<String?> _readAsrApiKeySafely() async {
    try {
      return await _ref.read(agentSettingsProvider.notifier).readAsrApiKey();
    } catch (error) {
      _speechTiming('ASR key read failed: $error');
      return null;
    }
  }

  void _setProgress(
    AgentSpeechPhase phase, {
    double? progress,
    bool clearProgress = false,
    int? bytesSent,
    int? totalBytes,
  }) {
    if (_disposed) return;
    if (phase == AgentSpeechPhase.idle) {
      _resetProgress();
      return;
    }
    _progressClock ??= Stopwatch()..start();
    _progress.value = _progress.value.copyWith(
      phase: phase,
      progress: progress,
      clearProgress: clearProgress,
      elapsed: _progressClock!.elapsed,
      bytesSent: bytesSent,
      totalBytes: totalBytes,
    );
    _progressTicker ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_disposed || !_progress.value.active || _progressClock == null) {
        return;
      }
      _progress.value = _progress.value.copyWith(
        elapsed: _progressClock!.elapsed,
      );
    });
  }

  void _resetProgress() {
    _progressTicker?.cancel();
    _progressTicker = null;
    _progressClock?.stop();
    _progressClock = null;
    if (_disposed) return;
    _progress.value = const AgentSpeechProgress();
  }

  void _speechTiming(String message) {
    if (kDebugMode) debugPrint('NoraSpeech timing: $message');
  }
}

final agentSpeechServiceProvider = Provider<AgentSpeechService>((ref) {
  final service = AgentSpeechService(ref);
  ref.onDispose(service.dispose);
  return service;
});

/// Agent tools depend only on narration, independent of the ASR provider.
final agentNarratorProvider = Provider<AgentNarrator>(
  (ref) => ref.watch(agentSpeechServiceProvider),
);
