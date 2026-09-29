import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/designsystem/ambient_blobs.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/services/theme_file_source.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/application/about_controller.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/settings/presentation/theme_about_pages.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/theme_registry.dart';
import 'package:noramusic/theme/theme_repository.dart';

/// 写盘时抛错的 store,用于验证「保存失败不丢用户选择 + 可重试」。
class FailingStore extends CloudStore {
  FailingStore() : super(NativeDatabase.memory());
  bool fail = false;
  @override
  Future<void> put(String bucket, String id, Map<String, dynamic> value) async {
    if (fail) throw StateError('fixture failure');
    await super.put(bucket, id, value);
  }
}

/// 假的主题文件来源。`ThemeFileSource` 的**领域**接口不碰平台通道,
/// 所以这里不需要 mock method channel —— 这正是当初把选文件拆成
/// 接口而不是直接调 file_picker 的收益。
class FakeThemeFileSource implements ThemeFileSource {
  FakeThemeFileSource(this.file);

  /// null 表示用户在系统选择器里点了取消。
  PickedThemeFile? file;

  /// 抛错路径(文件读不动 / 超限)。
  Object? throwOnPick;

  int pickCount = 0;

  @override
  Future<PickedThemeFile?> pick() async {
    pickCount += 1;
    final error = throwOnPick;
    if (error != null) throw error;
    return file;
  }
}

/// 一份最小但合法的主题包。只给 colors 里的两项 —— 其余字段按
/// `NoraThemeTokens.fromJson` 的规则回退到默认主题,这正是主题包
/// 「渐进覆盖」的语义。
String bundleJson({
  String id = 'ocean',
  String name = 'Ocean',
  String accent = '#0EA5E9',
}) => jsonEncode({
  'schemaVersion': 1,
  'id': id,
  'name': name,
  'brightness': 'light',
  'description': 'fixture',
  'colors': {'accent': accent, 'canvas': '#F5F9FC'},
});

