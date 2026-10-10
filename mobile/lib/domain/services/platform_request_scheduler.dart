import 'dart:async';

import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';

export 'package:noramusic/domain/models/request_scope.dart'
    show RequestPriority;

/// 请求预算通道：音频解析、媒体资源与后台任务各自独立的限流通道。
enum RequestBudgetLane { music, media, background }

/// 平台请求调度门面。真正的计数器与限流由原生 Android 持有，此门面不得叠加第二套限流。
abstract interface class PlatformRequestScheduler {
  /// 为一次平台请求获取令牌（配额），携带平台、目标 URI、作用域、优先级与通道。
  Future<RequestTicket> acquire({
    required String platform,
    required Uri uri,
    required RequestScope scope,
    RequestPriority priority = RequestPriority.user,
    RequestBudgetLane lane = RequestBudgetLane.music,
  });

  /// 对指定平台的 URI 施加一段冷却时间，抑制过快重试。
  Future<void> coolDown({
    required String platform,
    required Uri uri,
    required Duration duration,
  });
}

/// 已获取的请求配额令牌，使用完毕须显式释放。
abstract interface class RequestTicket {
  /// 释放本次请求占用的配额。
  Future<void> release();
}

/// 按错误码构造对应的 [CatalogException]，映射用户可读消息、错误大类与是否可重试。
CatalogException requestFailure(String code) => CatalogException(
  AppError(
    code: code,
    message: switch (code) {
      'Cancelled' => '请求已取消',
      'RateLimited' => '请求过于频繁，请稍后重试',
      'SourceTimeout' => '请求超时，请重试',
      'AccessRestricted' => '平台限制了目录请求，请稍后重试',
      'CatalogUnavailable' => '目录服务暂不可用，请检查网络后重试',
      'CatalogSchemaChanged' => '平台返回的数据格式已变化，请稍后重试',
      'PaginationStalled' => '歌单分页未完成，请重试',
      _ => '目录请求未完成',
    },
    kind: switch (code) {
      'SourceTimeout' => AppErrorKind.timeout,
      'AccessRestricted' => AppErrorKind.permission,
      'CatalogSchemaChanged' || 'PaginationStalled' => AppErrorKind.validation,
      _ => AppErrorKind.network,
    },
    retryable: {
      'SourceTimeout',
      'RateLimited',
      'CatalogUnavailable',
    }.contains(code),
  ),
);

/// 请求生命周期守卫：构造时一次性读取挂钟剩余预算，之后用单调时钟计时。
final class RequestLifetime {
  /// 依据 [scope] 的剩余时间建立单调截止预算。
  RequestLifetime(this.scope)
    : deadline = RuntimeDeadline(
        clock: StopwatchMonotonicClock(),
        budget: scope.remaining(DateTime.now()),
      );

  final RequestScope scope;
  final RuntimeDeadline deadline;

  /// 检查请求是否已被取消或超时，若是分别抛出取消/超时失败。
  void check() {
    if (scope.isCancelled) throw requestFailure('Cancelled');
    if (deadline.isExpired) throw requestFailure('SourceTimeout');
  }

  /// 在预算与取消信号约束下等待 [work] 完成；超时或取消时抛出结构化失败，
  /// 无论结果如何都清理计时器。
  Future<T> wait<T>(Future<T> work) async {
    check();
    final expired = Completer<T>();
    final timer = Timer(
      deadline.remaining,
      () => expired.completeError(requestFailure('SourceTimeout')),
    );
    try {
      final value = await Future.any<T>([
        work,
        expired.future,
        scope.cancellation.whenCancelled.then<T>(
          (_) => throw requestFailure('Cancelled'),
        ),
      ]);
      check();
      return value;
    } finally {
      timer.cancel();
    }
  }
}
