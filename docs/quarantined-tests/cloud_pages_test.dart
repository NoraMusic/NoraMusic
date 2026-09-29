import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/data/services/third_party_repository.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/cloud/presentation/cloud_pages.dart';
import 'package:noramusic/features/cloud/presentation/playlist_editor.dart';
import 'package:noramusic/features/cloud/presentation/service_pages.dart';

import '../../mobile/test/cloud/test_support.dart';

void main() {
  late CloudRepository cloud;
  late ThirdPartyRepository third;
  setUp(() async {
    final secrets = MemorySecrets();
    cloud = CloudRepository(CloudStore(NativeDatabase.memory()), secrets);
    third = ThirdPartyRepository(secrets);
    await cloud.ready;
    await cloud.localPlaylists();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('noramusic/system'),
          (call) async => call.method == 'appInfo'
              ? {
                  'version': '0.1.0',
                  'abi': 'arm64-v8a',
                  'sdk': 36,
                  'microphonePermission': false,
                }
              : null,
        );
  });
  tearDown(() {
    cloud.dispose();
    third.dispose();
  });
  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    bool dark = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cloudRepositoryProvider.overrideWithValue(cloud),
          thirdPartyProvider.overrideWithValue(third),
        ],
        child: MaterialApp(
          theme: dark ? NoraTheme.dark : NoraTheme.light,
          home: child,
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
  }

  testWidgets(
    'registration requires visible invitation and unconfigured cloud is not success',
    (tester) async {
      await mount(tester, const CloudPage(section: CloudSection.account));
      await tester.tap(find.text('注册'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '邀请码'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(FilledButton, '注册'));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('action-message'))).data,
        '尚未配置云服务器',
      );
      expect(cloud.loggedIn, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'unconfigured update keeps local version and never claims up-to-date',
    (tester) async {
      await mount(tester, const CloudPage(section: CloudSection.update));
      expect(find.text('当前版本：0.1.0'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.text('检查更新'));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('action-message'))).data,
        '尚未配置云服务器',
      );
      expect(find.text('已是最新版本'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('server scheme and address save separately and restore', (
    tester,
  ) async {
    Future<void> mountServer() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [cloudRepositoryProvider.overrideWithValue(cloud)],
          child: MaterialApp(
            theme: NoraTheme.light,
            home: const CloudPage(section: CloudSection.server),
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 100));
    }

    await mountServer();
    expect(find.text('HTTPS'), findsOneWidget);
    expect(find.widgetWithText(TextField, '服务器域名或地址'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('HTTP'), findsOneWidget);
    await tester.tap(find.text('HTTP'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
      find.widgetWithText(TextField, '服务器域名或地址'),
      'music.example.invalid:8080/nora',
    );
    await tester.tap(find.text('保存服务器'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(cloud.base.toString(), 'http://music.example.invalid:8080/nora/');
    expect(find.text('配置已保存'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await mountServer();
    expect(find.text('HTTP'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'music.example.invalid:8080/nora/',
    );
    await tester.tap(find.text('清除配置'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(cloud.base, isNull);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('playlist editor uses typed fields and validates empty title', (
    tester,
  ) async {
    await mount(tester, const Scaffold(body: PlaylistEditor()));
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('歌单或歌曲信息不符合要求'), findsOneWidget);
    await tester.tap(find.text('添加歌曲'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '歌曲 ID'), findsOneWidget);
    expect(find.text('歌曲快照 JSON'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('P2 screens fit compact and wide layouts with enlarged text', (
    tester,
  ) async {
    for (final width in [360.0, 900.0]) {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      for (final dark in [false, true]) {
        for (final page in <Widget>[
          const CloudPage(section: CloudSection.account),
          const CloudPage(section: CloudSection.backup),
          const CloudPage(section: CloudSection.share),
          const ServicePage(section: ServiceSection.aiSettings),
          const ServicePage(section: ServiceSection.recognition),
          const ServicePage(section: ServiceSection.cast),
        ]) {
          await mount(
            tester,
            MediaQuery(
              data: MediaQueryData(
                size: Size(width, 900),
                textScaler: const TextScaler.linear(1.5),
              ),
              child: page,
            ),
            dark: dark,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
