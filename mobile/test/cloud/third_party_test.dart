import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/third_party_repository.dart';

import 'test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('AI rejects oversized unterminated SSE lines before parsing', () async {
    final dio = isolatedDio();
    dio.httpClientAdapter = FakeAdapter(
      (_) => ResponseBody.fromString('data: ${'x' * (1024 * 1024)}', 200),
    );
    final repo = ThirdPartyRepository(MemorySecrets(), ai: dio);
    addTearDown(repo.dispose);
    final call = ServiceCall();
    addTearDown(call.finish);
    await expectLater(
      repo
          .chat(
            [],
            call,
            testConfig: ThirdPartyConfig(
              base: serviceBase('https://ai.example.invalid/v1'),
              key: 'fixture',
              model: 'fixture',
            ),
          )
          .drain<void>(),
      throwsA(
        isA<ServiceFailure>().having(
          (e) => e.code,
          'code',
          'RESPONSE_TOO_LARGE',
        ),
      ),
    );
  });
  test('AI streams without cloud, preserves third-party prefix and omits cloud auth', () async {
    final dio = isolatedDio();
    dio.httpClientAdapter = FakeAdapter((r) {
      expect(r.uri.path, '/provider/v1/chat/completions');
      expect(r.headers['Authorization'], 'Bearer fixture-ai');
      return ResponseBody.fromString(
        'data: {"choices":[{"delta":{"content":"Hello"}}]}\n\n'
        'data: {"choices":[{"delta":{"content":" world"}}]}\n\n'
        'data: [DONE]\n\n',
        200,
        headers: {
          'content-type': ['text/event-stream'],
        },
      );
    });
    final repo = ThirdPartyRepository(MemorySecrets(), ai: dio);
    addTearDown(repo.dispose);
    await repo.save(
      'ai',
      ThirdPartyConfig(
        base: serviceBase('https://ai.example.invalid/provider/v1'),
        key: 'fixture-ai',
        model: 'fixture',
      ),
    );
    final call = ServiceCall();
    addTearDown(call.finish);
    expect(
      await repo.chat([
        {'role': 'user', 'content': 'Hi'},
      ], call).join(),
      'Hello world',
    );
  });
  test(
    'recognition consent blocks upload; actual successful null is no-match',
    () async {
      var requests = 0;
      final dio = isolatedDio();
      dio.httpClientAdapter = FakeAdapter((r) {
        requests++;
        expect(r.headers.containsKey('Authorization'), isFalse);
        return ResponseBody.fromString(
          jsonEncode({'status': 'success', 'result': null}),
          200,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });
      final repo = ThirdPartyRepository(MemorySecrets(), recognition: dio);
      addTearDown(repo.dispose);
      final call = ServiceCall();
      addTearDown(call.finish);
      final bytes = Uint8List.fromList([1, 2, 3]);
      await repo.save(
        'recognition',
        ThirdPartyConfig(
          base: serviceBase('https://audd.example.invalid/'),
          key: 'fixture',
        ),
      );
      await expectLater(
        repo.recognize(bytes, call),
        throwsA(isA<ServiceFailure>()),
      );
      expect(requests, 0);
      await repo.save(
        'recognition',
        ThirdPartyConfig(
          base: serviceBase('https://audd.example.invalid/'),
          key: 'fixture',
          consent: true,
        ),
      );
      expect(await repo.recognize(bytes, call), isNull);
      expect(requests, 1);
    },
  );
}
