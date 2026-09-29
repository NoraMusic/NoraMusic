import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';

void main() {
  Widget host(Widget child) => ProviderScope(
    child: MaterialApp(theme: NoraTheme.light, home: child),
  );

  testWidgets('library starts with real empty state', (tester) async {
    await tester.pumpWidget(host(const LibraryPage()));

    expect(find.text('还没有自建歌单'), findsOneWidget);
    expect(find.text('16 首'), findsNothing);
    expect(find.text('4 个任务'), findsNothing);
  });

  testWidgets('creating a playlist updates the current session', (
    tester,
  ) async {
    await tester.pumpWidget(host(const UserPlaylistsPage()));

    await tester.tap(find.byTooltip('新建歌单'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '通勤路上');
    await tester.tap(find.widgetWithText(FilledButton, '创建'));
    await tester.pumpAndSettle();

    expect(find.text('通勤路上'), findsOneWidget);

    await tester.tap(find.byTooltip('删除歌单'));
    await tester.pumpAndSettle();
    expect(find.text('删除歌单？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(find.text('通勤路上'), findsNothing);
  });

  testWidgets('import and downloads do not fake P2 success', (tester) async {
    await tester.pumpWidget(host(const PlaylistImportPage()));
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.widgetWithText(FilledButton, '解析歌单'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('平台歌单解析尚未接入，本次不会创建歌单。'), findsOneWidget);

    await tester.pumpWidget(host(const DownloadsPage()));
    expect(find.text('播放缓存'), findsOneWidget);
    expect(find.text('暂无用户下载任务'), findsOneWidget);
    expect(find.text('下载中'), findsOneWidget);
    expect(find.text('暂无进行中的任务'), findsOneWidget);
  });

  testWidgets('playlist detail deletes the playlist via 更多', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(libraryProvider.notifier).createPlaylist('夜跑');
    final id = container.read(libraryProvider.notifier).playlists.single.id;

    final router = GoRouter(
      initialLocation: '/library',
      routes: [
        GoRoute(
          path: '/library',
          builder: (_, _) =>
              const Scaffold(body: Center(child: Text('音乐库'))),
        ),
        GoRoute(
          path: '/detail',
          builder: (_, _) => LibraryPlaylistDetailPage(playlistId: id),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: NoraTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    router.push('/detail');
    await tester.pumpAndSettle();
    expect(find.text('夜跑'), findsWidgets);

    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除歌单'));
    await tester.pumpAndSettle();
    expect(find.text('删除歌单？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(container.read(libraryProvider.notifier).playlists, isEmpty);
    expect(find.byType(LibraryPlaylistDetailPage), findsNothing);
  });
}
