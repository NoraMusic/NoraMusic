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

/// 语音链路异常，承载面向用户展示的中文错误信息。
final class AgentSpeechException implements Exception {
  /// 创建一个携带展示文案的语音异常。
  const AgentSpeechException(this.message);

  /// 可直接展示的错误文案。
  final String message;

  /// 异常文案即为消息内容本身。
  @override
  String toString() => message;
}

/// 语音识别（ASR）流程的各个阶段，用于驱动进度界面。
enum AgentSpeechPhase {
  /// 空闲，未在录音或识别。
  idle,
  /// 正在通过麦克风录音。
  recording,
  /// 正在收尾录音、生成音频文件。
  finalizing,
  /// 正在准备识别所需的配置与密钥。
  preparing,
  /// 正在向 ASR 服务上传音频。
  uploading,
  /// 音频已发完，等待服务端返回识别文本。
  transcribing,
}

/// 一次语音识别过程的状态快照，供 UI 展示阶段、进度与耗时。
final class AgentSpeechProgress {
  /// 创建一个进度快照，默认处于空闲阶段。
  const AgentSpeechProgress({
    this.phase = AgentSpeechPhase.idle,
    this.progress,
    this.elapsed = Duration.zero,
    this.bytesSent,
    this.totalBytes,
  });

  /// 当前所处的识别阶段。
  final AgentSpeechPhase phase;
  /// 上传进度比例（0~1），阶段无明确进度时为 null。
  final double? progress;
  /// 本次识别流程已耗时。
  final Duration elapsed;
  /// 已发送的音频字节数。
  final int? bytesSent;
  /// 待发送的音频总字节数。
  final int? totalBytes;

  /// 是否处于录音或识别的进行中状态。
  bool get active => phase != AgentSpeechPhase.idle;

  /// 阶段对应的中文展示文案，空闲时为空字符串。
  String get label => switch (phase) {
    AgentSpeechPhase.idle => '',
    AgentSpeechPhase.recording => '正在录音',
    AgentSpeechPhase.finalizing => '正在整理语音',
    AgentSpeechPhase.preparing => '正在准备识别',
    AgentSpeechPhase.uploading => '正在发送语音',
    AgentSpeechPhase.transcribing => '正在识别语音',
  };

  /// 复制并覆盖部分字段；clearProgress 用于显式把进度置回未知。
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

/// 通过 Android 稳定的 AudioRecord API 录制原始 PCM。这里刻意不使用
/// SpeechRecognizer，因为它的后端实现随设备厂商不同而差异很大。
final class AndroidPcmRecorder {
  static const _channel = MethodChannel('noramusic/audio_capture');

  /// 校验并申请麦克风权限后启动原生录音；权限缺失或原生通道报错时
  /// 转换为携带中文提示的 AgentSpeechException。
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

  /// 停止录音并返回生成的 WAV 文件；小于 44 字节说明只有文件头、
  /// 没有实际语音数据。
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

  /// 放弃本次录音，丢弃已录制的音频。
  Future<void> cancel() => _channel.invokeMethod<void>('cancel');
}

/// 设置无关的语音适配器公共契约，屏蔽各厂商协议差异。
abstract interface class AgentSpeechClientProtocol {
  /// 将本地音频文件识别为文本，可回调上传进度。
  Future<String> transcribe(
    File audioFile, {
    void Function(int sent, int total)? onSendProgress,
  });

  /// 用内置静音样本探测 ASR 连通性；识别文本可为空，仅验证配置可用。
  Future<String?> testTranscription();

  /// 将文本合成为音频并写入临时文件，返回可播放的文件。
  Future<File> synthesize(String text);

  /// 释放适配器持有的网络资源。
  void close();
}

/// OpenAI 兼容的音频适配器。适配任何暴露 `/audio/transcriptions` 与
/// `/audio/speech` 端点的服务（包括自建网关），硅基流动（SiliconFlow）
/// 即直接使用该适配器。
final class AgentSpeechClient implements AgentSpeechClientProtocol {
  /// 创建适配器；ASR 与 TTS 可分别配置地址、模型与密钥。
  /// 未注入 Dio 时自建实例并标记为独占，close 时负责释放。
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

  /// 按需在请求头中加入 Bearer 鉴权信息，密钥为空时不发送该头。
  Map<String, dynamic> _headers(String? key) => {
    if (key?.trim().isNotEmpty == true)
      'authorization': 'Bearer ${key!.trim()}',
  };

