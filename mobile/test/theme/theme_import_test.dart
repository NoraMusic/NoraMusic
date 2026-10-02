import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/services/theme_link_source.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/theme_about_pages.dart';
import 'package:noramusic/infrastructure/theme/https_theme_link_source.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.root);

  final String root;

  @override
  Future<String> getApplicationDocumentsPath() async => root;

  @override
  Future<String> getTemporaryPath() async => root;
}

Uint8List _themeBytes({String accent = '#225533'}) {
  final manifest = utf8.encode(
    jsonEncode({
      'schemaVersion': 2,
      'id': 'user-theme',
      'name': 'User theme',
      'description': 'Imported fixture',
      'version': '1.0.0',
    }),
  );
  final theme = utf8.encode(
    jsonEncode({
      'schemaVersion': 2,
      'id': 'user-theme',
      'name': 'User theme',
      'colors': {'canvas': '#FAFAFA', 'accent': accent},
    }),
  );
  final archive = Archive()
    ..addFile(ArchiveFile('manifest.json', manifest.length, manifest))
    ..addFile(ArchiveFile('theme.json', theme.length, theme));
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('online link validation only accepts public HTTPS URLs', () {
    expect(
      () => HttpsThemeLinkSource.validateUri(
        Uri.parse('http://example.com/theme.noratheme'),
      ),
      throwsA(isA<ThemeLinkException>()),
    );
    expect(
      () => HttpsThemeLinkSource.validateUri(
        Uri.parse('https://localhost/theme.noratheme'),
      ),
      throwsA(isA<ThemeLinkException>()),
    );
    expect(
      () => HttpsThemeLinkSource.validateUri(
        Uri.parse('https://example.com:8443/theme.noratheme'),
      ),
      throwsA(isA<ThemeLinkException>()),
    );
    expect(
      () => HttpsThemeLinkSource.validateUri(
        Uri.parse('https://example.com/theme.noratheme#part'),
      ),
      throwsA(isA<ThemeLinkException>()),
    );
    expect(
      () => HttpsThemeLinkSource.validateUri(
        Uri.parse('https://example.com/theme.noratheme'),
      ),
      returnsNormally,
    );
  });

  test(
    'ZIP theme package installs, activates, replaces, and restores',
    () async {
      final root = await Directory.systemTemp.createTemp('nora-theme-import-');
      final previous = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TestPaths(root.path);
      final persistence = LibraryPersistence();
      final container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      final keepThemeAlive = container.listen(
        themeControllerProvider,
        (_, _) {},
      );
      addTearDown(() async {
        keepThemeAlive.close();
        container.dispose();
        persistence.dispose();
        PathProviderPlatform.instance = previous;
        await root.delete(recursive: true);
      });

      final controller = container.read(themeControllerProvider.notifier);
      final first = await controller.installPackage(
        _themeBytes(accent: '#225533'),
      );
      expect(first.source, AppThemeSource.local);
      expect(container.read(themeControllerProvider).active.id, 'nora-light');
      expect(container.read(themeControllerProvider).installed, hasLength(1));

      await controller.activate('user-theme');
      expect(container.read(themeControllerProvider).active.id, 'user-theme');

      final second = await controller.installPackage(
        _themeBytes(accent: '#AA3355'),
      );
      expect(second.id, 'user-theme');
      expect(container.read(themeControllerProvider).installed, hasLength(1));
      expect(
        container
            .read(themeControllerProvider)
            .installed
            .single
            .tokens
            .colors
            .accent,
        isNot(first.tokens.colors.accent),
      );

      await controller.uninstall('user-theme');
      expect(container.read(themeControllerProvider).active.id, 'nora-light');
      expect(
        await Directory('${root.path}/themes/user-theme').exists(),
        isFalse,
      );
    },
  );

  testWidgets('theme settings exposes local and online link imports', (
    tester,
  ) async {
    final persistence = LibraryPersistence();
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    addTearDown(() {
      container.dispose();
      persistence.dispose();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const ThemeSettingsPage(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('导入主题'), findsOneWidget);
    expect(find.text('从本地文件导入'), findsOneWidget);
    expect(find.text('从在线链接导入'), findsOneWidget);
    expect(find.text('进入主题商店'), findsOneWidget);

    await tester.tap(find.text('从在线链接导入'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('HTTPS 主题链接'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AlertDialog), findsNothing);
  });
}
