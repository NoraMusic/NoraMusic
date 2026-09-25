import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/together/application/room_demo.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/routing/route_ids.dart';

void main() {
  Future<(GoRouter, ProviderContainer)> mount(
    WidgetTester tester,
    String location, {
    Size? size,
    ThemeData? theme,
    double textScale = 1,
  }) async {
    if (size != null) await tester.binding.setSurfaceSize(size);
    final container = ProviderContainer();
    final router = AppRouter.create(initialLocation: location);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: MaterialApp.router(
            theme: theme ?? NoraTheme.light,
            routerConfig: router,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (router, container);
  }

  Future<void> unmount(
    WidgetTester tester,
    (GoRouter, ProviderContainer) mounted,
  ) async {
    await tester.pumpWidget(const SizedBox.shrink());
    mounted.$1.dispose();
    mounted.$2.dispose();
    await tester.binding.setSurfaceSize(null);
  }

  testWidgets('create, settings, return and empty queue follow one room', (
    tester,
  ) async {
    final mounted = await mount(tester, '/together');
    await tester.tap(find.text('创建房间').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-roomCreate')), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '我的一起听');
    final createButton = find.byKey(
      const ValueKey('create-room-button'),
      skipOffstage: false,
    );
    final createList = find.byKey(const ValueKey('room-create-scroll'));
    for (var i = 0; i < 5 && createButton.evaluate().isEmpty; i++) {
      await tester.drag(createList, const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.drag(createList, const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(createButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-room')), findsOneWidget);
    expect(find.text('我的一起听'), findsOneWidget);
    expect(find.text('共享队列为空'), findsOneWidget);
    final id = mounted.$2.read(roomDemoProvider).currentId!;
    expect(
      mounted.$1.routeInformationProvider.value.uri.path,
      RouteIds.room(id),
    );

    await tester.tap(find.byTooltip('房间设置'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-roomSettings')), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '改过的房间');
    await tester.ensureVisible(find.text('保存修改'));
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();
    expect(mounted.$2.read(roomDemoProvider).room(id)!.name, '改过的房间');
    expect(find.text('房间设置已保存'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('改过的房间'), findsOneWidget);
    await unmount(tester, mounted);
  });

  testWidgets('settings asks before discarding an unsaved draft', (
    tester,
  ) async {
    final mounted = await mount(tester, '/together');
    final id = mounted.$2
        .read(roomDemoProvider.notifier)
        .create(
          name: '房主演示房',
          code: mounted.$2.read(roomDemoProvider.notifier).nextCode(),
          isDuo: false,
          needApproval: true,
          allowInvite: true,
        )!;
    mounted.$1.go(RouteIds.room(id));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('房间设置'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '未保存的房间');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存修改？'), findsOneWidget);
    expect(find.byKey(const ValueKey('route-roomSettings')), findsOneWidget);
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-roomSettings')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃修改'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-room')), findsOneWidget);
    expect(mounted.$2.read(roomDemoProvider).room(id)!.name, '房主演示房');
    await unmount(tester, mounted);
  });

  testWidgets('join preview only appears for a valid code', (tester) async {
    final mounted = await mount(tester, '/together/join');
    await tester.enterText(
      find.byKey(const ValueKey('join-code-input')),
      '123456',
    );
    await tester.pumpAndSettle();
    expect(find.text('口令错误或房间不存在'), findsOneWidget);
    expect(find.text('加入房间'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('join-code-input')),
      '836254',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('join-code-cell-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('join-code-cell-5')), findsOneWidget);
    expect(find.text('深夜华语金曲房'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('join-room-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-room')), findsOneWidget);
    expect(mounted.$2.read(roomDemoProvider).currentId, 'demo-room-1');
    await unmount(tester, mounted);
  });

  testWidgets('recent deletion and empty state reflect one provider', (
    tester,
  ) async {
    final mounted = await mount(tester, '/together/recent');
    expect(
      find.byKey(const ValueKey('recent-delete-demo-room-1')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('recent-delete-demo-room-1')));
    await tester.pumpAndSettle();
    expect(mounted.$2.read(roomDemoProvider).recentIds.length, 2);
    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '清空'));
    await tester.pumpAndSettle();
    expect(find.text('暂无最近房间'), findsOneWidget);
    await unmount(tester, mounted);
  });

  testWidgets('queue, approval, chat and leave confirmation', (tester) async {
    final mounted = await mount(tester, RouteIds.room('demo-room-1'));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('room-tabs')),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('审批'));
    await tester.pumpAndSettle();
    expect(find.text('多人房由房主处理成员点歌'), findsOneWidget);
    await tester.tap(find.text('聊天'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '你好');
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(
      mounted.$2.read(roomDemoProvider).room('demo-room-1')!.messages.last.text,
      '你好',
    );
    final roomScroll = find.byKey(const ValueKey('room-scroll'));
    for (var i = 0; i < 5 && find.text('队列').evaluate().isEmpty; i++) {
      await tester.drag(roomScroll, const Offset(0, 500));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('队列'));
    await tester.pumpAndSettle();
    final requestButton = find.byKey(
      const ValueKey('request-track-button'),
      skipOffstage: false,
    );
    await tester.ensureVisible(requestButton);
    await tester.drag(roomScroll, const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(requestButton);
    await tester.pumpAndSettle();
    final track = find.byKey(const ValueKey('demo-track-demo-track-1'));
    await tester.tap(track);
    await tester.pumpAndSettle();
    expect(
      mounted.$2.read(roomDemoProvider).room('demo-room-1')!.requests.length,
      1,
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('离开房间？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-room')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('离开'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-together')), findsOneWidget);
    expect(mounted.$2.read(roomDemoProvider).currentId, isNull);
    await unmount(tester, mounted);
  });

  testWidgets('owner can dissolve the room from settings', (tester) async {
    final mounted = await mount(tester, '/together');
    final id = mounted.$2
        .read(roomDemoProvider.notifier)
        .create(
          name: '待解散房',
          code: mounted.$2.read(roomDemoProvider.notifier).nextCode(),
          isDuo: true,
          needApproval: false,
          allowInvite: true,
        )!;
    mounted.$1.go('${RouteIds.room(id)}/settings');
    await tester.pumpAndSettle();
    final settingsList = find.byKey(const ValueKey('room-settings-scroll'));
    final dissolve = find.text('解散房间');
    for (var i = 0; i < 6 && dissolve.evaluate().isEmpty; i++) {
      await tester.drag(settingsList, const Offset(0, -650));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(dissolve);
    await tester.tap(dissolve);
    await tester.pumpAndSettle();
    expect(find.text('解散房间？'), findsOneWidget);
    await tester.tap(find.text('解散'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-together')), findsOneWidget);
    expect(mounted.$2.read(roomDemoProvider).room(id), isNull);
    await unmount(tester, mounted);
  });

  testWidgets('unknown stable room ID is an error, not a fixture', (
    tester,
  ) async {
    final mounted = await mount(tester, RouteIds.room('room-not-found'));
    expect(find.text('房间不存在'), findsOneWidget);
    expect(mounted.$2.read(roomDemoProvider).room('room-not-found'), isNull);
    await unmount(tester, mounted);
  });

  testWidgets('compact dark layout with enlarged text stays usable', (
    tester,
  ) async {
    final mounted = await mount(
      tester,
      '/together/create',
      size: const Size(360, 760),
      theme: NoraTheme.dark,
      textScale: 1.3,
    );
    await tester.ensureVisible(find.text('创建房间').last);
    expect(tester.takeException(), isNull);
    await unmount(tester, mounted);
  });
}
