import 'package:flutter/cupertino.dart'
    show CupertinoColors, CupertinoDynamicColor, CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/track_selection.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';

class _Library extends LibraryNotifier {
  _Library(this.playlist, {this.syncing = false});

  final LibraryPlaylist playlist;
  final bool syncing;
  final syncRequests = <String>[];
  final deleteRequests = <String>[];

  @override
  PageState<void> build() => const PageContent(null);

  @override
  LibraryPlaylist? byId(String id) => id == playlist.id ? playlist : null;

  @override
  bool collecting(String id) => syncing && id == playlist.id;

  @override
  Future<int?> syncPlaylist(String id) async {
    syncRequests.add(id);
    return playlist.tracks.length;
  }

  @override
  void removePlaylist(String id) => deleteRequests.add(id);
}

class _Player extends PlayerNotifier {
  List<Track> lastQueue = [];

  @override
  PlayerState build() => const PlayerState();

  @override
  void primeCatalogTracks(Iterable<Track> tracks) {}

  @override
  Future<void> playCatalogQueue(
    List<Track> tracks, {
    Track? startTrack,
    bool offlineOnly = false,
  }) async {
    lastQueue = tracks;
  }
}

Track _track(String title, {Duration? duration, String platform = 'qs'}) =>
    Track(
      key: SongKey(sourceCode: SourceCode(platform), remoteSongId: title),
      title: title,
      artists: const [ArtistRef(name: '一位名字很长的演唱者')],
      sourceLabel: platform,
      duration: duration,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

final _tracks = [
  _track('十面埋伏', duration: const Duration(minutes: 4)),
  _track('走在冷风中', duration: const Duration(minutes: 3)),
  _track('你的眼神', duration: const Duration(minutes: 3)),
];

Future<void> _pumpTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<_Player> _pumpPlaylist(
  WidgetTester tester,
  LibraryPlaylist playlist, {
  required bool dark,
  required double textScale,
  bool disableAnimations = true,
  _Library? library,
}) async {
  final player = _Player();
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  final router = AppRouter.create(
    initialLocation: '/library/playlists/${playlist.id}',
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerProvider.overrideWith(() => player),
        libraryProvider.overrideWith(() => library ?? _Library(playlist)),
        catalogArtworkProvider.overrideWith((ref, request) => null),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
      ),
    ),
  );
  await _pumpTransition(tester);
  return player;
}

LibraryPlaylist _imported(List<Track> tracks, {String title = '我喜欢'}) =>
    LibraryPlaylist(
      id: 'qs:123',
      title: title,
      tracks: tracks,
      platform: 'qs',
      origins: const {PlaylistOrigin.imported},
    );

