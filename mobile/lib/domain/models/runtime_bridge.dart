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
  const RuntimeCommand({required this.runtimeGeneration});

  final int runtimeGeneration;
}

/// `loadScript`：scriptId、hash、代次、私有文件受控引用和协议版本。
///
/// 跨进程传大脚本用只读文件描述符或分块传输，不把 9 MB 文本塞进单次
/// Binder 消息，所以这里只传受控引用，不传脚本内容。
final class LoadScriptCommand extends RuntimeCommand {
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
  const CancelRequestCommand({
    required super.runtimeGeneration,
    required this.requestId,
  });

  final String requestId;
}

enum DisposeReason { userDeactivated, sourceSwitched, scriptRemoved, shutdown }

/// `disposeRuntime`：释放确认；超时执行 watchdog。
final class DisposeRuntimeCommand extends RuntimeCommand {
  const DisposeRuntimeCommand({
    required super.runtimeGeneration,
    required this.reason,
  });

  final DisposeReason reason;
}

/// 运行时 -> 宿主的事件。
sealed class RuntimeEvent {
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
  const RuntimeInitializedEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required this.sources,
  });

  final Map<String, Object?> sources;
}

final class RuntimeInitFailedEvent extends RuntimeEvent {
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

  /// Assigned by the host after settlement, never taken from script JSON.
  final int? runtimeGeneration;
}

final class RuntimeResultEvent extends RuntimeEvent {
  const RuntimeResultEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required super.requestId,
    required this.envelope,
  });

  final ResolvedUrlEnvelope envelope;
}

final class RuntimeErrorEvent extends RuntimeEvent {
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
  const RuntimeCrashEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required this.reason,
  });

  final String reason;
}

/// 脱敏日志：不含完整 URL、rawScript、Token、Cookie、密钥或音频。
final class RuntimeLogEvent extends RuntimeEvent {
  const RuntimeLogEvent({
    required super.scriptId,
    required super.runtimeGeneration,
    required this.message,
  });

  final String message;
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
