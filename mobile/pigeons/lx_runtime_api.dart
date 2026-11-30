import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/gen/lx_runtime_api.dart',
    kotlinOut:
        'android/app/src/main/kotlin/top/mynora/noramusic/lx/LxRuntimePigeon.kt',
    kotlinOptions: KotlinOptions(package: 'top.mynora.noramusic.lx'),
    swiftOut: 'ios/Runner/LxRuntimePigeon.swift',
    swiftOptions: SwiftOptions(),
    dartOptions: DartOptions(),
  ),
)
/// Flutter -> 主进程 LxHostGateway。桥只传值对象与受控文件引用，
/// 不传脚本内容、Dart closure 或 Dio Response。
class LxLoadRequest {
  final String scriptId;
  final String scriptSha256;

  /// 应用私有目录相对路径；:lx_runtime 与主进程同 UID，可自行打开。
  final String scriptFileReference;
  final String protocolVersion;
  final int runtimeGeneration;
  final int budgetMs;
  LxLoadRequest({
    required this.scriptId,
    required this.scriptSha256,
    required this.scriptFileReference,
    required this.protocolVersion,
    required this.runtimeGeneration,
    required this.budgetMs,
  });
}

class LxMusicUrlRequest {
  final String requestId;
  final int runtimeGeneration;
  final String platform;
  final String quality;

  /// Track 的 JSON 快照（schemaVersion 1）。
  final String musicInfoJson;
  final int remainingBudgetMs;
  LxMusicUrlRequest({
    required this.requestId,
    required this.runtimeGeneration,
    required this.platform,
    required this.quality,
    required this.musicInfoJson,
    required this.remainingBudgetMs,
  });
}

class LxCancelRequest {
  final String requestId;
  final int runtimeGeneration;
  LxCancelRequest({required this.requestId, required this.runtimeGeneration});
}

class LxDisposeRequest {
  final int runtimeGeneration;
  final String reason;
  LxDisposeRequest({required this.runtimeGeneration, required this.reason});
}

/// 结构化失败而不是抛异常：宿主把 code/message/retryable 映射成 AppError。
class LxErrorInfo {
  final String code;
  final String message;
  final bool retryable;
  final String? cause;
  LxErrorInfo({
    required this.code,
    required this.message,
    required this.retryable,
    this.cause,
  });
}

class LxLoadResult {
  final int runtimeGeneration;

  /// 握手成功时为脚本声明的 sources JSON；失败时为 null。
  final String? sourcesJson;
  final LxErrorInfo? error;
  LxLoadResult({required this.runtimeGeneration, this.sourcesJson, this.error});
}

class LxMusicUrlResult {
  final String requestId;
  final int runtimeGeneration;

  /// 解析成功时为 {source, action, data:{type,url}} 信封 JSON。
  final String? envelopeJson;
  final LxErrorInfo? error;
  LxMusicUrlResult({
    required this.requestId,
    required this.runtimeGeneration,
    this.envelopeJson,
    this.error,
  });
}

class LxAckResult {
  final int runtimeGeneration;
  final LxErrorInfo? error;
  LxAckResult({required this.runtimeGeneration, this.error});
}

class LxRuntimeStatus {

  /// idle / initializing / ready / failed / dead
  final String phase;
  final int runtimeGeneration;
  final int? servicePid;
  final String? scriptId;
  LxRuntimeStatus({
    required this.phase,
    required this.runtimeGeneration,
    this.servicePid,
    this.scriptId,
  });
}

@HostApi()
abstract class LxRuntimeHostApi {
  LxLoadResult loadScript(LxLoadRequest request);
  LxMusicUrlResult requestMusicUrl(LxMusicUrlRequest request);
  LxAckResult cancelRequest(LxCancelRequest request);
  LxAckResult disposeRuntime(LxDisposeRequest request);
  LxRuntimeStatus status();
}

/// 主进程 -> Flutter 的运行事件。eventType:
/// init / inited / initFailed / result / error / crash / log
class LxRuntimeEventDto {
  final String scriptId;
  final int runtimeGeneration;
  final String eventType;
  final String? requestId;

  /// 脱敏后的附加 JSON（不含完整 URL/rawScript/Token/Cookie）。
  final String? payloadJson;
  LxRuntimeEventDto({
    required this.scriptId,
    required this.runtimeGeneration,
    required this.eventType,
    this.requestId,
    this.payloadJson,
  });
}

@FlutterApi()
abstract class LxRuntimeEventApi {
  void runtimeEvent(LxRuntimeEventDto event);
}
