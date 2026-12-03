import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/track_selection.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/playlist/presentation/playlist_detail_page.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

class _TestPlayer extends PlayerNotifier {
  _TestPlayer(this.track);

  final Track? track;

  @override
  PlayerState build() => PlayerState(catalogTrack: track);
}

class _TestLibrary extends LibraryNotifier {
  @override
  PageState<void> build() => const PageContent(null);
}

final class _FakePlaylistRepository implements MusicCatalogRepository {
  static final _playlist = Playlist(
    id: '123',
    kind: PlaylistKind.remote,
    title: '停止联系，是我们做过最默契的事',
    sourceCode: SourceCode.kw,
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  static final _tracks = List<Track>.generate(
    20,
    (index) => Track(
      key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'track_$index'),
      title: '测试歌曲 ${index + 1}',
      artists: const [ArtistRef(name: '测试歌手')],
      album: const AlbumRef(title: '测试专辑'),
      sourceLabel: 'kw',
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
  }) async {
    return CatalogPage(
      items: _tracks,
      pageInfo: const PageInfo(
        page: 1,
        pageSize: 20,
        total: 237,
        hasMore: true,
      ),
      fetchedAt: DateTime.utc(2026),
    );
  }

  @override
  CatalogCapabilities capabilities(SourceCode source) =>
      CatalogCapabilities(sourceCode: source, recommendedPlaylists: true);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used');
}

Widget _wrap({required bool dark, double textScale = 1.0, GoRouter? router}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  final theme = ThemeData(brightness: tokens.brightness, extensions: [tokens]);
  Widget applyTextScale(BuildContext context, Widget? child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: router != null,
    ),
    child: child!,
  );

  return ProviderScope(
    overrides: [
      musicCatalogRepositoryProvider.overrideWithValue(
        _FakePlaylistRepository(),
      ),
      playerProvider.overrideWith(
        () => _TestPlayer(
          router == null ? null : _FakePlaylistRepository._tracks.first,
        ),
      ),
      libraryProvider.overrideWith(_TestLibrary.new),
    ],
    child: router == null
        ? MaterialApp(
            theme: theme,
            builder: applyTextScale,
            home: const PlaylistDetailPage(playlistId: 'kw:123'),
          )
        : MaterialApp.router(
            theme: theme,
            builder: applyTextScale,
            routerConfig: router,
          ),
  );
}

