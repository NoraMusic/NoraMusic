import 'dart:async';

import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

/// Dart-side request admission for iOS, where all catalog I/O is in one isolate.
final class LocalRequestScheduler implements PlatformRequestScheduler {
  LocalRequestScheduler({int maxConcurrent = 6})
    : _maxConcurrent = maxConcurrent {
    if (maxConcurrent < 1) throw ArgumentError.value(maxConcurrent);
  }

  final int _maxConcurrent;
  final _clock = Stopwatch()..start();
  final _cooldowns = <String, Duration>{};
  final _pending = <_PendingRequest>[];
  Timer? _wake;
  int _nextOrder = 0;
  int _active = 0;
  bool _closed = false;

  @override
  Future<RequestTicket> acquire({
    required String platform,
    required Uri uri,
    required RequestScope scope,
    RequestPriority priority = RequestPriority.user,
    RequestBudgetLane lane = RequestBudgetLane.music,
  }) async {
    if (_closed) throw requestFailure('Cancelled');
    final request = _PendingRequest(
      keys: _keys(platform, uri),
      lifetime: RequestLifetime(scope),
      priority: priority,
      order: _nextOrder++,
    );
    request.lifetime.check();
    final waiting = request.lifetime.wait(request.result.future);
    _pending.add(request);
    _drain();
    try {
      return await waiting;
    } catch (_) {
      final ticket = request.ticket;
      if (ticket != null) await ticket.release();
      rethrow;
    } finally {
      if (_pending.remove(request)) _drain();
    }
  }

  @override
  Future<void> coolDown({
    required String platform,
    required Uri uri,
    required Duration duration,
  }) async {
    if (_closed || duration <= Duration.zero) return;
    final until = _clock.elapsed + duration;
    for (final key in _keys(platform, uri)) {
      if (until > (_cooldowns[key] ?? Duration.zero)) _cooldowns[key] = until;
    }
    _drain();
  }

  void _drain() {
    _wake?.cancel();
    if (_closed) return;
    final now = _clock.elapsed;
    _cooldowns.removeWhere((_, until) => until <= now);
    Duration? nextWake;
    final ordered = [..._pending]
      ..sort((a, b) {
        final priority = a.priority.index.compareTo(b.priority.index);
        return priority == 0 ? a.order.compareTo(b.order) : priority;
      });
    for (final request in ordered) {
      try {
        request.lifetime.check();
        final until = request.keys
            .map((key) => _cooldowns[key] ?? now)
            .reduce((a, b) => a > b ? a : b);
        final wait = until - now;
        if (wait >= request.lifetime.deadline.remaining) {
          throw requestFailure('RateLimited');
        }
        if (wait > Duration.zero) {
          if (nextWake == null || wait < nextWake) nextWake = wait;
          continue;
        }
        if (_active == _maxConcurrent) continue;
        _active++;
        _pending.remove(request);
        final ticket = _LocalTicket(() {
          _active--;
          _drain();
        });
        request.ticket = ticket;
        request.result.complete(ticket);
      } catch (error, stack) {
        _pending.remove(request);
        request.result.completeError(error, stack);
      }
    }
    if (nextWake != null) _wake = Timer(nextWake, _drain);
  }

  List<String> _keys(String platform, Uri uri) => [
    'platform:$platform',
    'host:${uri.host.toLowerCase()}',
  ];

  void close() {
    _closed = true;
    _wake?.cancel();
    for (final request in _pending) {
      request.result.completeError(requestFailure('Cancelled'));
    }
    _pending.clear();
  }
}

final class _PendingRequest {
  _PendingRequest({
    required this.keys,
    required this.lifetime,
    required this.priority,
    required this.order,
  });

  final List<String> keys;
  final RequestLifetime lifetime;
  final RequestPriority priority;
  final int order;
  final result = Completer<RequestTicket>();
  _LocalTicket? ticket;
}

final class _LocalTicket implements RequestTicket {
  _LocalTicket(this._release);

  final void Function() _release;
  bool _released = false;

  @override
  Future<void> release() async {
    if (_released) return;
    _released = true;
    _release();
  }
}
