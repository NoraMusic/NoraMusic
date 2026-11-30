import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/infrastructure/network/local_request_scheduler.dart';

void main() {
  test(
    'waiting requests release on cancellation and honor playback priority',
    () async {
      final scheduler = LocalRequestScheduler(maxConcurrent: 1);
      addTearDown(scheduler.close);
      final base = Uri.https('music.example.com', '/audio');
      RequestScope scope(String id, [CancellationSignal? signal]) =>
          RequestScope(
            requestId: id,
            generation: 0,
            deadline: DateTime.now().toUtc().add(const Duration(seconds: 5)),
            cancellation: signal ?? CancellationSignal(),
          );
      final active = await scheduler.acquire(
        platform: 'demo',
        uri: base,
        scope: scope('active'),
      );
      final signal = CancellationSignal();
      final cancelled = expectLater(
        scheduler.acquire(
          platform: 'demo',
          uri: base,
          scope: scope('cancelled', signal),
        ),
        throwsA(
          isA<CatalogException>().having(
            (e) => e.error.code,
            'code',
            'Cancelled',
          ),
        ),
      );
      signal.cancel();
      await cancelled;

      final completion = <String>[];
      final later = scheduler
          .acquire(
            platform: 'demo',
            uri: base,
            scope: scope('metadata'),
            priority: RequestPriority.metadata,
          )
          .then((ticket) async {
            completion.add('metadata');
            await ticket.release();
          });
      final first = scheduler
          .acquire(
            platform: 'demo',
            uri: base,
            scope: scope('playback'),
            priority: RequestPriority.playback,
          )
          .then((ticket) async {
            completion.add('playback');
            await ticket.release();
          });
      await active.release();
      await (later, first).wait;
      expect(completion, ['playback', 'metadata']);
    },
  );
}
