import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/song_key.dart';

/// 桥 DTO 的 schema 版本。DTO 不传 Dart closure，也不传 Dio Response。
abstract final class RuntimeBridgeSchema {
  static const int schemaVersion = 1;

  /// 脚本返回 URL 的最大长度。
  static const int maxUrlLength = 2048;
}

/// 宿主 -> 运行时的命令。
///
/// 每条命令都带代次；运行时侧必须拒绝旧代次命令，切源后旧进程的结果
/// 不能复活旧源。
sealed class RuntimeCommand {
  /// 记录命令所属的运行时代次。
  const RuntimeCommand({required this.runtimeGeneration});

  final int runtimeGeneration;
}

/// `loadScript`：scriptId、hash、代次、私有文件受控引用和协议版本。
///
/// 跨进程传大脚本用只读文件描述符或分块传输，不把 9 MB 文本塞进单次
/// Binder 消息，所以这里只传受控引用，不传脚本内容。
final class LoadScriptCommand extends RuntimeCommand {
  /// 下发加载脚本命令，携带脚本 ID、哈希、私有文件引用与协议版本。
  const LoadScriptCommand({
    required super.runtimeGeneration,
    required this.scriptId,
    required this.scriptSha256,
    required this.scriptFileReference,
    this.protocolVersion = RuntimeProtocol.protocolVersion,
  });

  final SourceScriptId scriptId;
  final String scriptSha256;
  final String scriptFileReference;
  final String protocolVersion;
}

/// `requestMusicUrl`：requestId、代次、平台、音质、musicInfo JSON 和
/// 剩余预算毫秒数。
final class RequestMusicUrlCommand extends RuntimeCommand {
  /// 下发解析播放地址命令；校验 requestId、quality 非空且剩余预算非负，
  /// musicInfo 以不可变 Map 保存。
  RequestMusicUrlCommand({
    required super.runtimeGeneration,
    required this.requestId,
    required this.platform,
    required this.quality,
    required Map<String, Object?> musicInfo,
    required this.remainingBudgetMs,
  }) : musicInfo = Map.unmodifiable(musicInfo) {
    if (requestId.trim().isEmpty) {
      throw FormatException('requestId is required');
    }
    if (quality.trim().isEmpty) {
      throw FormatException('quality is required');
    }
    if (remainingBudgetMs < 0) {
      throw FormatException('remainingBudgetMs must not be negative');
    }
  }

  final String requestId;
  final SourceCode platform;
  final String quality;
  final Map<String, Object?> musicInfo;
  final int remainingBudgetMs;
}

/// `cancelRequest`：取消确认；晚到结果无效。
final class CancelRequestCommand extends RuntimeCommand {
  /// 下发取消指定请求的命令。
  const CancelRequestCommand({
    required super.runtimeGeneration,
    required this.requestId,
  });

  final String requestId;
}

/// 释放运行时的原因：用户停用、切换音源、脚本移除或应用关闭。
enum DisposeReason { userDeactivated, sourceSwitched, scriptRemoved, shutdown }

/// `disposeRuntime`：释放确认；超时执行 watchdog。
final class DisposeRuntimeCommand extends RuntimeCommand {
  /// 下发释放运行时命令，携带释放原因。
  const DisposeRuntimeCommand({
    required super.runtimeGeneration,
    required this.reason,
  });

  final DisposeReason reason;
}

/// 运行时 -> 宿主的事件。
sealed class RuntimeEvent {
  /// 记录事件来源脚本、所属代次及可选请求 ID。
  const RuntimeEvent({
    required this.scriptId,
    required this.runtimeGeneration,
    this.requestId,
  });

  final SourceScriptId scriptId;
  final int runtimeGeneration;
  final String? requestId;
}

/// `inited`：只允许一次初始化，字段校验失败即 InitFailed。
final class RuntimeInitializedEvent extends RuntimeEvent {
  /// 携带脚本初始化成功时上报的 sources 表。
  const RuntimeInitializedEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required this.sources,
  });

  final Map<String, Object?> sources;
}

/// 脚本初始化失败事件，携带结构化错误。
final class RuntimeInitFailedEvent extends RuntimeEvent {
  /// 携带导致初始化失败的 [AppError]。
  const RuntimeInitFailedEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required this.error,
  });

  final AppError error;
}

/// 解析结果信封。脚本返回字符串 URL，preload 验证后包成
/// `{source, action, data:{type,url}}`；宿主再校验与请求一致。
final class ResolvedUrlEnvelope {
  /// 封装解析结果；校验 URL 不超长、可解析且为可公开访问的 HTTP(S)。
  ResolvedUrlEnvelope({
    required this.source,
    required this.action,
    required this.quality,
    required this.url,
    this.runtimeGeneration,
  }) {
    if (url.length > RuntimeBridgeSchema.maxUrlLength) {
      throw FormatException('Resolved URL exceeds the length limit');
    }
    final parsed = Uri.tryParse(url);
    if (parsed == null) {
      throw FormatException('Resolved URL is not parseable');
    }
    // 只接受 HTTP(S)：file/content/javascript/data 一律拒绝。
    // 本地 URI 只由宿主资产 Repository 创建，不来自脚本。
    validatePublicCatalogUri(parsed, 'resolved url');
  }

  final SourceCode source;
  final String action;
  final String quality;
  final String url;

  /// 由宿主在结果结算后写入，绝不取脚本 JSON 中的值。
  final int? runtimeGeneration;
}

/// 单个请求的成功结果事件，携带解析后的 URL 信封。
final class RuntimeResultEvent extends RuntimeEvent {
  /// 关联到具体 requestId 并附带解析结果 [ResolvedUrlEnvelope]。
  const RuntimeResultEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required super.requestId,
    required this.envelope,
  });

  final ResolvedUrlEnvelope envelope;
}

/// 单个请求的失败结果事件，携带结构化错误。
final class RuntimeErrorEvent extends RuntimeEvent {
  /// 关联到具体 requestId 并附带 [AppError]。
  const RuntimeErrorEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required super.requestId,
    required this.error,
  });

  final AppError error;
}

/// 进程死亡。统一拒绝本代次 pending，标 `SourceCrashed`，清能力并递增代次。
final class RuntimeCrashEvent extends RuntimeEvent {
  /// 携带进程死亡原因。
  const RuntimeCrashEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required this.reason,
  });

  final String reason;
}

/// 脱敏日志：不含完整 URL、rawScript、Token、Cookie、密钥或音频。
final class RuntimeLogEvent extends RuntimeEvent {
  /// 携带已脱敏的日志文本。
  const RuntimeLogEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required this.message,
  });

  final String message;
}

/// 音源脚本上报的新版本提示事件（对应 LX 协议 `updateAlert`）。
final class RuntimeUpdateAlertEvent extends RuntimeEvent {
  /// 携带更新日志与可选 HTTPS 更新链接。
  const RuntimeUpdateAlertEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required this.log,
    this.updateUrl,
  });

  /// 更新说明文本（来自脚本 `log` / `updateMsg`）。
  final String log;

  /// 可选的 HTTPS 更新下载地址（非合法 HTTPS 地址将被忽略）。
  final String? updateUrl;
}

/// LX 对外协议常量。`lx.version` 与 App 版本无关。
abstract final class RuntimeProtocol {
  static const String protocolVersion = '2.0.0';
  static const String env = 'mobile';
  static const String eventRequest = 'request';
  static const String eventInited = 'inited';
  static const String eventUpdateAlert = 'updateAlert';
  static const String actionMusicUrl = 'musicUrl';
}
