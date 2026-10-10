import 'dart:async';

/// 请求优先级：播放 > 用户操作 > 元数据 > 预加载，调度器据此排队。
enum RequestPriority { playback, user, metadata, preload }

/// 可观察的取消信号：请求方据此中断在途的平台调用。
final class CancellationSignal {
  final _cancelled = Completer<void>();

  /// 是否已被取消。
  bool get isCancelled => _cancelled.isCompleted;
  /// 在取消发生时完成的 Future，供 await 等待中断点。
  Future<void> get whenCancelled => _cancelled.future;

  /// 触发取消；重复调用安全无副作用。
  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }
}

/// 单次请求的作用域：请求 ID、代次、截止时间、取消信号、优先级与是否强制刷新，
/// 用于跨重试去重与超时控制。
final class RequestScope {
  /// 创建请求作用域；[requestId] 非空、[generation] 非负且 [deadline] 须为 UTC。
  RequestScope({
    required this.requestId,
    required this.generation,
    required this.deadline,
    required this.cancellation,
    this.forceRefresh = false,
    this.priority = RequestPriority.user,
  }) {
    if (requestId.trim().isEmpty || generation < 0 || !deadline.isUtc) {
      throw FormatException('Invalid request scope');
    }
  }

  final String requestId;
  final int generation;
  final DateTime deadline;
  final CancellationSignal cancellation;
  final bool forceRefresh;
  final RequestPriority priority;

  /// 委托取消信号判断请求是否已取消。
  bool get isCancelled => cancellation.isCancelled;
  /// 计算 [now] 时刻距截止时间的剩余时长；已过期返回零时长。
  Duration remaining(DateTime now) {
    final left = deadline.difference(now.toUtc());
    return left.isNegative ? Duration.zero : left;
  }
}
