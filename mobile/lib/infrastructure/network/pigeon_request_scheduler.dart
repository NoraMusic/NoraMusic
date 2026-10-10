import 'dart:async';

import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/gen/request_budget_api.dart';
import 'package:uuid/uuid.dart';

/// [PlatformRequestScheduler] 的 Pigeon 实现：准入、冷却与释放全部委托
/// 给 Android 原生的请求预算引擎，Dart 侧只负责超时和取消的回滚。
final class PigeonRequestScheduler implements PlatformRequestScheduler {
  PigeonRequestScheduler({RequestBudgetApi? api})
    : _api = api ?? RequestBudgetApi();
  final RequestBudgetApi _api;

  /// 申请请求预算票据；等待期间超时或被取消时，必须回滚原生的在途登记。
  @override
  Future<RequestTicket> acquire({
    required String platform,
    required Uri uri,
    required RequestScope scope,
    RequestPriority priority = RequestPriority.user,
    RequestBudgetLane lane = RequestBudgetLane.music,
  }) async {
    final lifetime = RequestLifetime(scope)..check();
    final id = const Uuid().v4();
    final pending = _api.acquire(
      BudgetRequest(
        id: id,
        platform: platform,
        host: uri.host.toLowerCase(),
        priority: priority.index,
        lane: lane.index,
        remainingMs: lifetime.deadline.remainingBudgetMs,
      ),
    );
    try {
      final result = await lifetime.wait(pending);
      if (result.errorCode != null) throw requestFailure(result.errorCode!);
      final ticket = result.ticket;
      if (ticket == null) throw requestFailure('InvalidBudgetReply');
      return _PigeonTicket(_api, ticket);
    } catch (_) {
      // 既撤销仍在排队的准入，也撤销与本次超时竞态、恰好已发放的准入。
      unawaited(
        pending.then<void>((result) async {
          if (result.ticket != null) await _api.release(result.ticket!);
        }, onError: (Object _, StackTrace _) {}),
      );
      await _api.cancel(id);
      rethrow;
    }
  }

  @override
  Future<void> coolDown({
    required String platform,
    required Uri uri,
    required Duration duration,
  }) =>
      _api.coolDown(platform, uri.host.toLowerCase(), duration.inMilliseconds);
}

/// 原生预算票据的 Dart 句柄；释放操作幂等。
final class _PigeonTicket implements RequestTicket {
  _PigeonTicket(this.api, this.id);
  final RequestBudgetApi api;
  final String id;
  /// 缓存 release Future，防止重复调用向原生发送两次释放。
  Future<void>? _released;

  @override
  Future<void> release() => _released ??= api.release(id);
}