  /// 拼接出完整的 API 端点：允许用户填写不带具体路径的 Base URL，
  /// 若已包含目标后缀则不重复追加。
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

  /// 上传录音文件并返回识别文本。
  @override
  Future<String> transcribe(
    File audioFile, {
    void Function(int sent, int total)? onSendProgress,
  }) async => (await _transcribeRequest(
    audioFile,
    onSendProgress: onSendProgress,
    requireText: true,
  ))!;

  /// 向已配置的 ASR 端点发送一小段有效 WAV 数据。这里刻意走真实的
  /// multipart 请求，让设置页无需麦克风录音即可校验地址、密钥与模型；
  /// 响应成功但识别文本为空同样证明端点可达，并按此告知用户。
  @override
  Future<String?> testTranscription() async {
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/nora-agent-asr-test-${DateTime.now().microsecondsSinceEpoch}.wav',
    );
    try {
      await file.writeAsBytes(_silenceWav(), flush: true);
      return await _transcribeRequest(file, requireText: false);
    } finally {
      try {
        await file.delete();
      } catch (_) {
        // 临时测试音频只做尽力清理，删除失败不影响结果。
      }
    }
  }

  /// 发送 multipart 识别请求；requireText 为 true 时把空识别结果视为错误，
  /// 连接测试则允许返回空文本。
  Future<String?> _transcribeRequest(
    File audioFile, {
    void Function(int sent, int total)? onSendProgress,
    required bool requireText,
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
      if (data is! Map) {
        throw const AgentSpeechException('ASR 服务返回了无法解析的响应');
      }
      final detail = data['error'] ?? data['message'];
      if (detail != null && detail.toString().trim().isNotEmpty) {
        throw AgentSpeechException('ASR 服务返回错误：${detail.toString().trim()}');
      }
      final text = data['text']?.toString().trim() ?? '';
      if (requireText && text.isEmpty) {
        throw const AgentSpeechException('ASR 没有识别到文字，请说得更清楚后重试');
      }
      return text.isEmpty ? null : text;
    } on AgentSpeechException {
      rethrow;
    } on DioException catch (error) {
      throw AgentSpeechException(_messageFor(error, 'ASR 请求失败'));
    }
  }

  /// 手工构造 1 秒 16kHz 单声道 16bit 的静音 WAV（44 字节头 + 全零采样），
  /// 供连接测试使用，避免依赖真实录音。
  Uint8List _silenceWav() {
    const sampleRate = 16000;
    const channels = 1;
    const bitsPerSample = 16;
    const durationSeconds = 1;
    const dataLength =
        sampleRate * channels * (bitsPerSample ~/ 8) * durationSeconds;
    final bytes = Uint8List(44 + dataLength);
    final view = ByteData.sublistView(bytes);

    void ascii(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        bytes[offset + i] = value.codeUnitAt(i);
      }
    }

    ascii(0, 'RIFF');
    view.setUint32(4, 36 + dataLength, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    view.setUint32(16, 16, Endian.little);
    view.setUint16(20, 1, Endian.little);
    view.setUint16(22, channels, Endian.little);
    view.setUint32(24, sampleRate, Endian.little);
    view.setUint32(
      28,
      sampleRate * channels * (bitsPerSample ~/ 8),
      Endian.little,
    );
    view.setUint16(32, channels * (bitsPerSample ~/ 8), Endian.little);
    view.setUint16(34, bitsPerSample, Endian.little);
    ascii(36, 'data');
    view.setUint32(40, dataLength, Endian.little);
    return bytes;
  }

  /// 调用 /audio/speech 合成 MP3 并写入临时文件。若响应不是音频类型，
  /// 说明服务端以 JSON 报错，需把错误详情转成异常而不是落盘坏文件。
  @override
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

  /// 把 Dio 网络错误整理为携带 HTTP 状态码与服务端详情的中文消息。
  String _messageFor(DioException error, String prefix) {
    final status = error.response?.statusCode;
    final detail = _safeDetail(error.response?.data);
    if (status == null) return '$prefix，请检查网络和语音服务地址';
    if (detail.isEmpty) return '$prefix（HTTP $status）';
    return '$prefix（HTTP $status）：$detail';
  }

