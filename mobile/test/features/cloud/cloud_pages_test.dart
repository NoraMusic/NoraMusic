import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/sync_service.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/cloud/presentation/cloud_pages.dart';
import '../player/playback_test_support.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

/// 固定同步状态，避免真实 SyncNotifier 起 30 秒定时器并发起联网同步。
final class _TestSync extends SyncNotifier {
  @override
  SyncSettings build() => const SyncSettings(
    enabled: true,
    status: SyncStatus.synced,
    pendingOperations: 3,
    pendingEvents: 12,
    lastSyncedAt: null,
  );

  @override
  Future<void> synchronize() async {}
}

/// 已登录的假云仓库：账号补齐邮箱与角色，供账号页展示断言。
Future<FakeCloud> _loggedInCloud() async {
  final fake = FakeCloud();
  await fake.login();
  fake.account = {'id': 'u1', 'email': '1479419813@qq.com', 'role': 'user'};
  return fake;
}

/// 只桩掉 `GET /backup` 与 `DELETE /backup/{id}` 的云仓库，
/// 让云端备份记录在测试里可预期，其余请求一律判定为未桩化。
final class _CloudWithBackups extends FakeCloud {
  _CloudWithBackups(this.backupRows);

  final List<Map<String, dynamic>> backupRows;
  final deleted = <String>[];

  @override
  Future<dynamic> request(
    String method,
    List<String> path,
    ServiceCall call, {
    dynamic body,
    bool authenticated = true,
    Uri? target,
    Uri? rawTarget,
    Map<String, String>? query,
    Map<String, String>? headers,
    String apiVersion = 'v1',
    FutureOr<void> Function(List<int> chunk)? onChunk,
    void Function(int received, int total)? onReceiveProgress,
    ResponseType? responseType,
    String? expectedPartition,
    int maxBytes = 2 * 1024 * 1024,
    Duration? receiveTimeout,
    bool followRedirects = false,
  }) async {
    call.check();
    if (method == 'GET' && path.length == 1 && path.single == 'backup') {
      return backupRows;
    }
    if (method == 'DELETE' && path.length == 2 && path.first == 'backup') {
      deleted.add(path.last);
      return <String, dynamic>{};
    }
    throw const ServiceFailure('NOT_STUBBED');
  }
}

Widget _wrap(
  CloudSection section,
  CloudRepository cloud, {
  double textScale = 1.0,
}) => ProviderScope(
  overrides: [
    cloudRepositoryProvider.overrideWithValue(cloud),
    syncNotifierProvider.overrideWith(_TestSync.new),
  ],
  child: MaterialApp(
    theme: ThemeData(
      brightness: noraLightTokens.brightness,
      extensions: [noraLightTokens],
    ),
    home: CloudPage(section: section),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
  ),
);

Future<void> _open(WidgetTester tester, Widget page) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(page);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _openSection(WidgetTester tester, CloudSection section) async =>
    _open(tester, _wrap(section, await _loggedInCloud()));

/// 与页面内 `_fullTime` 一致的本地时间文案，用于断言备份记录的时间。
String _formatted(DateTime value) {
  final local = value.toLocal();
  String part(int v) => '$v'.padLeft(2, '0');
  return '${local.year}-${part(local.month)}-${part(local.day)} '
      '${part(local.hour)}:${part(local.minute)}:${part(local.second)}';
}

