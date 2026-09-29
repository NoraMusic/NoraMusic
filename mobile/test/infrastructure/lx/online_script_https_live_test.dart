import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/infrastructure/lx/online_script_source.dart';

// Opt-in transport checks only. No credentials or downloaded scripts are saved.
// flutter test --dart-define=RUN_LIVE_SCRIPT_HTTPS=true \
//   test/infrastructure/lx/online_script_https_live_test.dart
void main() {
  const enabled = bool.fromEnvironment('RUN_LIVE_SCRIPT_HTTPS');
  const source = HttpsScriptSource();

  test('custom HTTPS connection downloads a public page over TLS', () async {
    final cancellation = CancellationSignal();
    addTearDown(cancellation.cancel);
    final page = await source.fetch(
      Uri.parse('https://source.shiqianjiang.cn/'),
      cancellation: cancellation,
    );
    expect(utf8.decode(page.bytes).toLowerCase(), contains('<html'));
  }, skip: !enabled);

  test(
    'script endpoint reaches authorization instead of plaintext HTTP 400',
    () async {
      final cancellation = CancellationSignal();
      addTearDown(cancellation.cancel);
      await expectLater(
        source.fetch(
          Uri.parse('https://source.shiqianjiang.cn/api/script/lx'),
          cancellation: cancellation,
        ),
        throwsA(
          isA<SourceException>().having(
            (error) => error.error.kind,
            'server authorization failure',
            AppErrorKind.auth,
          ),
        ),
      );
    },
    skip: !enabled,
  );
}
