import 'dart:async';

import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';

export 'package:noramusic/domain/models/request_scope.dart'
    show RequestPriority;

enum RequestBudgetLane { music, media, background }

/// Native Android owns all counters; this facade must not add a second limiter.
abstract interface class PlatformRequestScheduler {
  Future<RequestTicket> acquire({
    required String platform,
    required Uri uri,
    required RequestScope scope,
    RequestPriority priority = RequestPriority.user,
    RequestBudgetLane lane = RequestBudgetLane.music,
  });

  Future<void> coolDown({
    required String platform,
    required Uri uri,
    required Duration duration,
  });
}

abstract interface class RequestTicket {
  Future<void> release();
}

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

/// Capture wall-clock remaining time once, then use monotonic elapsed time.
final class RequestLifetime {
  RequestLifetime(this.scope)
    : deadline = RuntimeDeadline(
        clock: StopwatchMonotonicClock(),
        budget: scope.remaining(DateTime.now()),
      );

  final RequestScope scope;
  final RuntimeDeadline deadline;

  void check() {
    if (scope.isCancelled) throw requestFailure('Cancelled');
    if (deadline.isExpired) throw requestFailure('SourceTimeout');
  }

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
