import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/infrastructure/persistence/source_diagnostics_store.dart';

const _id = '00000000-0000-4000-8000-000000000001';

void main() {
  for (final input in [
    'https://example.org/lx?key=secret123',
    'Authorization: Bearer secret123',
    'Cookie: session=secret123; other=value',
    '{"key":"secret123","message":"failed"}',
    "api_key='secret123'",
    'token=secret123',
    '密码不会记录 key: secret123',
    'response: {"token":"secret123"}',
    'rawScript: const password = "secret123";',
    '-----BEGIN PRIVATE KEY----- secret123',
    'file:///data/private/secret123.js',
    '/data/private/secret123.js',
    '密钥：secret123',
    r'https:\/\/example.org\/secret123',
    'log: {"data": "secret123"}',
  ]) {
    test('redacts sensitive input ${input.split(':').first}', () {
      expect(SourceLogRedactor.clean(input), isNot(contains('secret123')));
    });
  }

  test('preserves useful failure information', () {
    expect(
      SourceLogRedactor.clean(ErrorCodes.sourcePlatformUnsupported),
      ErrorCodes.sourcePlatformUnsupported,
    );
    expect(
      SourceLogRedactor.clean('SourceTimeout\nHTTP 401\n平台：kw\n音质：flac'),
      'SourceTimeout\nHTTP 401\n平台：kw\n音质：flac',
    );
  });

  test('saves and exports only sanitized errors and causes', () async {
    Map<String, dynamic>? stored;
    final service = SourceDiagnosticsService(
      save: (value) async => stored = value,
    );
    addTearDown(service.dispose);
    service.record(
      '下载',
      '下载失败',
      error: const AppError(
        code: 'SourceImportRejected',
        message: 'HTTP 401',
        cause: 'https://example.org?key=secret123',
        fieldErrors: {'httpStatus': '401', 'Cookie': 'session=secret123'},
        kind: AppErrorKind.auth,
        retryable: false,
      ),
    );
    await service.flush();
    final text = service.export();
    expect(text, contains('HTTP 401'));
    expect(text, contains('httpStatus: 401'));
    expect(text, contains('可重试：否'));
    expect(text, isNot(contains('secret123')));
    expect(jsonEncode(stored), isNot(contains('secret123')));
  });

  test('bounded history merges startup events and survives restart', () async {
    final dir = await Directory.systemTemp.createTemp(
      'source-diagnostics-test',
    );
    addTearDown(() => dir.delete(recursive: true));
    final store = SourceDiagnosticsStore(directory: dir);
    final now = DateTime.utc(2026, 9, 29);
    final original = SourceDiagnosticsService(
      load: store.load,
      save: store.save,
      now: () => now,
    );
    for (var i = 0; i < 220; i++) {
      original.record('解析', 'result $i', scriptId: _id);
    }
    await original.flush();
    expect(original.entries, hasLength(SourceDiagnosticsService.maxEntries));
    expect(
      utf8.encode(jsonEncode(await store.load())).length,
      lessThanOrEqualTo(SourceDiagnosticsService.maxBytes),
    );
    original.dispose();

    final restored = SourceDiagnosticsService(
      load: store.load,
      save: store.save,
      now: () => now.add(const Duration(seconds: 1)),
    );
    restored.record('启动', 'new session');
    await restored.initialize();
    expect(restored.entries.last.message, 'new session');
    expect(restored.entries, hasLength(SourceDiagnosticsService.maxEntries));
    restored.clear(scriptId: _id);
    await restored.flush();
    restored.dispose();
    final cleared = SourceDiagnosticsService(load: store.load, now: () => now);
    await cleared.initialize();
    expect(cleared.entries.single.message, 'new session');
    cleared.dispose();
  });

  test('clear during restoration does not resurrect old history', () async {
    final old = SourceDiagnosticsService();
    old.record('下载', 'old', scriptId: _id);
    final load = Completer<Map<String, dynamic>?>();
    final service = SourceDiagnosticsService(load: () => load.future);
    final ready = service.initialize();
    service.clear();
    service.record('下载', 'new');
    load.complete({
      'version': 1,
      'entries': old.entries.map((e) => e.toJson()).toList(),
    });
    await ready;
    expect(service.entries.single.message, 'new');
    old.dispose();
    service.dispose();
  });

  test('expiry, damaged rows and oversized messages are bounded', () async {
    final now = DateTime.utc(2026, 9, 29);
    final service = SourceDiagnosticsService(
      now: () => now,
      load: () async => {
        'version': 1,
        'entries': [
          {'bad': true},
          SourceDiagnosticEntry(
            id: '1-1',
            at: now.subtract(const Duration(days: 8)),
            level: SourceLogLevel.info,
            stage: 'old',
            message: 'expired',
          ).toJson(),
        ],
      },
    );
    await service.initialize();
    expect(service.entries, isEmpty);
    for (var i = 0; i < 200; i++) {
      service.record('脚本', '测试内容 ' * 3000, details: '较长诊断明细 ' * 3000);
    }
    expect(service.entries.length, lessThanOrEqualTo(200));
    expect(service.entries.last.message.length, lessThanOrEqualTo(501));
    expect(
      utf8
          .encode(jsonEncode(service.entries.map((e) => e.toJson()).toList()))
          .length,
      lessThan(SourceDiagnosticsService.maxBytes),
    );
    service.dispose();
  });

  test(
    'persistence failure does not interrupt diagnostics or playback',
    () async {
      final service = SourceDiagnosticsService(
        save: (_) async => throw StateError('disk'),
      );
      service.record('播放', 'failure');
      await service.flush();
      expect(service.storageError, isNotNull);
      expect(service.export(), contains('failure'));
      service.dispose();
    },
  );

  test('clear wins over an in-flight write', () async {
    final gate = Completer<void>();
    final writes = <Map<String, dynamic>>[];
    final service = SourceDiagnosticsService(
      save: (value) async {
        writes.add(value);
        if (writes.length == 1) await gate.future;
      },
    );
    service.record('播放', 'old');
    final first = service.flush();
    await Future<void>.delayed(Duration.zero);
    service.clear();
    final clear = service.flush();
    gate.complete();
    await Future.wait([first, clear]);
    expect(writes.last['entries'], isEmpty);
    service.dispose();
  });
}