void main() {
  for (final size in [const Size(320, 760), const Size(860, 480)]) {
    testWidgets('keeps the playlist grid aligned at $size', (tester) async {
      final landscape = size.width > size.height;
      final safeLeft = landscape ? 32.0 : 0.0;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(left: safeLeft);
      addTearDown(tester.view.reset);

      final router = AppRouter.create(initialLocation: '/playlist/kw:123');
      addTearDown(router.dispose);
      Future<void> render() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      await tester.pumpWidget(
        _wrap(dark: landscape, textScale: landscape ? 1.35 : 2, router: router),
      );
      await render();

      final left = safeLeft + 20;
      final right = size.width - 20;
      const playlistTitle = '停止联系，是我们做过最默契的事';
      final hero = tester.getRect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CoverImage &&
              widget.semanticLabel == '$playlistTitle 封面',
        ),
      );
      final title = tester.getRect(find.text(playlistTitle));
      final count = tester.getRect(find.text('共 237 首 · 已载入 20 首'));
      expect(hero.size, const Size.square(126));
      expect(hero.left, left);
      expect(title.topLeft, Offset(hero.right + 16, hero.top));
      expect(count.bottom, hero.bottom);
      expect(tester.getRect(find.byTooltip('返回')).left, left);

      final play = tester.getRect(find.widgetWithText(FilledButton, '播放全部'));
      final favorite = tester.getRect(find.byTooltip('收藏'));
      final multiSelect = find.byTooltip('批量选择');
      final select = tester.getRect(multiSelect);
      expect(play.height, 48);
      expect(play.topLeft, Offset(left, hero.bottom + 20));
      expect(favorite.size, const Size.square(48));
      expect(select.size, const Size.square(48));
      expect(favorite.left - play.right, 12);
      expect(select.left - favorite.right, 12);
      expect(select.right, right);

      final firstTrack = find.byType(TrackRow).first;
      final trackCover = tester.getRect(
        find.descendant(of: firstTrack, matching: find.byType(CoverImage)),
      );
      expect(trackCover.size, const Size.square(48));
      expect(tester.getTopLeft(firstTrack).dy, play.bottom + 12);
      expect(trackCover.left, left + 24 + 12);

      final more = find.byTooltip('测试歌曲 1 更多操作');
      final moreCircle = tester.getRect(
        find.descendant(of: more, matching: find.byType(Ink)),
      );
      expect(moreCircle.size, const Size.square(32));
      expect(moreCircle.right, right);
      expect(tester.getSize(more), const Size.square(48));

      final player = tester.getRect(
        find.descendant(
          of: find.byType(GlobalPlayerBar),
          matching: find.byType(NoraLiquidGlassSurface),
        ),
      );
      expect(player.left, left);
      expect(player.right, right);

      await tester.tapAt(Offset(moreCircle.left - 8, moreCircle.center.dy));
      await render();
      final actions = find.byType(CatalogTrackActions);
      expect(actions, findsOneWidget);
      Navigator.of(tester.element(actions)).pop();
      await render();

      await tester.tap(multiSelect);
      await render();
      final selectAll = find.text('全选');
      final batchBar = tester.getRect(
        find.ancestor(
          of: selectAll,
          matching: find.byType(NoraLiquidGlassSurface),
        ),
      );
      expect(batchBar, Rect.fromLTRB(left, play.top, right, play.bottom));
      final circles = find.byType(TrackSelectionCircle);
      expect(circles, findsAtLeastNWidgets(3));
      for (final circle in circles.evaluate()) {
        final rect = tester.getRect(find.byWidget(circle.widget));
        expect(rect.size, const Size.square(20));
        expect(rect.left, left + 12);
        expect(rect.center.dx, left + 22);
      }
      expect(more, findsNothing);

      final download = find.widgetWithText(FilledButton, '下载');
      final cancel = find.widgetWithText(TextButton, '取消');
      for (final button in [download, cancel]) {
        final surface = find.descendant(
          of: button,
          matching: find.byType(Material),
        );
        expect(tester.getSize(surface.first).height, 32);
        expect(tester.getSize(button).height, 48);
      }
      expect(tester.widget<FilledButton>(download).onPressed, isNull);
      await tester.tap(selectAll);
      await render();
      expect(tester.widget<FilledButton>(download).onPressed, isNotNull);
      final countLabel = tester.getRect(find.text('已选 20 首'));
      expect(countLabel.width, greaterThan(30));
      expect(countLabel.right, lessThan(tester.getTopLeft(download).dx));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'renders playlist hero, omits redundant source tags, and toggles multi-select',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_wrap(dark: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      for (final tooltip in ['收藏', '批量选择']) {
        final button = find.byTooltip(tooltip);
        final fade = tester.widget<SliverFadeTransition>(
          find.ancestor(of: button, matching: find.byType(SliverFadeTransition)),
        );
        expect(fade.opacity.value, inExclusiveRange(0, 1));
        final lens = tester.widget<LiquidGlassLens>(
          find.descendant(of: button, matching: find.byType(LiquidGlassLens)),
        );
        expect(lens.style.liteGlass, isTrue);
        expect(lens.style.blur, 0);
      }
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('停止联系，是我们做过最默契的事'), findsWidgets);
      expect(find.text('共 237 首 · 已载入 20 首'), findsOneWidget);
      expect(find.text('播放全部'), findsOneWidget);
      expect(find.text('(237)'), findsOneWidget);
      // 单平台歌单歌曲行不再重复显示“酷我”标签
      expect(find.text('酷我'), findsNothing);

      await tester.tap(find.byTooltip('批量选择'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('全选'), findsOneWidget);
      expect(find.text('未选择'), findsOneWidget);
      expect(find.text('下载'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
      expect(find.text('播放全部'), findsNothing);
      // 多选操作栏位于歌单封面/信息卡片下方
      expect(
        tester.getTopLeft(find.text('全选')).dy,
        greaterThan(tester.getBottomLeft(find.text('共 237 首 · 已载入 20 首')).dy),
      );
      // 多选模式下名次被复选框原地替换，不再同时显示 “1”
      expect(find.text('1'), findsNothing);

      // 点击整行选中第一首歌曲（顶部未滚动时不重复显示计数）
      await tester.tap(find.text('测试歌曲 1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('已选 1 首'), findsOneWidget);
      expect(find.text('未选择'), findsNothing);

      // 点击全选
      await tester.tap(find.text('全选'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('已选 20 首'), findsOneWidget);

      // 点击“取消”退出多选
      await tester.tap(find.text('取消'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('全选'), findsNothing);
      expect(find.text('播放全部'), findsOneWidget);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'renders multi-select mode without overflow dark=$dark at 1.35x text scale',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(375, 812));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(_wrap(dark: dark, textScale: 1.35));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        await tester.tap(find.byTooltip('批量选择'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await tester.tap(find.text('全选'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('已选 20 首'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final dark in [false, true]) {
    for (final size in [const Size(375, 812), const Size(768, 1024)]) {
      testWidgets(
        'renders playlist detail without overflow dark=$dark size=$size with enlarged text',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(_wrap(dark: dark, textScale: 1.35));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('播放全部'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
