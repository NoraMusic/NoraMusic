import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

class _TestPlayer extends PlayerNotifier {
  @override
  PlayerState build() => const PlayerState();
}

class _TestLibrary extends LibraryNotifier {
  @override
  PageState<void> build() => const PageContent(null);
}

final class _FakeCatalogRepository implements MusicCatalogRepository {
  static final _playlist = Playlist(
    id: '8245193021',
    kind: PlaylistKind.remote,
    title: '夜晚降噪｜温柔华语民谣',
    sourceCode: SourceCode('wy'),
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  static final _tracks = List<Track>.generate(
    3,
    (index) => Track(
      key: SongKey(sourceCode: SourceCode('wy'), remoteSongId: 't$index'),
      title: '测试歌曲 ${index + 1}',
      artists: const [ArtistRef(name: '测试歌手')],
      sourceLabel: 'wy',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ),
  );

  @override
  Future<Playlist> playlist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async => _playlist;

  @override
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async => CatalogPage(
    items: _tracks,
    pageInfo: const PageInfo(page: 1, pageSize: 100, total: 3, hasMore: false),
    fetchedAt: DateTime.utc(2026),
  );

  @override
  CatalogCapabilities capabilities(SourceCode source) =>
      CatalogCapabilities(sourceCode: source, recommendedPlaylists: true);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used');
}

Widget _wrap({required bool dark, double textScale = 1.0}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  return ProviderScope(
    overrides: [
      musicCatalogRepositoryProvider.overrideWithValue(_FakeCatalogRepository()),
      playerProvider.overrideWith(_TestPlayer.new),
      libraryProvider.overrideWith(_TestLibrary.new),
    ],
    child: MaterialApp(
      theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: const PlaylistImportPage(),
    ),
  );
}

void main() {
  testWidgets(
    'import page renders a single fixed primary button and no bottom tab bar',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_wrap(dark: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('导入歌单'), findsOneWidget);
      // 分段控制器保留，且不再有红色提示条文案
      expect(find.text('平台链接'), findsOneWidget);
      expect(find.text('JSON 文件'), findsOneWidget);
      expect(find.textContaining('选择来源平台，并填写'), findsNothing);

      // 六个平台 3×2 网格 + 标题栏副文案
      for (final name in ['酷我', '酷狗', 'QQ音乐', '网易云', '咪咕', '汽水']) {
        expect(find.text(name), findsOneWidget);
      }
      expect(find.text('粘贴链接可自动识别'), findsOneWidget);

      // 输入区标题栏：纯文字标题 + 教程文字按钮
      expect(find.text('歌单链接 / ID'), findsOneWidget);
      expect(find.text('? 获取教程'), findsOneWidget);

      // 底部只有唯一主按钮；页面内不存在第二颗主按钮
      expect(find.text('解析歌单'), findsOneWidget);
      expect(find.byType(NoraPrimaryButton), findsOneWidget);

      // 二级任务页不出现底部主导航（发现 / 我的 / 迷你播放器）
      expect(find.text('发现'), findsNothing);
      expect(find.text('我的'), findsNothing);
      expect(find.byTooltip('发现'), findsNothing);
      expect(find.byTooltip('我的'), findsNothing);

      // 主按钮固定在底部，位于内容之下且不超出视口
      final buttonTop = tester.getTopLeft(find.text('解析歌单')).dy;
      expect(buttonTop, greaterThan(700));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pasting a platform link auto-switches the source and shows a badge',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_wrap(dark: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.enterText(
        find.byType(TextField),
        '分享网易云歌单 https://music.163.com/playlist?id=8245193021',
      );
      await tester.pump();

      expect(find.text('已自动识别：网易云'), findsOneWidget);
      // 有内容后出现灰色「清空」文字按钮
      expect(find.text('清空'), findsOneWidget);
      // 「粘贴」保持轻量次级胶囊，不出现第二颗实心主按钮
      expect(find.text('粘贴'), findsOneWidget);
      expect(find.byType(NoraPrimaryButton), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'json mode keeps one fixed primary button instead of inline main buttons',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_wrap(dark: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('JSON 文件'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('选择备份文件'), findsOneWidget);
      // 主按钮改由底部固定区承担，正文里不再有内联主按钮或返回链接
      expect(find.text('确认全部导入'), findsNothing);
      expect(find.text('返回平台链接导入'), findsNothing);
      expect(find.byType(NoraPrimaryButton), findsOneWidget);
      expect(find.text('选择 JSON 文件'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'parsing shows a preview card and switches the fixed button to 确认导入',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_wrap(dark: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.enterText(
        find.byType(TextField),
        'https://music.163.com/playlist?id=8245193021',
      );
      await tester.tap(find.text('解析歌单'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('夜晚降噪｜温柔华语民谣'), findsOneWidget);
      expect(find.text('共 3 首歌曲'), findsOneWidget);
      // 仍然只有一颗主按钮，文案切换为确认导入
      expect(find.byType(NoraPrimaryButton), findsOneWidget);
      expect(find.text('确认导入'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    for (final size in [const Size(375, 812), const Size(768, 1024)]) {
      testWidgets(
        'import page renders without overflow dark=$dark size=$size with enlarged text',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(_wrap(dark: dark, textScale: 1.35));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('解析歌单'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  test(
    'playlist import routes are pushed on the root navigator, outside the tab shell',
    () {
      final router = AppRouter.create();

      final found = <String, GoRoute>{};
      for (final route in router.configuration.routes) {
        for (final go in _collectGoRoutes(route)) {
          final name = go.name;
          if (name != null) found[name] = go;
        }
      }

      for (final name in ['playlistImport', 'playlistImportJsonHelp']) {
        final route = found[name];
        expect(route, isNotNull, reason: '$name route missing');
        // 二级任务页必须推入根导航器，才能盖住底部悬浮 Tab 栏。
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
