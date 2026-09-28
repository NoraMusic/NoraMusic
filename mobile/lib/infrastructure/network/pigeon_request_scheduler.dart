import 'dart:async';

import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/gen/request_budget_api.dart';
import 'package:uuid/uuid.dart';

final class PigeonRequestScheduler implements PlatformRequestScheduler {
  PigeonRequestScheduler({RequestBudgetApi? api})
    : _api = api ?? RequestBudgetApi();
  final RequestBudgetApi _api;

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
      // Cancels both queued admission and an admission racing this timeout.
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

final class _PigeonTicket implements RequestTicket {
  _PigeonTicket(this.api, this.id);
  final RequestBudgetApi api;
  final String id;
  Future<void>? _released;

  @override
  Future<void> release() => _released ??= api.release(id);
}