void main() {
  // 每个用例都建一个内存 CloudStore，drift 会因此报多实例告警；
  // 用例之间互不共用数据库，这里按仓库既有用例的做法关掉噪音。
  setUp(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  tearDown(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false);

  testWidgets(
    'account page groups cloud services and drops dev-only fields',
    (tester) async {
      await _openSection(tester, CloudSection.account);

      // 昵称取邮箱用户名部分，角色改为可读徽章，不再直出「权限：user」。
      expect(find.text('1479419813'), findsOneWidget);
      expect(find.text('普通用户'), findsOneWidget);
      expect(find.textContaining('权限：'), findsNothing);
      expect(find.text('1479419813@qq.com'), findsOneWidget);

      // 云端服务分组：3 行入口
      expect(find.text('云端服务'), findsOneWidget);
      expect(find.text('云服务器'), findsOneWidget);
      expect(find.text('云歌单与同步'), findsOneWidget);
      expect(find.text('自动同步歌单与收藏'), findsOneWidget);
      expect(find.text('云备份'), findsOneWidget);
      expect(find.text('备份本地设置与歌单数据'), findsOneWidget);

      // 已登录时没有实心主按钮；退出登录降级为底部白底红字卡片
      expect(find.byType(NoraPrimaryButton), findsNothing);
      expect(find.text('退出登录'), findsOneWidget);

      // 二级任务页不出现底部主导航
      expect(find.text('发现'), findsNothing);
      expect(find.text('我的'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'signed-in account page confirms before signing out',
    (tester) async {
      await _openSection(tester, CloudSection.account);

      await tester.tap(find.text('退出登录'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.textContaining('确定要退出吗？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('退出登录'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'signed-out account page keeps a single primary login button',
    (tester) async {
      await _open(tester, _wrap(CloudSection.account, FakeCloud()));

      expect(find.text('登录'), findsWidgets);
      expect(find.byType(NoraPrimaryButton), findsOneWidget);
      expect(find.text('退出登录'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'server page keeps one primary save button and a soft secondary probe',
    (tester) async {
      await _openSection(tester, CloudSection.server);

      expect(find.text('服务器地址'), findsOneWidget);
      expect(find.text('未测试'), findsOneWidget);
      expect(find.text('协议'), findsOneWidget);
      expect(find.textContaining('完整地址：'), findsOneWidget);
      expect(find.text('保存服务器'), findsOneWidget);
      expect(find.text('测试连接'), findsOneWidget);
      expect(find.text('清除配置'), findsOneWidget);
      // 纯红实心主按钮只有保存服务器一颗
      expect(find.byType(NoraPrimaryButton), findsOneWidget);
      expect(find.text('发现'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sync page shows readable status, metrics and one primary button',
    (tester) async {
      await _open(
        tester,
        _wrap(
          CloudSection.playlists,
          await _loggedInCloud(),
          textScale: 1.35,
        ),
      );

      expect(find.text('开启云同步'), findsOneWidget);
      expect(find.text('当前状态'), findsOneWidget);
      expect(find.text('已同步'), findsOneWidget);
      expect(find.text('待同步内容'), findsOneWidget);
      expect(find.text('待上传听歌事件'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('同步内容'), findsOneWidget);
      expect(find.text('仅存本地（不上传）'), findsOneWidget);
      expect(find.text('同步管理'), findsOneWidget);
      expect(find.text('退出同步并保留本地数据'), findsOneWidget);
      expect(find.text('清除云端听歌习惯'), findsOneWidget);
      // 唯一主按钮
      expect(find.byType(NoraPrimaryButton), findsOneWidget);
      expect(find.text('立即同步'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'backup page groups cloud records, local backup and other actions',
    (tester) async {
      final createdAt = DateTime(2026, 11, 24, 20, 15, 30);
      final cloud = _CloudWithBackups([
        {
          'backupId': 'bk_9f2c',
          'schemaVersion': 1,
          'checksum': 'sha256:deadbeef',
          'sizeBytes': 34567,
          'createdAt': createdAt.millisecondsSinceEpoch,
        },
      ]);
      await cloud.login();
      await _open(tester, _wrap(CloudSection.backup, cloud));

      // 云端备份记录：时间 + 大小，不直出 backupId 与校验和
      expect(find.text('云端备份记录'), findsOneWidget);
      expect(find.text('刷新'), findsOneWidget);
      expect(find.text(_formatted(createdAt)), findsOneWidget);
      expect(find.text('33.8 KB · 结构 v1'), findsOneWidget);
      expect(find.text('恢复'), findsOneWidget);
      expect(find.textContaining('bk_9f2c'), findsNothing);
      expect(find.textContaining('deadbeef'), findsNothing);
      expect(find.textContaining('bytes'), findsNothing);

      // 本地备份与恢复
      expect(find.text('本地备份与恢复'), findsOneWidget);
      expect(find.text('生成本地备份'), findsOneWidget);
      expect(find.text('导出'), findsOneWidget);
      expect(find.text('选择备份文件恢复'), findsOneWidget);
      expect(find.text('读取 JSON 备份并先比对差异'), findsOneWidget);

      // 其他操作
      expect(find.text('其他操作'), findsOneWidget);
      expect(find.text('新建本地歌单'), findsOneWidget);
      expect(find.text('创建一个仅保存在本机的离线歌单'), findsOneWidget);

      // 尚未选定备份时不出现实心主按钮
      expect(find.byType(NoraPrimaryButton), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'deleting a cloud backup requires confirmation',
    (tester) async {
      final createdAt = DateTime(2026, 11, 24, 20, 15, 30);
      final cloud = _CloudWithBackups([
        {
          'backupId': 'bk_9f2c',
          'schemaVersion': 1,
          'checksum': 'sha256:deadbeef',
          'sizeBytes': 34567,
          'createdAt': createdAt.millisecondsSinceEpoch,
        },
      ]);
      await cloud.login();
      await _open(tester, _wrap(CloudSection.backup, cloud));

      await tester.tap(find.byTooltip('删除云端备份'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('将被永久删除'), findsOneWidget);

      await tester.tap(find.text('确认'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(cloud.deleted, ['bk_9f2c']);
      expect(find.text('云端暂无备份记录。'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final path in ['/account', '/account/server', '/account/sync', '/account/backup']) {
    testWidgets('$path renders over the tab shell without the bottom nav', (tester) async {
      final cloud = FakeCloud();
      await cloud.login();
      final router = AppRouter.create(initialLocation: path);
      addTearDown(router.dispose);
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cloudRepositoryProvider.overrideWithValue(cloud),
            syncNotifierProvider.overrideWith(_TestSync.new),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: ThemeData(
              brightness: noraLightTokens.brightness,
              extensions: [noraLightTokens],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(CloudPage), findsOneWidget);
      // 二级任务页不显示底部主导航与迷你播放器所在悬浮 Tab 栏
      expect(find.text('发现'), findsNothing);
      expect(find.text('我的'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  test(
    'account and its cloud sub-pages leave the bottom tab shell',
    () {
      final router = AppRouter.create();
      final found = <String, GoRoute>{};
      for (final route in router.configuration.routes) {
        for (final go in _collectGoRoutes(route)) {
          final name = go.name;
          if (name != null) found[name] = go;
        }
      }

      for (final name in [
        'account',
        'accountServer',
        'accountSync',
        'accountBackup',
      ]) {
        final route = found[name];
        expect(route, isNotNull, reason: '$name route missing');
        // 二级任务页必须推入根导航器，才不会被底部悬浮 Tab 栏盖住。
        expect(
          route!.parentNavigatorKey,
          isNotNull,
          reason: '$name must leave the tab shell',
        );
      }
    },
  );
}

List<GoRoute> _collectGoRoutes(RouteBase route) {
  final found = <GoRoute>[];
  if (route is GoRoute) found.add(route);
  for (final child in route.routes) {
    found.addAll(_collectGoRoutes(child));
  }
  if (route is StatefulShellBranch || route is StatefulShellRoute) {
    for (final branch
        in route is StatefulShellRoute
            ? route.branches
            : <StatefulShellBranch>[route as StatefulShellBranch]) {
      for (final child in branch.routes) {
        found.addAll(_collectGoRoutes(child));
      }
    }
  }
  return found;
}
