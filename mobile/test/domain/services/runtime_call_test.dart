import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';

void main() {
  testWidgets(
    'runtime call stops waiting at its deadline and ignores late errors',
    (tester) async {
      final call = RuntimeCall(clock: ManualMonotonicClock());
      final reply = Completer<void>();
      final pending = expectLater(
        call.wait(reply.future),
        throwsA(
          isA<SourceException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.sourceTimeout,
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 20));
      await pending;
      reply.completeError(StateError('late failure'));
      call.cancellation.cancel();
      await tester.pump();
    },
  );

  test('already cancelled calls reject without waiting', () async {
    final cancellation = CancellationSignal()..cancel();
    final call = RuntimeCall(
      clock: ManualMonotonicClock(),
      cancellation: cancellation,
    );
    await expectLater(
      call.wait(Completer<void>().future),
      throwsA(
        isA<SourceException>().having((e) => e.error.code, 'code', 'Cancelled'),
      ),
    );
  });
}