PickedThemeFile bundleFile(String json, {String fileName = 'ocean.noratheme'}) =>
    PickedThemeFile(fileName: fileName, bytes: Uint8List.fromList(utf8.encode(json)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final entry in {
      'Roboto': 'NORA_TEST_FONT',
      'MaterialIcons': 'NORA_TEST_ICON_FONT',
    }.entries) {
      final path = Platform.environment[entry.value];
      if (path == null) continue;
      final loader = FontLoader(entry.key)
        ..addFont(
          File(path).readAsBytes().then((bytes) => bytes.buffer.asByteData()),
        );
      await loader.load();
    }
  });

  test('installed and active themes rehydrate across a restart', () async {
    final store = CloudStore(NativeDatabase.memory());
    var persistence = LibraryPersistence(store);
    await persistence.initialize();
    var container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );

    await container.read(themeControllerProvider.notifier).install(
      bundleJson(id: 'ocean'),
    );
    await container.read(themeControllerProvider.notifier).install(
      bundleJson(id: 'forest', name: 'Forest', accent: '#16A34A'),
    );
    await container.read(themeControllerProvider.notifier).activate('forest');
    await persistence.flush();
    container.dispose();

    // 冷启动:同一个 store,新的 container。
    persistence = LibraryPersistence(store);
    await persistence.initialize();
    container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );

    final state = container.read(themeControllerProvider);
    expect(state.active.id, 'forest');
    expect(state.active.name, 'Forest');
    // 已安装的是用户装的那两套;内置主题不经由这条列表。
    expect(state.installed.map((t) => t.id), ['ocean', 'forest']);
    // 主题商店列表是内置在前、已安装在后。
    expect(
      container.read(themeCatalogProvider).map((t) => t.id),
      ['nora-light', 'ocean', 'forest'],
    );
    expect(state.isDefault, isFalse);

    // 卸载当前激活的主题 → 回退到内置默认。
    await container.read(themeControllerProvider.notifier).uninstall('forest');
    expect(container.read(themeControllerProvider).active.id, 'nora-light');
    expect(container.read(themeControllerProvider).installed.map((t) => t.id), [
      'ocean',
    ]);

    container.dispose();
    await store.close();
  });

  test('concurrent installs keep every theme', () async {
    final persistence = LibraryPersistence();
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );

    // 两个安装并发发起。旧实现里后写的列表会覆盖先写的,导致丢主题;
    // 现在每次安装都基于 state.installed 重算,所以两套都要在。
    await Future.wait([
      container.read(themeControllerProvider.notifier).install(
        bundleJson(id: 'ocean'),
      ),
      container.read(themeControllerProvider.notifier).install(
        bundleJson(id: 'forest', name: 'Forest'),
      ),
    ]);

    expect(
      container.read(themeControllerProvider).installed.map((t) => t.id).toSet(),
      {'ocean', 'forest'},
    );

    container.dispose();
  });

  test('rejects malformed bundles without changing the active theme', () async {
    final persistence = LibraryPersistence();
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    final controller = container.read(themeControllerProvider.notifier);

    // 缺 schemaVersion。
    await expectLater(
      controller.install(jsonEncode({'id': 'x', 'name': 'X'})),
      throwsA(isA<Exception>()),
    );
    // 不支持的版本。
    await expectLater(
      controller.install(
        jsonEncode({'schemaVersion': 99, 'id': 'x', 'name': 'X'}),
      ),
      throwsA(isA<Exception>()),
    );
    // 冒充内置 id —— 否则可以顶掉默认外观。
    await expectLater(
      controller.install(bundleJson(id: 'nora-light')),
      throwsA(isA<Exception>()),
    );
    // 深色包:本期只支持浅色,拒绝而不是静默降级。
    await expectLater(
      controller.install(
        jsonEncode({
          'schemaVersion': 1,
          'id': 'darky',
          'name': 'Darky',
          'brightness': 'dark',
          'colors': {'accent': '#000000'},
        }),
      ),
      throwsA(isA<Exception>()),
    );
    // 不是 JSON。
    await expectLater(
      controller.install('not json at all'),
      throwsA(isA<Exception>()),
    );

    // 六次失败之后:一套没装、外观没变、列表为空。
    expect(container.read(themeControllerProvider).installed, isEmpty);
    expect(container.read(themeControllerProvider).active.id, 'nora-light');
    container.dispose();
  });

  test('save failure retains choice and retry persists it', () async {
    final store = FailingStore();
    final persistence = LibraryPersistence(store);
    await persistence.initialize();
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    final controller = container.read(themeControllerProvider.notifier);

    // 先正常装进来,再让 store 开始失败。
    await controller.install(bundleJson(id: 'ocean'));
    store.fail = true;
    await controller.activate('ocean');

    // 写盘失败:外观已经切过去了(用户看到的即时反馈不该被回滚),
    // 但错误必须上报,否则用户以为存住了。
    expect(persistence.error.value, isNotNull);
    expect(container.read(themeControllerProvider).active.id, 'ocean');
    expect(container.read(themeControllerProvider).error, isNotNull);

    store.fail = false;
    await persistence.retry();
    expect(persistence.error.value, isNull);

    final row = await store.get(LibraryPersistence.bucket, 'app-theme');
    expect((row!['value'] as Map)['id'], 'ocean');

    container.dispose();
    await store.close();
  });

  test('corrupt saved records recover to defaults', () async {
    final persistence = LibraryPersistence();
    // id 不是字符串 / bundle 不是对象 / 已安装列表混入坏条目。
    await persistence.write('app-theme', {'id': 123});
    await persistence.write('app-theme-installed', {
      'items': [
        {'id': 'good', 'source': 'local', 'bundle': {'colors': {'accent': '#123456'}}},
        'not-a-map',
        {'id': 'no-bundle', 'source': 'local'},
        {'id': '', 'source': 'local', 'bundle': {}},
      ],
    });
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );

    final state = container.read(themeControllerProvider);
    // 激活记录坏了 → 回到内置默认,而不是崩在启动路径上。
    expect(state.active.id, 'nora-light');
    // 坏条目被跳过,好条目保留。
    expect(state.installed.map((t) => t.id), ['good']);
    container.dispose();
    persistence.dispose();
  });

  test('active theme survives even if the installed list is lost', () async {
    final persistence = LibraryPersistence();
    // 只有激活记录、没有已安装列表 —— 主题包自带 bundle,所以仍能恢复。
    await persistence.write('app-theme', {
      'id': 'ocean',
      'bundle': jsonDecode(bundleJson(id: 'ocean')),
    });
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );

    final state = container.read(themeControllerProvider);
    expect(state.active.id, 'ocean');
    expect(state.active.name, 'Ocean');
    container.dispose();
    persistence.dispose();
  });

  test('default theme is the first builtin and cannot be uninstalled', () async {
    final persistence = LibraryPersistence();
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    final controller = container.read(themeControllerProvider.notifier);

    expect(ThemeRegistry.defaultId, ThemeRegistry.builtin.first.id);
    expect(container.read(themeControllerProvider).isDefault, isTrue);
    // 「恢复默认外观」在已经是默认时是个 no-op,但不应报错。
    await controller.resetToDefault();
    expect(container.read(themeControllerProvider).isDefault, isTrue);

    await controller.uninstall(ThemeRegistry.defaultId);
    expect(container.read(themeControllerProvider).error, contains('内置'));

    container.dispose();
  });

  for (final about in [false, true]) {
    testWidgets(
      'settings page about=$about fits enlarged compact screen',
      (tester) async {
        tester.view.physicalSize = const Size(360, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final persistence = LibraryPersistence();
        await persistence.write('theme-effects', {'ambient': false});
        final container = ProviderContainer(
          overrides: [
            libraryPersistenceProvider.overrideWithValue(persistence),
            appVersionProvider.overrideWith(
              (_) async => const AppVersionInfo('1.2.3', '42'),
            ),
          ],
        );
        addTearDown(container.dispose);
        final key = GlobalKey();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: NoraTheme.light,
              // 用 builder 包一层 MediaQuery,而不是替换整个 MediaQueryData ——
              // 后者 size/padding 全为零,布局会塌成 0×0,什么也量不到。
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.4)),
                child: child!,
              ),
              home: RepaintBoundary(
                key: key,
                child: about
                    ? const AboutPage()
                    : const ThemeSettingsPage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (about) {
          expect(find.text('v1.2.3 · 构建 42'), findsOneWidget);
        } else {
          // 当前主题卡片报出内置主题的名字。
          expect(find.text('Nora Light'), findsOneWidget);
          expect(find.text('还没有安装第三方主题。内置主题已包含在内，无需安装。'),
              findsOneWidget);
          // 在线商店是占位说明,不是点了没反应的按钮。
          expect(find.textContaining('在线主题商店尚未开放'), findsOneWidget);
          // 已经是默认主题 → 「恢复默认外观」应为禁用态。
          final restore = tester.widget<NoraSecondaryButton>(
            find.widgetWithText(NoraSecondaryButton, '恢复默认外观'),
          );
          expect(restore.onPressed, isNull);
        }
        final output = Platform.environment['NORA_VISUAL_OUTPUT'];
        if (output != null) {
          await tester.runAsync(() async {
            final image =
                await (key.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory(output).create(recursive: true);
            await File(
              '$output/${about ? 'about' : 'theme-store'}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('theme store installs, activates and uninstalls a local bundle', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final persistence = LibraryPersistence();
    await persistence.write('theme-effects', {'ambient': false});
    final source = FakeThemeFileSource(bundleFile(bundleJson()));
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        themeFileSourceProvider.overrideWithValue(source),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NoraTheme.light, home: const ThemeSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 安装。
    await tester.tap(find.text('从文件安装'));
    await tester.pumpAndSettle();
    expect(source.pickCount, 1);
    expect(container.read(themeControllerProvider).installed, hasLength(1));
    expect(find.text('Ocean'), findsOneWidget);
    // 安装**不**自动激活 —— 用户先看到它,再决定用不用。
    expect(container.read(themeControllerProvider).active.id, 'nora-light');

    // 激活。
    await tester.tap(find.text('Ocean'));
    await tester.pumpAndSettle();
    expect(container.read(themeControllerProvider).active.id, 'ocean');
    expect(find.text('使用中'), findsOneWidget);
    // 离开默认主题后,「恢复默认外观」应当可用。
    final restore = tester.widget<NoraSecondaryButton>(
      find.widgetWithText(NoraSecondaryButton, '恢复默认外观'),
    );
    expect(restore.onPressed, isNotNull);

    // 卸载 → 二次确认 → 回到默认外观。
    await tester.tap(find.byTooltip('卸载'));
    await tester.pumpAndSettle();
    expect(find.textContaining('卸载「Ocean」'), findsOneWidget);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(container.read(themeControllerProvider).installed, isEmpty);
    expect(container.read(themeControllerProvider).active.id, 'nora-light');
    expect(find.text('Ocean'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('cancelling the file picker is not an error', (tester) async {
    final persistence = LibraryPersistence();
    await persistence.write('theme-effects', {'ambient': false});
    // pick() 返回 null = 用户在系统选择器里点了取消。
    final source = FakeThemeFileSource(null);
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        themeFileSourceProvider.overrideWithValue(source),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NoraTheme.light, home: const ThemeSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('从文件安装'));
    await tester.pumpAndSettle();

    expect(source.pickCount, 1);
    // 取消不弹错误条,也不算安装成功。
    // 注意:页面上本来就有一条 info 提示条(在线商店占位),所以不能断言
    // 「没有 NoticeBar」,要断言「没有 warn 那种」—— 安装失败走的是 warn。
    expect(find.byType(SnackBar), findsNothing);
    expect(
      tester
          .widgetList<NoticeBar>(find.byType(NoticeBar))
          .where((n) => n.kind == NoticeBarKind.warn),
      isEmpty,
    );
    expect(container.read(themeControllerProvider).installed, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a malformed bundle surfaces a readable reason and installs nothing', (
    tester,
  ) async {
    final persistence = LibraryPersistence();
    await persistence.write('theme-effects', {'ambient': false});
    final source = FakeThemeFileSource(
      bundleFile('{"schemaVersion": 1, "name": "No Id"}'),
    );
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        themeFileSourceProvider.overrideWithValue(source),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NoraTheme.light, home: const ThemeSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('从文件安装'));
    await tester.pumpAndSettle();

    // 校验失败 = 一条可读原因 + 什么都没装,当前外观不变。
    expect(find.textContaining('主题包缺少 id'), findsOneWidget);
    expect(container.read(themeControllerProvider).installed, isEmpty);
    expect(container.read(themeControllerProvider).active.id, 'nora-light');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('ambient effects toggle drives the page backdrop', (tester) async {
    final persistence = LibraryPersistence();
    await persistence.write('theme-effects', {'ambient': false});
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NoraTheme.light, home: const ThemeSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AmbientBlobs), findsNothing);

    // ToggleRow 的标题文字不可点,只有 Switch 响应 —— 必须点 Switch 本身。
    // 默认 800×600 测试窗口下它在折叠线以下,先滚进视野。
    // 现在有两个开关（背景光效使用ToggleRow + 磨玻璃效果使用SwitchListTile）
    final ambientToggle = find.ancestor(
      of: find.text('背景光效'),
      matching: find.byType(PanelCard),
    );
    await tester.ensureVisible(ambientToggle);
    await tester.pump();
    // ToggleRow 内部使用 Switch
    await tester.tap(find.descendant(
      of: ambientToggle,
      matching: find.byType(Switch),
    ));
    // AmbientBlobs 是无限动画 —— 这里只能 pump,不能 pumpAndSettle。
    await tester.pump();
    expect(find.byType(AmbientBlobs), findsOneWidget);
    expect(container.read(settingsProvider).ambientEffects, isTrue);

    // 关掉,回到可以 settle 的状态。
    await tester.tap(find.descendant(
      of: ambientToggle,
      matching: find.byType(Switch),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(AmbientBlobs), findsNothing);
    expect(container.read(settingsProvider).ambientEffects, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'about retries version and external page failures, opens licenses',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var fail = true;
      final pages = <String>[];
      messenger.setMockMethodCallHandler(AboutRepository.channel, (call) async {
        if (fail) throw PlatformException(code: 'FIXTURE_FAILURE');
        if (call.method == 'appInfo') {
          return {'version': '2.0', 'buildNumber': '10'};
        }
        pages.add((call.arguments as Map)['page'] as String);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(AboutRepository.channel, null),
      );
      final persistence = LibraryPersistence();
      await persistence.write('theme-effects', {'ambient': false});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryPersistenceProvider.overrideWithValue(persistence),
          ],
          child: MaterialApp(theme: NoraTheme.light, home: const AboutPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('版本信息读取失败，重试'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('版本信息读取失败，重试'));
      await tester.pumpAndSettle();
      expect(find.text('v2.0 · 构建 10'), findsOneWidget);
      await tester.tap(find.text('项目地址'));
      await tester.pumpAndSettle();
      expect(pages, ['project']);
      await tester.tap(find.text('意见反馈'));
      await tester.pumpAndSettle();
      expect(pages.last, 'feedback');
      fail = true;
      await tester.tap(find.text('项目地址'));
      await tester.pumpAndSettle();
      expect(find.text('无法打开浏览器，请重试'), findsOneWidget);
      await tester.ensureVisible(find.text('开源依赖许可证'));
      await tester.tap(find.text('开源依赖许可证'));
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
