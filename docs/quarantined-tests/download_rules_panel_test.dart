import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/download_rules_panel.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/remaining_pages.dart';
import 'package:noramusic/features/settings/application/cache_storage.dart';

void main() {
  testWidgets('download page shows rules above tasks on a narrow screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: NoraTheme.light,
          home: const TickerMode(enabled: false, child: DownloadsPage()),
        ),
      ),
    );
    expect(find.text('下载文件名格式'), findsOneWidget);
    expect(find.text('下载标签写入'), findsOneWidget);
    expect(find.text('下载中'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('format preview and toggles save into independent preferences', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = LibraryPersistence();
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: NoraTheme.light,
          home: const Scaffold(
            body: SingleChildScrollView(child: DownloadRulesPanel()),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '%s - %t');
    await tester.pump();
    expect(find.text('预览：周杰伦 - 半岛铁盒（扩展名以实际音频为准）'), findsOneWidget);
    await tester.tap(find.text('保存格式'));
    await tester.pump();
    await store.flush();
    expect(container.read(downloadRulesProvider).rules.namePattern, '%s - %t');
    final cover = find.ancestor(
      of: find.text('封面'),
      matching: find.byType(ToggleRow),
    );
    await tester.ensureVisible(cover);
    await tester.tap(find.descendant(of: cover, matching: find.byType(Switch)));
    await tester.pump();
    await store.flush();
    expect(container.read(downloadRulesProvider).rules.cover, false);
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '%x');
    await tester.pump();
    expect(find.text('文件名格式包含未知变量'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '保存格式'))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('storage page no longer offers download settings', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cacheUsageProvider.overrideWith(
            (ref) => Stream.value(const CacheUsage(0, 1024 * 1024 * 1024)),
          ),
        ],
        child: MaterialApp(
          theme: NoraTheme.light,
          home: const TickerMode(enabled: false, child: StoragePage()),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('存储与缓存'), findsOneWidget);
    expect(find.text('下载文件名格式'), findsNothing);
    expect(find.text('下载标签写入'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
