import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/infrastructure/lx/online_script_source.dart';

void main() {
  const source = HttpsScriptSource();

  test(
    'rejects HTTP, credentials and URL fragments before networking',
    () async {
      for (final url in [
        'http://example.com/source.js',
        'https://user:pass@example.com/source.js',
        'https://example.com/source.js#fragment',
        'https://localhost/source.js',
        'https://example.com:8443/source.js',
      ]) {
        await expectLater(
          source.fetch(Uri.parse(url), cancellation: CancellationSignal()),
          throwsA(
            isA<SourceException>().having(
              (e) => e.error.code,
              'code',
              ErrorCodes.sourceImportRejected,
            ),
          ),
        );
      }
    },
  );

  test('rejects a private IP address', () async {
    await expectLater(
      source.fetch(
        Uri.parse('https://127.0.0.1/source.js'),
        cancellation: CancellationSignal(),
      ),
      throwsA(isA<SourceException>()),
    );
  });

  test('explains authorization failures from the script server', () {
    final error = HttpsScriptSource.httpErrorForStatus(401);
    expect(error.kind, AppErrorKind.auth);
    expect(error.retryable, isFalse);
    expect(error.message, contains('key/卡密无效或已过期'));
  });

  test('keeps transient HTTP failures retryable', () {
    final error = HttpsScriptSource.httpErrorForStatus(503);
    expect(error.kind, AppErrorKind.network);
    expect(error.retryable, isTrue);
    expect(error.message, contains('HTTP 503'));
  });
}
