import 'dart:async';

enum RequestPriority { playback, user, metadata, preload }

final class CancellationSignal {
  final _cancelled = Completer<void>();

  bool get isCancelled => _cancelled.isCompleted;
  Future<void> get whenCancelled => _cancelled.future;

  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }
}

final class RequestScope {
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

  bool get isCancelled => cancellation.isCancelled;
  Duration remaining(DateTime now) {
    final left = deadline.difference(now.toUtc());
    return left.isNegative ? Duration.zero : left;
  }
}
