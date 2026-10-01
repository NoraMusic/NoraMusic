import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_state.dart';
import 'package:noramusic/features/sources/presentation/source_diagnostics_page.dart';

void main() {
  testWidgets(
    'source-specific view copies an existing error without new logs',
    (tester) async {
      final service = SourceDiagnosticsService();
      addTearDown(service.dispose);
      final record = SourceRecord(
        id: SourceScriptId('00000000-0000-4000-8000-000000000001'),
        displayName: 'Test source',
        scriptVersion: '1.0',
        scriptSha256: 'a' * 64,
        scriptFileName: 'sources/test.js',
        importType: SourceImportType.localFile,
        importedAt: DateTime.utc(2026),
        error: const AppError(
          code: 'SourceTimeout',
          message: 'Handshake timeout',
          kind: AppErrorKind.timeout,
          retryable: true,
          cause: 'key=secret123',
        ),
      );
      String? copied;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourceDiagnosticsProvider.overrideWithValue(service),
            sourceManagerProvider.overrideWithBuild(
              (_, _) => const SourceManagerState(),
            ),
            sourceDiagnosticsCopyProvider.overrideWithValue(
              (text) async => copied = text,
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: SourceDiagnosticsPage(record: record)),
          ),
        ),
      );
      expect(find.textContaining('Handshake timeout'), findsOneWidget);
      await tester.tap(find.byTooltip('复制脱敏日志'));
      await tester.pumpAndSettle();
      expect(copied, contains('Handshake timeout'));
      expect(copied, isNot(contains('secret123')));
      service.record(
        '解析',
        'another source',
        scriptId: '00000000-0000-4000-8000-000000000002',
      );
      service.record('解析', 'this source', scriptId: record.id.value);
      await tester.pumpAndSettle();
      expect(find.text('another source'), findsNothing);
      expect(find.text('this source'), findsOneWidget);
      await tester.tap(find.byTooltip('清空日志'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空'));
      await tester.pumpAndSettle();
      expect(service.entries.single.message, 'another source');
    },
  );

  for (final size in [const Size(320, 640), const Size(1024, 768)]) {
    testWidgets('logs refresh, filter, expand, copy and clear at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = SourceDiagnosticsService();
      addTearDown(service.dispose);
      String? copied;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sourceDiagnosticsProvider.overrideWithValue(service),
            sourceDiagnosticsCopyProvider.overrideWithValue(
              (text) async => copied = text,
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SourceDiagnosticsPage()),
          ),
        ),
      );
      expect(find.text('暂无诊断记录'), findsOneWidget);
      service.record('握手', '激活成功');
      service.record(
        '下载',
        '下载失败',
        error: const AppError(
          code: 'SourceImportRejected',
          message: 'HTTP 401',
          kind: AppErrorKind.auth,
          retryable: false,
          cause: 'https://example.org?key=secret123',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('激活成功'), findsOneWidget);
      expect(find.text('下载失败'), findsOneWidget);
      await tester.tap(find.text('错误'));
      await tester.pumpAndSettle();
      expect(find.text('激活成功'), findsNothing);
      await tester.tap(find.text('下载失败'));
      await tester.pumpAndSettle();
      expect(find.textContaining('HTTP 401'), findsOneWidget);
      expect(find.textContaining('secret123'), findsNothing);
      await tester.tap(find.byTooltip('复制脱敏日志'));
      await tester.pumpAndSettle();
      expect(copied, contains('HTTP 401'));
      expect(copied, isNot(contains('激活成功')));
      expect(copied, isNot(contains('secret123')));
      await tester.tap(find.byTooltip('清空日志'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空'));
      await tester.pumpAndSettle();
      expect(find.text('暂无错误日志'), findsOneWidget);
      expect(service.entries, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
