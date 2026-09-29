import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_invitation.dart';
import 'package:noramusic/features/together/application/room_playback.dart';
import 'package:noramusic/features/together/presentation/room_pages.dart';
import 'package:noramusic/features/together/presentation/room_invite_sheet.dart';
import 'package:noramusic/features/together/presentation/room_widgets.dart';
import 'package:noramusic/features/together/presentation/together_pages.dart';
import 'package:noramusic/data/together/room_protocol.dart';

import '../../mobile/test/features/together/room_test_doubles.dart';

const roomId = 'room_abcdefgh0123456789';

void main() {
  setUpAll(() async {
    final fontPath = Platform.environment['NORA_TEST_FONT'];
    if (fontPath != null) {
      final loader = FontLoader('Roboto')
        ..addFont(
          File(fontPath)
              .readAsBytes()
              .then((bytes) => bytes.buffer.asByteData()),
        );
      await loader.load();
    }
    final iconPath = Platform.environment['NORA_TEST_ICON_FONT'];
    if (iconPath != null) {
      final loader = FontLoader('MaterialIcons')
        ..addFont(
          File(iconPath)
              .readAsBytes()
              .then((bytes) => bytes.buffer.asByteData()),
        );
      await loader.load();
    }
  });

  testWidgets(
    'invite sheet excludes code by default and shares only on action',
    (tester) async {
      final container = ProviderContainer(
        overrides: roomSessionOverrides(roomId: roomId),
      );
      addTearDown(container.dispose);
      await container.read(roomHubProvider.notifier).recentsReady;
      await container.read(roomHubProvider.notifier).rejoinRecent(roomId);
      container.read(roomHubProvider).session(roomId)!.accessCode =
          'fixture_code';
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      String? copied;
      String? shared;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      const channel = MethodChannel('noramusic/system');
      messenger.setMockMethodCallHandler(channel, (call) async {
        shared = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        messenger.setMockMethodCallHandler(channel, null);
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NoraTheme.light,
            home: const RoomAppearance(
              child: Scaffold(body: RoomInviteSheet(roomId: roomId)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(shared, isNull);
      expect(copied, isNull);
      await tester.tap(find.text('复制邀请'));
      await tester.pumpAndSettle();
      expect(RoomInvitation.parse(copied!).accessCode, isNull);
      expect(find.text('邀请已复制'), findsOneWidget);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('分享邀请'));
      await tester.pumpAndSettle();
      expect(RoomInvitation.parse(shared!).accessCode, 'fixture_code');
      expect(find.text('已打开系统分享'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final dark in [false, true]) {
    testWidgets('create prototype layout and controls dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: roomSessionOverrides(roomId: roomId),
          child: MaterialApp(
            theme: dark ? NoraTheme.dark : NoraTheme.light,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
              child: RepaintBoundary(
                key: key,
                child: const RoomEntryPage(create: true),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('room-type-duo')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('生成口令'));
      await tester.pumpAndSettle();
      var field = tester.widgetList<TextField>(find.byType(TextField)).last;
      expect(field.controller!.text, matches(RegExp(r'^[A-Za-z0-9]{8}$')));
      expect(field.obscureText, isFalse);
      await tester.tap(find.byTooltip('隐藏口令'));
      await tester.pumpAndSettle();
      field = tester.widgetList<TextField>(find.byType(TextField)).last;
      expect(field.obscureText, isTrue);
      final output = Platform.environment['NORA_VISUAL_OUTPUT'];
      if (output != null) {
        await tester.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory(output).create(recursive: true);
          await File('$output/create-${dark ? 'dark' : 'light'}.png')
              .writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('room-entry-submit')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('room-entry-submit')));
      await tester.pumpAndSettle();
      expect(find.textContaining('请输入房间名称'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'paste invitation fills room and code without joining automatically',
    (tester) async {
      final text = RoomInvitation(
        roomId: roomId,
        server: Uri.parse('http://localhost:8090/'),
        accessCode: 'fixture_code',
      ).text('测试房间');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') return {'text': text};
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: roomSessionOverrides(roomId: roomId),
          child: MaterialApp(
            theme: NoraTheme.light,
            home: const RoomEntryPage(create: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('粘贴邀请'));
      await tester.pumpAndSettle();
      final fields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      expect(fields[0].controller!.text, roomId);
      expect(fields[1].controller!.text, 'fixture_code');
      expect(find.byKey(const ValueKey('route-roomJoin')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    for (final width in [360.0, 800.0]) {
      testWidgets('populated room theme=$dark width=$width', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final connector = FakeRoomSocketConnector(
          roomId: roomId,
          ownerId: 'user_me',
        );
        final container = ProviderContainer(
          overrides: [
            ...roomSessionOverrides(roomId: roomId, socketConnector: connector),
            roomPlaybackProvider(roomId).overrideWithValue(null),
          ],
        );
        addTearDown(container.dispose);
        await container.read(roomHubProvider.notifier).recentsReady;
        await container.read(roomHubProvider.notifier).rejoinRecent(roomId);
        await tester.pump();
        connector.connections.single.controller.add(
          RoomEnvelope(
            type: 'room.snapshot',
            operationId: '',
            roomId: roomId,
            version: 2,
            payload: {
              ...fakeSnapshotJson(
                roomId: roomId,
                ownerId: 'user_me',
                version: 2,
                name: '夜晚的音乐房间',
              ),
              'queue': [
                for (var i = 0; i < 3; i++)
                  {
                    'roomItemId': 'item_$i',
                    'position': i,
                    'requestedBy': 'user_me',
                    'track': {
                      'schemaVersion': 1,
                      'key': 'kw:$i',
                      'title': '很长很长的歌曲名称，用来检查窄屏显示 $i',
                      'artistNames': ['歌手甲', '歌手乙'],
                      'durationMs': 240000,
                    },
                  },
              ],
              'playback': {
                'currentItemId': 'item_0',
                'positionMs': 42000,
                'isPlaying': false,
              },
            },
          ),
        );
        await tester.pump();
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: dark ? NoraTheme.dark : NoraTheme.light,
              home: MediaQuery(
                data: MediaQueryData(
                  textScaler: TextScaler.linear(width == 360 ? 1.4 : 1),
                ),
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: RoomPage(roomId: roomId, onBack: () {}),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('room-now-playing')), findsOneWidget);
        expect(find.text('队列 3'), findsOneWidget);
        final output = Platform.environment['NORA_VISUAL_OUTPUT'];
        if (output != null) {
          await tester.runAsync(() async {
            final boundary =
                boundaryKey.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage();
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            await Directory(output).create(recursive: true);
            await File(
              '$output/room-${dark ? 'dark' : 'light'}-${width.toInt()}.png',
            ).writeAsBytes(data!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.tap(find.byTooltip('收起播放区'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('聊天'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '一起听歌');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('together home renders restored recent rooms', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: roomSessionOverrides(roomId: roomId),
        child: MaterialApp(theme: NoraTheme.light, home: const TogetherPage()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('测试房间'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('create and join expose actual forms, not placeholders', (
    tester,
  ) async {
    for (final create in [true, false]) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: roomSessionOverrides(roomId: roomId),
          child: MaterialApp(
            theme: NoraTheme.light,
            home: RoomEntryPage(create: create),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.text('功能开发中'), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('room-entry-submit')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('room-entry-submit')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(create ? '请输入房间名称' : '未识别到有效邀请'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  for (final width in [360.0, 800.0]) {
    testWidgets('room queue, chat and members fit width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer(
        overrides: [
          ...roomSessionOverrides(roomId: roomId),
          roomPlaybackProvider(roomId).overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);
      await container.read(roomHubProvider.notifier).recentsReady;
      expect(
        await container.read(roomHubProvider.notifier).rejoinRecent(roomId),
        isNull,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NoraTheme.light,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
              child: RoomPage(roomId: roomId, onBack: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('route-room')), findsOneWidget);
      await tester.tap(find.byTooltip('收起播放区'));
      await tester.pumpAndSettle();
      expect(find.text('暂无歌曲'), findsOneWidget);
      await tester.tap(find.text('聊天'));
      await tester.pumpAndSettle();
      expect(find.text('暂无消息'), findsOneWidget);
      await tester.tap(find.text('审批 0'));
      await tester.pumpAndSettle();
      expect(find.text('暂无待审批的点歌申请'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