  /// 根据响应 content-type 推断音频扩展名，未知时按请求的 mp3 处理。
  String _audioExtension(String? contentType) {
    final value = contentType?.toLowerCase() ?? '';
    if (value.contains('wav')) return 'wav';
    if (value.contains('ogg') || value.contains('opus')) return 'ogg';
    if (value.contains('aac')) return 'aac';
    return 'mp3';
  }

  /// 从字节、Map 等形态的错误负载中提炼简短详情并截断，防止超长报文
  /// 淹没提示；解析失败时返回可用文本的原始形式。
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

  /// 仅当 Dio 为本适配器自建时才关闭，注入的共享实例由调用方管理。
  @override
  void close() {
    if (_ownsDio) _dio.close(force: true);
  }
}

/// 阿里云百炼（Model Studio）的原生 HTTP 适配器。
///
/// 百炼的 ASR 端点是多模态 JSON 请求，TTS 端点返回短时有效的音频 URL，
/// 两者都不能按 OpenAI 的 multipart/字节流响应处理。
final class BailianSpeechClient implements AgentSpeechClientProtocol {
  /// 创建百炼适配器；未注入 Dio 时自建实例并标记为独占，close 时释放。
  BailianSpeechClient({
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

  /// 上传录音并识别；空结果按未识别到文字报错。
  @override
  Future<String> transcribe(
    File audioFile, {
    void Function(int sent, int total)? onSendProgress,
  }) async {
    final text = await _transcribeRequest(
      audioFile,
      onSendProgress: onSendProgress,
      requireText: true,
    );
    return text ?? (throw const AgentSpeechException('ASR 没有识别到文字，请说得更清楚后重试'));
  }

  /// 用内置静音样本以真实 JSON 请求探测百炼 ASR 配置可用性。
  @override
  Future<String?> testTranscription() async {
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/nora-agent-bailian-asr-test-${DateTime.now().microsecondsSinceEpoch}.wav',
    );
    try {
      await file.writeAsBytes(_silenceWav(), flush: true);
      return await _transcribeRequest(file, requireText: false);
    } finally {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  /// 百炼 ASR 走多模态 JSON 协议：音频需 base64 内联为 data URI 而非
  /// multipart 上传；识别文本可能出现在 output.text 或嵌套的
  /// output.output.sentence.text，按多种形态依次兜底提取。
  Future<String?> _transcribeRequest(
    File audioFile, {
    void Function(int sent, int total)? onSendProgress,
    required bool requireText,
  }) async {
    if (asrModel.trim().isEmpty) {
      throw const AgentSpeechException('请先填写 ASR 模型名称');
    }
    final endpoint = _fullEndpoint(asrBaseUrl, 'ASR');
    try {
      final encoded = base64Encode(await audioFile.readAsBytes());
      final response = await _dio.post<Object?>(
        endpoint,
        data: {
          'model': asrModel.trim(),
          'input': {
            'messages': [
              {
                'role': 'user',
                'content': [
                  {
                    'type': 'input_audio',
                    'input_audio': {'data': 'data:audio/wav;base64,$encoded'},
                  },
                ],
              },
            ],
          },
          'parameters': {'format': 'wav', 'sample_rate': 16000},
        },
        options: Options(
          headers: {
            ..._bearerHeaders(asrApiKey),
            'content-type': 'application/json',
          },
          responseType: ResponseType.json,
        ),
        onSendProgress: onSendProgress,
      );
      final data = response.data;
      if (data is! Map) {
        throw const AgentSpeechException('阿里百炼 ASR 返回了无法解析的响应');
      }
      _throwProviderError(data, 'ASR');
      final output = data['output'];
      final text = output is Map
          ? (output['text'] ??
                (output['output'] is Map
                    ? (output['output'] as Map)['sentence'] is Map
                          ? ((output['output'] as Map)['sentence']
                                as Map)['text']
                          : null
                    : null))
          : data['text'];
      final value = text?.toString().trim() ?? '';
      if (requireText && value.isEmpty) {
        throw const AgentSpeechException('ASR 没有识别到文字，请说得更清楚后重试');
      }
      return value.isEmpty ? null : value;
    } on AgentSpeechException {
      rethrow;
    } on DioException catch (error) {
      throw AgentSpeechException(_messageFor(error, '阿里百炼 ASR 请求失败'));
    }
  }

  /// 百炼 TTS 返回 JSON：音频可能是一个需要二次下载的短时 URL，
  /// 也可能是内联 base64 数据，两种形态都要覆盖；固定请求 24kHz MP3。
  @override
  Future<File> synthesize(String text) async {
    if (ttsModel.trim().isEmpty) {
      throw const AgentSpeechException('请先填写 TTS 模型名称');
    }
    if (ttsVoice.trim().isEmpty) {
      throw const AgentSpeechException('请先填写 TTS 音色名称');
    }
    final endpoint = _fullEndpoint(ttsBaseUrl, 'TTS');
    try {
      final response = await _dio.post<Object?>(
        endpoint,
        data: {
          'model': ttsModel.trim(),
          'input': {
            'text': text,
            'voice': ttsVoice.trim(),
            'format': 'mp3',
            'sample_rate': 24000,
          },
        },
        options: Options(
          headers: {
            ..._bearerHeaders(ttsApiKey),
            'content-type': 'application/json',
          },
          responseType: ResponseType.json,
        ),
      );
      final data = response.data;
      if (data is! Map) {
        throw const AgentSpeechException('阿里百炼 TTS 返回了无法解析的响应');
      }
      _throwProviderError(data, 'TTS');
      final output = data['output'];
      final audio = output is Map ? output['audio'] : null;
      final audioMap = audio is Map ? audio : const <Object?, Object?>{};
      final url = audioMap['url']?.toString().trim() ?? '';
      if (url.isNotEmpty) {
        final download = await _dio.get<List<int>>(
          url,
          options: Options(responseType: ResponseType.bytes),
        );
        return await _writeAudio(
          download.data,
          download.headers.value('content-type'),
        );
      }
      final encoded = audioMap['data']?.toString().trim() ?? '';
      if (encoded.isNotEmpty) {
        try {
          return await _writeAudio(base64Decode(encoded), 'audio/mpeg');
        } on FormatException {
          throw const AgentSpeechException('阿里百炼 TTS 返回的音频数据无法解析');
        }
      }
      throw const AgentSpeechException('阿里百炼 TTS 没有返回音频');
    } on AgentSpeechException {
      rethrow;
    } on DioException catch (error) {
      throw AgentSpeechException(_messageFor(error, '阿里百炼 TTS 请求失败'));
    }
  }

  /// 校验音频字节非空后写入临时文件供播放。
  Future<File> _writeAudio(List<int>? bytes, String? contentType) {
    if (bytes == null || bytes.isEmpty) {
      throw const AgentSpeechException('阿里百炼 TTS 返回了空音频');
    }
    final directory = getTemporaryDirectory();
    return _writeAudioAsync(directory, bytes, contentType);
  }

  /// 实际落盘逻辑：按 content-type 选择扩展名，默认按 MP3 保存。
  Future<File> _writeAudioAsync(
    Future<Directory> directory,
    List<int> bytes,
    String? contentType,
  ) async {
    final target = await directory;
    final extension = contentType?.toLowerCase().contains('wav') == true
        ? 'wav'
        : 'mp3';
    final file = File(
      '${target.path}/nora-agent-bailian-tts-${DateTime.now().microsecondsSinceEpoch}.$extension',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// 仅当 Dio 为自建时才关闭，共享实例由上层管理。
  @override
  void close() {
    if (_ownsDio) _dio.close(force: true);
  }

  /// 复用顶层静音 WAV 构造器供连接测试使用。
  static Uint8List _silenceWav() => _makeSilenceWav();
}

/// MiniMax 语音转文本与文本转音频原生 HTTP 适配器。
final class MiniMaxSpeechClient implements AgentSpeechClientProtocol {
  /// 创建 MiniMax 适配器；未注入 Dio 时自建实例并标记为独占，close 时释放。
  MiniMaxSpeechClient({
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

  /// 上传录音并识别；空结果按未识别到文字报错。
  @override
  Future<String> transcribe(
    File audioFile, {
    void Function(int sent, int total)? onSendProgress,
  }) async {
    final text = await _transcribeRequest(
      audioFile,
      onSendProgress: onSendProgress,
      requireText: true,
    );
    return text ?? (throw const AgentSpeechException('ASR 没有识别到文字，请说得更清楚后重试'));
  }

  /// 用内置静音样本以真实 multipart 请求探测 MiniMax ASR 配置可用性。
  @override
  Future<String?> testTranscription() async {
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/nora-agent-minimax-asr-test-${DateTime.now().microsecondsSinceEpoch}.wav',
    );
    try {
      await file.writeAsBytes(_makeSilenceWav(), flush: true);
      return await _transcribeRequest(file, requireText: false);
    } finally {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  /// MiniMax ASR 使用 multipart 上传，但响应为 JSON 且识别文本可能嵌套
  /// 在 data.text 中，需要与顶层 text 两种形态都做兼容。
  Future<String?> _transcribeRequest(
    File audioFile, {
    void Function(int sent, int total)? onSendProgress,
    required bool requireText,
  }) async {
    if (asrModel.trim().isEmpty) {
      throw const AgentSpeechException('请先填写 ASR 模型名称');
    }
    try {
      final response = await _dio.post<Object?>(
        _fullEndpoint(asrBaseUrl, 'ASR'),
        data: FormData.fromMap({
          'file': await MultipartFile.fromFile(
            audioFile.path,
            filename: 'nora-recording.wav',
          ),
          'model': asrModel.trim(),
          'response_format': 'json',
          'stream': 'false',
        }),
        options: Options(
          headers: _bearerHeaders(asrApiKey),
          responseType: ResponseType.json,
        ),
        onSendProgress: onSendProgress,
      );
      final data = response.data;
      if (data is! Map) {
        throw const AgentSpeechException('MiniMax ASR 返回了无法解析的响应');
      }
      _throwProviderError(data, 'ASR');
      final nested = data['data'];
      final text = nested is Map ? nested['text'] : data['text'];
      final value = text?.toString().trim() ?? '';
      if (requireText && value.isEmpty) {
        throw const AgentSpeechException('ASR 没有识别到文字，请说得更清楚后重试');
      }
      return value.isEmpty ? null : value;
    } on AgentSpeechException {
      rethrow;
    } on DioException catch (error) {
      throw AgentSpeechException(_messageFor(error, 'MiniMax ASR 请求失败'));
    }
  }

  /// MiniMax TTS 为 JSON 请求，音频以十六进制字符串内联返回（非字节流），
  /// 解码后写入临时 MP3 文件；固定 32kHz 单声道 128kbps 参数。
  @override
  Future<File> synthesize(String text) async {
    if (ttsModel.trim().isEmpty) {
      throw const AgentSpeechException('请先填写 TTS 模型名称');
    }
    if (ttsVoice.trim().isEmpty) {
      throw const AgentSpeechException('请先填写 TTS 音色名称');
    }
    try {
      final response = await _dio.post<Object?>(
        _fullEndpoint(ttsBaseUrl, 'TTS'),
        data: {
          'model': ttsModel.trim(),
          'text': text,
          'stream': false,
          'voice_setting': {'voice_id': ttsVoice.trim()},
          'audio_setting': {
            'audio_sample_rate': 32000,
            'bitrate': 128000,
            'format': 'mp3',
            'channel': 1,
          },
        },
        options: Options(
          headers: {
            ..._bearerHeaders(ttsApiKey),
            'content-type': 'application/json',
          },
          responseType: ResponseType.json,
        ),
      );
      final data = response.data;
      if (data is! Map) {
        throw const AgentSpeechException('MiniMax TTS 返回了无法解析的响应');
      }
      _throwProviderError(data, 'TTS');
      final nested = data['data'];
      final encoded = nested is Map ? nested['audio'] : data['audio'];
      final value = encoded?.toString().trim() ?? '';
      if (value.isEmpty) {
        throw const AgentSpeechException('MiniMax TTS 没有返回音频');
      }
      return await _writeAudio(_decodeHex(value));
    } on AgentSpeechException {
      rethrow;
    } on DioException catch (error) {
      throw AgentSpeechException(_messageFor(error, 'MiniMax TTS 请求失败'));
    }
  }

  /// 将解码后的音频字节写入临时 MP3 文件供播放。
  Future<File> _writeAudio(List<int> bytes) async {
    if (bytes.isEmpty) {
      throw const AgentSpeechException('MiniMax TTS 返回了空音频');
    }
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/nora-agent-minimax-tts-${DateTime.now().microsecondsSinceEpoch}.mp3',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// 把十六进制音频串还原为字节；长度非法或含非十六进制字符时报中文错误。
  List<int> _decodeHex(String value) {
    if (value.length.isOdd) {
      throw const AgentSpeechException('MiniMax TTS 返回的音频数据无法解析');
    }
    try {
      return [
        for (var i = 0; i < value.length; i += 2)
          int.parse(value.substring(i, i + 2), radix: 16),
      ];
    } on FormatException {
      throw const AgentSpeechException('MiniMax TTS 返回的音频数据无法解析');
    }
  }

  /// 仅当 Dio 为自建时才关闭，共享实例由上层管理。
  @override
  void close() {
    if (_ownsDio) _dio.close(force: true);
  }
}

/// 校验 Base URL 并返回完整端点。部分厂商要求填写含版本的完整端点
/// 路径，因此这里不做任何路径拼接，只校验协议合法性。
String _fullEndpoint(String base, String service) {
  final raw = base.trim();
  if (raw.isEmpty) throw AgentSpeechException('请先填写 $service API Base URL');
  final uri = Uri.tryParse(raw);
  if (uri == null || !{'http', 'https'}.contains(uri.scheme.toLowerCase())) {
    throw const AgentSpeechException('语音 API Base URL 必须是有效的 HTTP(S) 地址');
  }
  return uri.toString();
}

/// 密钥非空时生成 Bearer 鉴权头，供各原生厂商适配器共用。
Map<String, String> _bearerHeaders(String? key) => {
  if (key?.trim().isNotEmpty == true) 'authorization': 'Bearer ${key!.trim()}',
};

/// 统一检查厂商 JSON 响应中的 code/message 字段：部分厂商 HTTP 200 也携带
/// 业务错误码，非 0/200 的错误码或任意错误文案都视为失败并抛出异常。
void _throwProviderError(Map data, String service) {
  final code = data['code']?.toString().trim() ?? '';
  final detail = data['message'] ?? data['error'] ?? data['msg'];
  final detailText = detail?.toString().trim() ?? '';
  if ((code.isNotEmpty && code != '0' && code != '200') ||
      detailText.isNotEmpty) {
    final value = detailText.isNotEmpty ? detailText : code;
    throw AgentSpeechException('$service 服务返回错误：$value');
  }
}

/// 把 Dio 网络错误整理成携带 HTTP 状态码与服务端详情的中文消息。
String _messageFor(DioException error, String prefix) {
  final status = error.response?.statusCode;
  final value = _safeDetail(error.response?.data);
  if (status == null) return '$prefix，请检查网络和语音服务地址';
  if (value.isEmpty) return '$prefix（HTTP $status）';
  return '$prefix（HTTP $status）：$value';
}

/// 从字节、Map 等形态的错误负载中提炼简短详情并截断，供错误提示使用。
String _safeDetail(Object? data) {
  Object? value = data;
  if (value is List<int>) value = utf8.decode(value, allowMalformed: true);
  if (value is Map) {
    value =
        value['error'] ?? value['message'] ?? value['detail'] ?? value['msg'];
    if (value is Map) value = value['message'] ?? value['detail'];
  }
  final text = value?.toString().trim() ?? '';
  return text.length > 240 ? text.substring(0, 240) : text;
}

/// 构造 1 秒 16kHz 单声道 16bit 的静音 WAV（44 字节头 + 全零采样），
/// 供各厂商连接测试复用，避免依赖真实麦克风录音。
Uint8List _makeSilenceWav() {
  const sampleRate = 16000;
  const channels = 1;
  const bitsPerSample = 16;
  const durationSeconds = 1;
  const dataLength =
      sampleRate * channels * (bitsPerSample ~/ 8) * durationSeconds;
  final bytes = Uint8List(44 + dataLength);
  final view = ByteData.sublistView(bytes);

  void ascii(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      bytes[offset + i] = value.codeUnitAt(i);
    }
  }

  ascii(0, 'RIFF');
  view.setUint32(4, 36 + dataLength, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  view.setUint32(16, 16, Endian.little);
  view.setUint16(20, 1, Endian.little);
  view.setUint16(22, channels, Endian.little);
  view.setUint32(24, sampleRate, Endian.little);
  view.setUint32(
    28,
    sampleRate * channels * (bitsPerSample ~/ 8),
    Endian.little,
  );
  view.setUint16(32, channels * (bitsPerSample ~/ 8), Endian.little);
  view.setUint16(34, bitsPerSample, Endian.little);
  ascii(36, 'data');
  view.setUint32(40, dataLength, Endian.little);
  return bytes;
}

/// Agent 工具层依赖的播报抽象：只暴露朗读与停止，隐藏 TTS 厂商细节。
abstract interface class AgentNarrator {
  /// 合成并朗读文本；waitForCompletion 为 false 时在音频开始播放后即返回。
  Future<void> speak(String text, {bool waitForCompletion = true});
  /// 立即停止当前播报。
  Future<void> stopSpeaking();
}

/// 语音服务门面：统一管理录音、ASR 识别、TTS 播报与进度状态，
/// 并按设置的厂商选择器组装具体语音适配器。
final class AgentSpeechService implements AgentNarrator {
  /// 创建语音服务；Ref 用于读取 Agent 语音设置与密钥。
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

  /// 识别过程进度，供 UI 以 ValueListenable 方式订阅。
  ValueListenable<AgentSpeechProgress> get progress => _progress;

  /// 启动阶段提前完成不必打开麦克风即可做的准备工作。返回共享 Future，
  /// 避免 widget 反复重建时多次触发安全存储或平台通道读取。
  Future<void> warmUp() => _warmUpFuture ??= _warmUpInternal();

  /// 预热平台权限通道；ASR 配置齐全时顺带预读一次密钥。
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

  /// 预热权限查询通道；失败只记录时序日志，不阻断应用启动。
  Future<void> _warmPermissionChannel() async {
    try {
      await const SystemRepository().permissionStatus();
    } catch (error) {
      // 开始录音时还会再次校验权限；平台通道缺失绝不能导致应用启动失败。
      _speechTiming('permission channel warm-up skipped: $error');
    }
  }

  /// 开始录音，并在用户说话的同时预读 ASR 密钥；启动失败时复位进度。
  Future<void> startRecording() async {
    _setProgress(AgentSpeechPhase.recording, clearProgress: true);
    // 安全存储首次访问可能明显偏慢，趁录音期间读取，避免拉长
    // 停止录音到上传之间的空窗。
    _asrApiKeyFuture = _readAsrApiKeySafely();
    try {
      await _recorder.start();
    } catch (_) {
      _resetProgress();
      _asrApiKeyFuture = null;
      rethrow;
    }
  }

  /// 停止录音并走完"收尾→取密钥→上传→等待识别"的完整链路，全程按阶段
  /// 更新进度；上传字节发完即切换到识别阶段，临时录音文件在 finally 中
  /// 无论成败都会清理。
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
        final client = _asrClient(settings.settings, asrApiKey: key);
        final text = await client.transcribe(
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
        client.close();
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
          // 临时录音文件只做尽力清理，删除失败不影响识别结果。
        }
      }
      total.stop();
      _speechTiming('ASR total ${total.elapsedMilliseconds} ms');
      _resetProgress();
      _asrApiKeyFuture = null;
    }
  }

  /// 取消录音并复位进度与密钥预读状态。
  Future<void> cancelRecording() async {
    await _recorder.cancel();
    _resetProgress();
    _asrApiKeyFuture = null;
  }

  /// 合成并播放语音。waitForCompletion 为 true 时等待整段播完；
  /// 为 false 时只等播放开始即返回，让后续工具指令可以打断播报。
  /// 每次播报前清理上一次的临时文件，避免缓存堆积。
  @override
  Future<void> speak(String text, {bool waitForCompletion = true}) async {
    final value = text.trim();
    if (value.isEmpty) return;
    final settings = _ref.read(agentSettingsProvider);
    final key = await _ref.read(agentSettingsProvider.notifier).readTtsApiKey();
    final client = _ttsClient(settings.settings, ttsApiKey: key);
    try {
      await _ttsPlayer.stop();
      final file = await client.synthesize(value);
      try {
        await _lastTtsFile?.delete();
      } catch (_) {
        // 临时音频只做尽力清理，删除失败不影响播报。
      }
      _lastTtsFile = file;
      await _ttsPlayer.setFilePath(file.path);
      final playback = _ttsPlayer.play();
      if (waitForCompletion) {
        await playback;
      } else {
        // 工具执行在音频开始播放时即完成，这样在播报期间仍可下达
        // "停止播报"等后续指令。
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

  /// 立即停止当前播报。
  @override
  Future<void> stopSpeaking() => _ttsPlayer.stop();

  /// 按设置中的 ASR 厂商选择器创建识别适配器，复用共享 Dio。
  AgentSpeechClientProtocol _asrClient(
    AgentSettings settings, {
    String? asrApiKey,
  }) => _clientFor(settings.asrProvider, settings, asrApiKey: asrApiKey);

  /// 按设置中的 TTS 厂商选择器创建合成适配器，复用共享 Dio。
  AgentSpeechClientProtocol _ttsClient(
    AgentSettings settings, {
    String? ttsApiKey,
  }) => _clientFor(settings.ttsProvider, settings, ttsApiKey: ttsApiKey);

  /// 厂商到具体语音适配器的映射；同一套地址/模型字段按各厂商协议
  /// 交给对应适配器解释，注入共享 Dio 以复用连接池。
  AgentSpeechClientProtocol _clientFor(
    AgentSpeechProvider provider,
    AgentSettings settings, {
    String? asrApiKey,
    String? ttsApiKey,
  }) => switch (provider) {
    AgentSpeechProvider.openAiCompatible => AgentSpeechClient(
      asrBaseUrl: settings.asrBaseUrl,
      asrModel: settings.asrModel,
      ttsBaseUrl: settings.ttsBaseUrl,
      ttsModel: settings.ttsModel,
      ttsVoice: settings.ttsVoice,
      asrApiKey: asrApiKey,
      ttsApiKey: ttsApiKey,
      dio: _dio,
    ),
    AgentSpeechProvider.bailian => BailianSpeechClient(
      asrBaseUrl: settings.asrBaseUrl,
      asrModel: settings.asrModel,
      ttsBaseUrl: settings.ttsBaseUrl,
      ttsModel: settings.ttsModel,
      ttsVoice: settings.ttsVoice,
      asrApiKey: asrApiKey,
      ttsApiKey: ttsApiKey,
      dio: _dio,
    ),
    AgentSpeechProvider.minimax => MiniMaxSpeechClient(
      asrBaseUrl: settings.asrBaseUrl,
      asrModel: settings.asrModel,
      ttsBaseUrl: settings.ttsBaseUrl,
      ttsModel: settings.ttsModel,
      ttsVoice: settings.ttsVoice,
      asrApiKey: asrApiKey,
      ttsApiKey: ttsApiKey,
      dio: _dio,
    ),
  };

  /// 释放全部资源：播放器、通道、临时文件；重复调用安全。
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
      // 临时音频只做尽力清理，删除失败不影响销毁流程。
    }
  }

  /// 安全读取 ASR 密钥：安全存储异常只记时序日志并返回 null，
  /// 让无密钥的公开端点仍可继续识别。
  Future<String?> _readAsrApiKeySafely() async {
    try {
      return await _ref.read(agentSettingsProvider.notifier).readAsrApiKey();
    } catch (error) {
      _speechTiming('ASR key read failed: $error');
      return null;
    }
  }

  /// 供设置页调用：用当前配置真实探测 ASR 可用性，返回识别样本或 null。
  Future<String?> testAsrConnection() async {
    final settings = _ref.read(agentSettingsProvider);
    final key = await _readAsrApiKeySafely();
    final client = _asrClient(settings.settings, asrApiKey: key);
    try {
      return await client.testTranscription();
    } finally {
      client.close();
    }
  }

  /// 供设置页调用：合成一句中文测试语音并播放，验证 TTS 配置可用。
  Future<void> testTtsConnection() => speak('这是 NoraMusic 的测试语音。');

  /// 更新进度快照并维护耗时计时器；已销毁或回到空闲时不再写入。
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

  /// 停止计时并复位为空闲快照。
  void _resetProgress() {
    _progressTicker?.cancel();
    _progressTicker = null;
    _progressClock?.stop();
    _progressClock = null;
    if (_disposed) return;
    _progress.value = const AgentSpeechProgress();
  }

  /// 仅调试模式输出的耗时日志，用于定位录音与识别链路的性能瓶颈。
  void _speechTiming(String message) {
    if (kDebugMode) debugPrint('NoraSpeech timing: $message');
  }
}

/// 全局语音服务：随 Provider 生命周期创建，销毁时自动释放录音、播放器
/// 与网络资源。
final agentSpeechServiceProvider = Provider<AgentSpeechService>((ref) {
  final service = AgentSpeechService(ref);
  ref.onDispose(service.dispose);
  return service;
});

/// Agent 工具只依赖播报能力，与 ASR 厂商选择解耦。
final agentNarratorProvider = Provider<AgentNarrator>(
  (ref) => ref.watch(agentSpeechServiceProvider),
);
