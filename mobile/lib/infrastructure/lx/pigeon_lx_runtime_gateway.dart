import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show BinaryMessenger;
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/lx_runtime_gateway.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';
import 'package:noramusic/gen/lx_runtime_api.dart';

/// [LxRuntimeGateway] 的 Pigeon 传输实现。
///
/// 只做编解码与兜底超时：把 domain 命令翻成桥 DTO，等待原生回包，按代次与
/// source/action 校验后交回 domain 类型。原生 watchdog 才是回收卡死 JS 的
/// 权威；这里的 `Future.timeout` 只在原生异常沉默时停止 Dart 侧等待。
///
/// crash / log 由原生经 [LxRuntimeEventApi] 主动上报，转成 [RuntimeEvent]
/// 广播给上层 controller（递增代次、清能力）。inited/result/error 走
/// HostApi 的 Future 回包，不进事件流。
final class PigeonLxRuntimeGateway
    implements LxRuntimeGateway, LxRuntimeEventApi {
  PigeonLxRuntimeGateway({BinaryMessenger? binaryMessenger})
    : _host = LxRuntimeHostApi(binaryMessenger: binaryMessenger) {
    LxRuntimeEventApi.setUp(this, binaryMessenger: binaryMessenger);
  }

  final LxRuntimeHostApi _host;
  final StreamController<RuntimeEvent> _events =
      StreamController<RuntimeEvent>.broadcast();

  /// 原生兜底超时之上的宽限，避免 Dart 比原生 watchdog 先放弃。
  static const Duration _grace = Duration(milliseconds: 500);
  // Android 侧先绑定服务（最多 8s），随后才开始 10s 握手预算。
  static const Duration _bindBudget = Duration(seconds: 8);

  @override
  Stream<RuntimeEvent> get events => _events.stream;

  @override
  Future<Map<String, Object?>> loadScript(LoadScriptCommand command) async {
    final budget = RuntimeBudget.handshake;
    final LxLoadResult result;
    try {
      result = await _host
          .loadScript(
            LxLoadRequest(
              scriptId: command.scriptId.value,
              scriptSha256: command.scriptSha256,
              scriptFileReference: command.scriptFileReference,
              protocolVersion: command.protocolVersion,
              runtimeGeneration: command.runtimeGeneration,
              budgetMs: budget.inMilliseconds,
            ),
          )
          .timeout(_bindBudget + budget + _grace);
    } on TimeoutException {
      throw SourceException(_timeoutError('loadScript'));
    }
    final error = result.error;
    if (error != null) throw SourceException(_mapError(error));
    final sources = result.sourcesJson;
    if (sources == null) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.sourceInitFailed,
          message: '脚本握手缺少 inited 声明',
          kind: AppErrorKind.unknown,
          retryable: false,
        ),
      );
    }
    try {
      final decoded = jsonDecode(sources);
      if (decoded is! Map<String, Object?>) {
        throw const FormatException('inited payload is not an object');
      }
      return decoded;
    } on FormatException {
      throw const SourceException(
        AppError(
          code: ErrorCodes.sourceInitFailed,
          message: 'inited 声明不是合法 JSON 对象',
          kind: AppErrorKind.validation,
          retryable: false,
        ),
      );
    }
  }

  @override
  Future<ResolvedUrlEnvelope> requestMusicUrl(
    RequestMusicUrlCommand command,
  ) async {
    final budget = Duration(milliseconds: command.remainingBudgetMs);
    final LxMusicUrlResult result;
    try {
      result = await _host
          .requestMusicUrl(
            LxMusicUrlRequest(
              requestId: command.requestId,
              runtimeGeneration: command.runtimeGeneration,
              platform: command.platform.value,
              quality: command.quality,
              musicInfoJson: jsonEncode(command.musicInfo),
              remainingBudgetMs: command.remainingBudgetMs,
            ),
          )
          .timeout(budget + _grace);
    } on TimeoutException {
      throw SourceException(_timeoutError('requestMusicUrl'));
    }
    if (result.requestId != command.requestId ||
        result.runtimeGeneration != command.runtimeGeneration) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.sourceCrashed,
          message: '解析响应已失效，请重试',
          kind: AppErrorKind.conflict,
          retryable: true,
        ),
      );
    }
    final error = result.error;
    if (error != null) throw SourceException(_mapError(error));
    final envelopeJson = result.envelopeJson;
    if (envelopeJson == null) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.resourceUnavailable,
          message: '解析结果为空',
          kind: AppErrorKind.unknown,
          retryable: true,
        ),
      );
    }
    return _decodeEnvelope(envelopeJson, command);
  }

  @override
  Future<void> cancelRequest(CancelRequestCommand command) async {
    await _host.cancelRequest(
      LxCancelRequest(
        requestId: command.requestId,
        runtimeGeneration: command.runtimeGeneration,
      ),
    );
  }

  @override
  Future<void> disposeRuntime(DisposeRuntimeCommand command) async {
    await _host.disposeRuntime(
      LxDisposeRequest(
        runtimeGeneration: command.runtimeGeneration,
        reason: command.reason.name,
      ),
    );
  }

  /// 解析并二次校验曲目解析信封：JSON 形态、source/action 与请求一致后才
  /// 构造 [ResolvedUrlEnvelope]，防止原生回包串台或掺入非法 URL。
  ResolvedUrlEnvelope _decodeEnvelope(
    String envelopeJson,
    RequestMusicUrlCommand command,
  ) {
    final Object? decoded;
    try {
      decoded = jsonDecode(envelopeJson);
    } on FormatException {
      throw const SourceException(
        AppError(
          code: ErrorCodes.resourceUnavailable,
          message: '解析信封不是合法 JSON',
          kind: AppErrorKind.validation,
          retryable: false,
        ),
      );
    }
    if (decoded is! Map) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.resourceUnavailable,
          message: '解析信封不是对象',
          kind: AppErrorKind.validation,
          retryable: false,
        ),
      );
    }
    final source = decoded['source']?.toString() ?? '';
    final action = decoded['action']?.toString() ?? '';
    final data = decoded['data'];
    final url = data is Map ? data['url']?.toString() ?? '' : '';
    if (source != command.platform.value ||
        action != RuntimeProtocol.actionMusicUrl) {
      // 宿主再校验与请求一致：source/action 不符即丢弃，防串台。
      throw SourceException(
        AppError(
          code: ErrorCodes.resourceUnavailable,
          message: '解析信封与请求不一致',
          kind: AppErrorKind.conflict,
          retryable: false,
          fieldErrors: {
            'expectedSource': command.platform.value,
            'source': source,
          },
        ),
      );
    }
    try {
      return ResolvedUrlEnvelope(
        source: SourceCode(source),
        action: action,
        quality: command.quality,
        url: url,
        runtimeGeneration: command.runtimeGeneration,
      );
    } on FormatException catch (e) {
      throw SourceException(
        AppError(
          code: ErrorCodes.resourceUnavailable,
          message: '解析 URL 非法',
          kind: AppErrorKind.validation,
          retryable: false,
          cause: e.message,
        ),
      );
    }
  }

  /// 组装 sourceTimeout 域错误，消息中带上具体操作名便于排查。
  AppError _timeoutError(String op) => AppError(
    code: ErrorCodes.sourceTimeout,
    message: '$op 超出运行预算',
    kind: AppErrorKind.timeout,
    retryable: true,
  );

  /// 把原生错误码映射为 domain AppError；StaleGeneration 属于代次失效，
  /// 用引导用户重新激活音源的文案覆盖原始消息并标记可重试。
  AppError _mapError(LxErrorInfo info) {
    final code = switch (info.code) {
      'SourceTimeout' => ErrorCodes.sourceTimeout,
      'SourceCrashed' => ErrorCodes.sourceCrashed,
      'RateLimited' => ErrorCodes.rateLimited,
      'AccessRestricted' => ErrorCodes.accessRestricted,
      'ScriptLoadFailed' || 'InitFailed' => ErrorCodes.sourceInitFailed,
      'StaleGeneration' => ErrorCodes.sourceRuntimeUnavailable,
      _ => ErrorCodes.resourceUnavailable,
    };
    final kind = switch (info.code) {
      'SourceTimeout' => AppErrorKind.timeout,
      'SourceCrashed' => AppErrorKind.player,
      'RateLimited' => AppErrorKind.network,
      'AccessRestricted' => AppErrorKind.permission,
      'StaleGeneration' => AppErrorKind.conflict,
      'ServiceUnavailable' => AppErrorKind.storage,
      _ => AppErrorKind.unknown,
    };
    return AppError(
      code: code,
      message: info.code == 'StaleGeneration'
          ? '音源运行时未就绪，请重试或重新激活音源'
          : info.message,
      kind: kind,
      retryable: info.code == 'StaleGeneration' || info.retryable,
      cause: info.cause,
    );
  }

  /// 原生主动上报的事件入口：翻译成 domain 事件后广播，流已关闭则丢弃。
  @override
  void runtimeEvent(LxRuntimeEventDto event) {
    final runtimeEvent = _toDomainEvent(event);
    if (runtimeEvent != null && !_events.isClosed) {
      _events.add(runtimeEvent);
    }
  }

  /// 识别 crash / log / updateAlert 三类事件；其余类型返回 null 由调用方丢弃。
  RuntimeEvent? _toDomainEvent(LxRuntimeEventDto dto) {
    final scriptId = _tryScriptId(dto.scriptId);
    if (scriptId == null) return null;
    switch (dto.eventType) {
      case 'crash':
        return RuntimeCrashEvent(
          scriptId: scriptId,
          runtimeGeneration: dto.runtimeGeneration,
          reason: dto.payloadJson ?? 'runtime crashed',
        );
      case 'log':
        return RuntimeLogEvent(
          scriptId: scriptId,
          runtimeGeneration: dto.runtimeGeneration,
          message: dto.payloadJson ?? '',
        );
      case RuntimeProtocol.eventUpdateAlert:
        return _parseUpdateAlert(
          scriptId: scriptId,
          runtimeGeneration: dto.runtimeGeneration,
          payloadJson: dto.payloadJson,
        );
      default:
        return null;
    }
  }

  RuntimeUpdateAlertEvent? _parseUpdateAlert({
    required SourceScriptId scriptId,
    required int runtimeGeneration,
    required String? payloadJson,
  }) {
    final raw = payloadJson?.trim();
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final log = (decoded['log'] ?? decoded['updateMsg'] ?? '')
          .toString()
          .trim();
      final rawUrl = (decoded['updateUrl'] ?? '').toString().trim();
      final parsedUrl = rawUrl.isEmpty ? null : Uri.tryParse(rawUrl);
      final updateUrl =
          parsedUrl != null &&
              parsedUrl.scheme == 'https' &&
              parsedUrl.host.isNotEmpty
          ? parsedUrl.toString()
          : null;
      if (log.isEmpty && updateUrl == null) return null;
      return RuntimeUpdateAlertEvent(
        scriptId: scriptId,
        runtimeGeneration: runtimeGeneration,
        log: log,
        updateUrl: updateUrl,
      );
    } on FormatException {
      return null;
    }
  }

  /// 原生可能上报未知 scriptId；构造校验失败按“忽略该事件”处理而非抛错。
  SourceScriptId? _tryScriptId(String raw) {
    try {
      return SourceScriptId(raw);
    } on FormatException {
      return null;
    }
  }

  /// 下线事件通道并关闭广播流，断开 Dart 侧与原生回调的引用环。
  Future<void> dispose() async {
    LxRuntimeEventApi.setUp(null);
    await _events.close();
  }
}
