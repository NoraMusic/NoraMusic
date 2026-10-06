import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';

void main() {
  test('persists platform exception details as an error diagnostic', () {
    final service = SourceDiagnosticsService(
      now: () => DateTime.utc(2026, 10, 6, 12),
    );
    final error = PlatformException(
      code: 'TAG_WRITE_FAILED',
      message: 'Tag write failed',
      details: {
        'exceptionType': 'java.io.IOException',
        'exceptionMessage': 'fixture failure',
        'stackTrace': 'DownloadTagPlugin.kt:100',
      },
    );

    service.recordException(
      '下载标签',
      '歌曲标签写入失败',
      error,
      stackTrace: StackTrace.fromString('download_metadata.dart:704'),
      details: '歌曲：kw:654042277',
    );

    final entries = service.select(errorsOnly: true);
    expect(entries, hasLength(1));
    expect(entries.single.stage, '下载标签');
    expect(entries.single.message, '歌曲标签写入失败');
    expect(entries.single.text, contains('TAG_WRITE_FAILED'));
    expect(entries.single.text, contains('java.io.IOException'));
    expect(entries.single.text, contains('DownloadTagPlugin.kt:100'));
    expect(
      service.export(errorsOnly: true),
      contains('download_metadata.dart:704'),
    );
  });
}