void main() {
  for (final (size, dark, scale, safeLeft, safeRight) in [
    (const Size(360, 800), false, 1.0, 0.0, 0.0),
    (const Size(320, 760), false, 1.0, 0.0, 0.0),
    (const Size(320, 760), true, 2.0, 0.0, 0.0),
    (const Size(860, 480), true, 1.35, 32.0, 24.0),
    (const Size(768, 1024), false, 1.35, 0.0, 0.0),
  ]) {
    testWidgets('aligns the library playlist grid at $size, ${scale}x', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = FakeViewPadding(left: safeLeft, right: safeRight);
      addTearDown(tester.view.reset);
      final playlist = _imported(
        _tracks,
        title: scale == 2 ? '这是一张需要截断标题的长名称歌单' : '我喜欢',
      );
      final animate = size.width == 360;
      await _pumpPlaylist(
        tester,
        playlist,
        dark: dark,
        textScale: scale,
        disableAnimations: !animate,
      );

      final left = safeLeft + 20;
      final right = size.width - safeRight - 20;
      final cover = tester.getRect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CoverImage &&
              widget.semanticLabel == '${playlist.title} 封面',
        ),
      );
      final infoLeft = cover.right + 16;
      final title = tester.getRect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data == playlist.title &&
              widget.overflow == TextOverflow.ellipsis,
        ),
      );
      final source = tester.getRect(find.text('汽水音乐 · 平台导入'));
      final description = find.text('暂无简介');
      final statistics = tester.getRect(find.text('3 首 · 10分'));
      final syncBadge = find.ancestor(
        of: find.text('已同步'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.padding ==
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        ),
      );
      expect(cover.size, const Size.square(112));
      expect(cover.left, left);
      expect(title.topLeft, Offset(infoLeft, cover.top));
      expect(source.left, infoLeft + 18 + 6);
      expect(tester.getTopLeft(description).dx, infoLeft);
      expect(
        tester.renderObject<RenderBox>(description).constraints.maxWidth,
        right - infoLeft,
      );
      expect(statistics.left, closeTo(infoLeft, 0.01));
      expect(tester.getRect(syncBadge).bottom, closeTo(cover.bottom, 0.01));

      final playButton = find.widgetWithText(FilledButton, '播放全部');
      final playStyle = tester.widget<FilledButton>(playButton).style!;
      expect(
        playStyle.backgroundColor!.resolve({}),
        NoraPlaylistDetailTokens.libraryPlayColor,
      );
      expect(playStyle.foregroundColor!.resolve({}), Colors.white);
      final play = tester.getRect(playButton);
      final shuffle = tester.getRect(find.widgetWithText(FilledButton, '随机播放'));
      final manageFinder = find.byTooltip('批量管理');
      final manage = tester.getRect(manageFinder);
      final manageIcon = tester.getCenter(find.byIcon(Icons.checklist_rounded));
      expect(play.topLeft, Offset(left, cover.bottom + 20));
      expect(play.height, 44);
      expect(shuffle.size, play.size);
      expect(shuffle.left - play.right, 10);
      expect(manage.left - shuffle.right, 10);
      expect(manage.size, const Size.square(44));
      expect(manage.right, right);
      expect(manageIcon.dx, right - 22);

      final firstRow = tester.getRect(find.byType(TrackRow).first);
      expect(firstRow.top - play.bottom, 16);
      for (final (index, track) in _tracks.indexed) {
        final row = find.byType(TrackRow).at(index);
        final rank = find.descendant(
          of: row,
          matching: find.text('${index + 1}'),
        );
        final artwork = tester.getRect(
          find.descendant(of: row, matching: find.byType(CoverImage)),
        );
        final moreFinder = find.byTooltip('${track.title} 更多操作');
        final more = tester.getRect(moreFinder);
        final moreIcon = tester.getCenter(
          find.descendant(
            of: moreFinder,
            matching: find.byIcon(Icons.more_vert_rounded),
          ),
        );
        expect(tester.getSize(row).height, 64);
        expect(tester.getTopLeft(rank).dx, left);
        expect(artwork.size, const Size.square(48));
        expect(artwork.left, left + 24 + 10);
        expect(
          tester.getTopLeft(find.text(track.title)).dx,
          artwork.right + 12,
        );
        expect(more.size, const Size.square(44));
        expect(more.right, right);
        expect(moreIcon, Offset(manageIcon.dx, more.center.dy));
      }

      await tester.tap(manageFinder);
      await tester.pump();
      final batchBar = find.byType(TrackSelectionBar);
      if (animate) {
        await tester.pump(const Duration(milliseconds: 75));
        final switcher = find.ancestor(
          of: batchBar,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is AnimatedSwitcher && widget.child is TrackSelectionBar,
          ),
        );
        final fade = tester.widget<FadeTransition>(
          find.descendant(of: switcher, matching: find.byType(FadeTransition)),
        );
        expect(fade.opacity.value, inExclusiveRange(0, 1));
      }
      expect(find.text('播放全部'), findsNothing);
      expect(find.text('随机播放'), findsNothing);
      expect(manageFinder, findsNothing);
      await _pumpTransition(tester);

      final beforeSelection = tester.getRect(batchBar);
      expect(beforeSelection.topLeft, play.topLeft);
      expect(beforeSelection.right, right);
      final toolbar = tester.getRect(
        find.descendant(of: batchBar, matching: find.byType(OverflowBar)),
      );
      expect(toolbar.left - beforeSelection.left, 16);
      expect(beforeSelection.right - toolbar.right, 16);
      if (scale < 2) {
        expect(beforeSelection.height, 44);
        expect(tester.getRect(find.text('取消')).right, toolbar.right);
      }
      final divider = find.descendant(
        of: batchBar,
        matching: find.byType(VerticalDivider),
      );
      expect(tester.getSize(divider), const Size(1, 14));
      final colors = (dark ? noraDarkTokens : noraLightTokens).colors;
      expect(
        tester.widget<VerticalDivider>(divider).color,
        dark ? colors.hairlineStrong : const Color(0xFFE5E7EB),
      );
      expect(find.text('未选择'), findsNothing);
      expect(
        find.descendant(
          of: batchBar,
          matching: find.byType(NoraLiquidGlassSurface),
        ),
        findsNothing,
      );
      final actions = [
        find.widgetWithText(TextButton, '下载'),
        find.widgetWithText(TextButton, '移除'),
      ];
      for (final action in actions) {
        final button = tester.widget<TextButton>(action);
        expect(button.onPressed, isNull);
        expect(
          button.style!.foregroundColor!.resolve({WidgetState.disabled}),
          colors.textTertiary,
        );
      }

      final selectAllCircle = find.descendant(
        of: batchBar,
        matching: find.byIcon(Icons.radio_button_unchecked_rounded),
      );
      final songCircle = find.descendant(
        of: find.byType(TrackRow).first,
        matching: find.byIcon(Icons.radio_button_unchecked_rounded),
      );
      expect(tester.getTopLeft(selectAllCircle).dx - beforeSelection.left, 17);
      expect(
        tester.getTopLeft(selectAllCircle).dx,
        tester.getTopLeft(songCircle).dx,
      );
      expect(tester.getSize(selectAllCircle), tester.getSize(songCircle));

      await tester.tap(find.text(_tracks.first.title));
      await _pumpTransition(tester);
      expect(find.text('已选 1 首'), findsOneWidget);
      await tester.tap(selectAllCircle);
      await _pumpTransition(tester);
      expect(find.text('已选 3 首'), findsOneWidget);
      expect(find.text('全选'), findsNothing);
      expect(find.byTooltip('十面埋伏 更多操作'), findsNothing);
      if (size.width >= 360 && scale < 2) {
        expect(tester.getRect(batchBar), beforeSelection);
        expect(tester.getRect(find.byType(TrackRow).first).top, firstRow.top);
      }
      for (final (action, glyph, color) in [
        (actions[0], Icons.download_rounded, colors.textPrimary),
        (actions[1], Icons.delete_outline_rounded, colors.danger),
      ]) {
        final button = tester.widget<TextButton>(action);
        expect(button.onPressed, isNotNull);
        expect(button.style!.foregroundColor!.resolve({}), color);
        final icon = find.descendant(of: action, matching: find.byIcon(glyph));
        expect(
          tester.widget<Icon>(icon).color ??
              IconTheme.of(tester.element(icon)).color,
          color,
        );
      }
      await tester.tap(find.text('已选 3 首'));
      await _pumpTransition(tester);
      expect(find.text('全选'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await _pumpTransition(tester);
      expect(batchBar, findsNothing);
      expect(find.text('播放全部'), findsOneWidget);
      expect(find.text('随机播放'), findsOneWidget);
      expect(manageFinder, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('preserves playback and song menu entry points', (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final unavailable = _track('未匹配曲目', platform: 'import_unavailable');
    final player = await _pumpPlaylist(
      tester,
      _imported([..._tracks, unavailable]),
      dark: false,
      textScale: 1,
    );
    expect(find.text('4 首 · ≥10分'), findsOneWidget);
    expect(find.byTooltip('未匹配曲目 更多操作'), findsNothing);
    await tester.tap(find.text('播放全部'));
    expect(player.lastQueue, orderedEquals(_tracks));
    await tester.tap(find.text('随机播放'));
    expect(player.lastQueue, unorderedEquals(_tracks));
    await tester.tap(find.text('走在冷风中'));
    expect(player.lastQueue, orderedEquals(_tracks));
    await tester.tap(find.byTooltip('十面埋伏 更多操作'));
    await tester.pumpAndSettle();
    final songMenu = find.byType(CatalogTrackActions);
    expect(songMenu, findsOneWidget);
    Navigator.of(tester.element(songMenu)).pop();
    await tester.pumpAndSettle();

    await tester.longPress(find.text('走在冷风中'));
    await tester.pumpAndSettle();
    expect(find.text('已选 1 首'), findsOneWidget);
    expect(find.text('播放全部'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, '移除'));
    await tester.pumpAndSettle();
    expect(find.text('移除歌曲？'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'anchors the playlist menu in the ${dark ? 'dark' : 'light'} theme',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = dark
            ? const Size(320, 568)
            : const Size(375, 812);
        tester.view.padding = const FakeViewPadding(top: 44, bottom: 34);
        addTearDown(tester.view.reset);
        final playlist = _imported(_tracks);
        await _pumpPlaylist(
          tester,
          playlist,
          dark: dark,
          textScale: dark ? 2 : 1,
          disableAnimations: dark,
          library: _Library(playlist, syncing: dark),
        );

        final more = find.byTooltip('更多操作');
        final sync = find.text('手动同步');
        final select = find.text('批量选择');
        final delete = find.text('删除歌单');
        final surface = find.ancestor(
          of: sync,
          matching: find.byType(NoraLiquidGlassSurface),
        );
        final scale = find.ancestor(
          of: surface,
          matching: find.byType(ScaleTransition),
        );
        await tester.tap(more);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        if (dark) {
          expect(scale, findsNothing);
          expect(find.text('正在同步歌单…'), findsOneWidget);
          final syncButton = find.ancestor(
            of: sync,
            matching: find.byType(InkWell),
          );
          expect(tester.widget<InkWell>(syncButton).onTap, isNull);
        } else {
          final transition = tester.widget<ScaleTransition>(scale);
          expect(transition.alignment, Alignment.topRight);
          expect(transition.scale.value, inExclusiveRange(0.94, 1.0));
        }
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(
          ModalRoute.of(tester.element(sync))!.barrierColor,
          Colors.transparent,
        );
        expect(tester.getRect(surface).width, 228);
        expect(
          tester.getTopRight(surface),
          tester.getBottomRight(more) + const Offset(0, 8),
        );
        expect(
          tester.widget<NoraLiquidGlassSurface>(surface).borderRadius,
          const BorderRadius.all(Radius.circular(14)),
        );
        final tokens = dark ? noraDarkTokens : noraLightTokens;
        expect(
          tester.widget<Text>(select).style!.color,
          tokens.colors.textPrimary,
        );
        expect(
          tester
              .widget<Icon>(find.byIcon(CupertinoIcons.arrow_2_circlepath))
              .color,
          dark ? tokens.colors.textSecondary : tokens.colors.textPrimary,
        );
        expect(
          tester.getCenter(find.byIcon(CupertinoIcons.text_badge_checkmark)).dx,
          greaterThan(tester.getCenter(select).dx),
        );
        final danger = CupertinoDynamicColor.resolve(
          CupertinoColors.destructiveRed,
          tester.element(delete),
        );
        expect(tester.widget<Text>(delete).style!.color, danger);
        expect(
          tester.widget<Icon>(find.byIcon(CupertinoIcons.trash)).color,
          danger,
        );

        tester.view.physicalSize = const Size(812, 375);
        tester.view.padding = const FakeViewPadding(
          left: 44,
          right: 25,
          bottom: 21,
        );
        await tester.pumpAndSettle();
        expect(
          tester.getTopRight(surface),
          tester.getBottomRight(more) + const Offset(0, 8),
        );
        expect(tester.getRect(surface).bottom, lessThan(375 - 21));
        final back = find.byTooltip('返回');
        await tester.tapAt(tester.getCenter(back.last));
        await tester.pumpAndSettle();
        expect(surface, findsNothing);
        expect(find.byType(LibraryPlaylistDetailPage), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'runs the existing sync and batch selection from the anchored menu',
    (tester) async {
      final playlist = _imported(_tracks);
      final library = _Library(playlist);
      await _pumpPlaylist(
        tester,
        playlist,
        dark: false,
        textScale: 1,
        library: library,
      );
      final more = find.byTooltip('更多操作');

      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('手动同步'));
      await tester.pumpAndSettle();
      expect(library.syncRequests, [playlist.id]);
      expect(find.text('已同步 3 首歌曲'), findsOneWidget);

      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('批量选择'));
      await tester.pumpAndSettle();
      expect(find.text('批量选择'), findsNothing);
      expect(find.text('已选 1 首'), findsOneWidget);
      expect(
        tester.widget<TrackRow>(find.byType(TrackRow).first).selected,
        isTrue,
      );
    },
  );

  testWidgets('closes the menu before confirming playlist deletion', (
    tester,
  ) async {
    final playlist = _imported(_tracks);
    final library = _Library(playlist);
    await _pumpPlaylist(
      tester,
      playlist,
      dark: false,
      textScale: 1,
      disableAnimations: false,
      library: library,
    );
    final more = find.byTooltip('更多操作');
    final confirmation = find.text('删除歌单？');
    for (final confirm in [false, true]) {
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除歌单'));
      await tester.pump();
      expect(confirmation, findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('删除歌单'), findsNothing);
      expect(confirmation, findsOneWidget);
      expect(library.deleteRequests, isEmpty);
      await tester.tap(find.text(confirm ? '删除' : '取消'));
      await tester.pumpAndSettle();
      expect(confirmation, findsNothing);
    }
    expect(library.deleteRequests, [playlist.id]);
    expect(find.byType(LibraryPlaylistDetailPage), findsNothing);
  });
}
