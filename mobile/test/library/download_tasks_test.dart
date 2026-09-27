import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';

import '../support/catalog_test_doubles.dart';
import '../support/download_test_service.dart';

void main() {
  testWidgets('download failure is visible and retry reaches completed state', (
    tester,
  ) async {
    final service = FakeDownloadService()
      ..respond = (_, _, _) async => throw TimeoutException('fixture');
    final container = ProviderContainer(
      overrides: [trackDownloadServiceProvider.overrideWithValue(service)],
    );
    final controller = container.read(libraryProvider.notifier);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NoraTheme.dark, home: const DownloadsPage()),
      ),
    );
    controller.createDownloadTask(fakeTrack());
    await tester.pumpAndSettle();
    expect(find.text('音源解析超时，请重试'), findsOneWidget);
    expect(find.text('正在解析音源'), findsNothing);
    service.respond = (_, _, progress) async {
      progress(50, 100);
      return 'completed.mp3';
    };
    await tester.tap(find.byTooltip('重试下载'));
    await tester.pumpAndSettle();
    expect(find.text('下载完成'), findsOneWidget);
    expect(service.calls, 2);
    expect(controller.downloads.single.path, 'completed.mp3');
    expect(controller.createDownloadTask(fakeTrack()), isFalse);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });

  testWidgets(
    'cancel discards late progress and completion, retry is idempotent',
    (tester) async {
      final pending = Completer<String>();
      late ServiceCall firstCall;
      late void Function(int, int) progress;
      final service = FakeDownloadService()
        ..respond = (_, call, callback) {
          firstCall = call;
          progress = callback;
          return pending.future;
        };
      final container = ProviderContainer(
        overrides: [trackDownloadServiceProvider.overrideWithValue(service)],
      );
      final controller = container.read(libraryProvider.notifier);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NoraTheme.light,
            home: const DownloadsPage(),
          ),
        ),
      );
      controller.createDownloadTask(fakeTrack());
      expect(controller.createDownloadTask(fakeTrack()), isFalse);
      await tester.pump();
      await tester.tap(find.byTooltip('取消下载'));
      await tester.pump();
      expect(firstCall.cancelled, isTrue);
      expect(controller.downloads.single.status, DownloadTaskStatus.cancelled);
      progress(100, 100);
      pending.complete('late.mp3');
      await tester.pumpAndSettle();
      expect(controller.downloads.single.status, DownloadTaskStatus.cancelled);
      expect(find.text('下载完成'), findsNothing);
      service.respond = (_, _, _) async => 'retried.mp3';
      await tester.tap(find.byTooltip('重试下载'));
      await tester.pumpAndSettle();
      expect(controller.downloads.single.path, 'retried.mp3');
      expect(service.calls, 2);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    },
  );
}
