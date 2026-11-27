import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_state.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/tokens/motion_tokens.dart';

class _PushObserver extends NavigatorObserver {
  final previousRoutes = <Route<dynamic>, Route<dynamic>?>{};

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    previousRoutes[route] = previousRoute;
  }
}

class _TestPlayer extends PlayerNotifier {
  _TestPlayer(this._initial);

  final PlayerState _initial;
  final List<CommentSort?> requestedCommentSorts = [];

  @override
  PlayerState build() => _initial;

  @override
  Future<void> loadCommentsOnOpen() async {}

  @override
  Future<void> loadComments({
    CommentSort? sort,
    bool forceRefresh = false,
  }) async {
    requestedCommentSorts.add(sort);
  }
}

PlayerState _samplePlayerState() {
  final track1 = Track(
    key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 't1'),
    title: '牵丝戏',
    artists: const [ArtistRef(name: '银临&Aki阿杰')],
    duration: const Duration(minutes: 4),
    sourceLabel: 'kw',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
  final track2 = Track(
    key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 't2'),
    title: '唐人恋曲',
    artists: const [ArtistRef(name: '小唐人')],
    duration: const Duration(minutes: 3, seconds: 40),
    sourceLabel: 'kw',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
  final item1 = PlaybackQueueItem(track: track1, catalogTrack: track1);
  final item2 = PlaybackQueueItem(track: track2, catalogTrack: track2);
  return PlayerState(
    currentTrack: item1,
    catalogTrack: track1,
    catalogTracks: {item1.id: track1, item2.id: track2},
    queue: [item1, item2],
    isPlaying: true,
    comments: CommentsDocument(
      trackKey: track1.key,
      items: const [],
      total: 91,
      sort: CommentSort.hot,
      fetchedAt: DateTime.utc(2026),
    ),
  );
}

Widget _wrapHost({
  required bool dark,
  required _TestPlayer player,
  required Widget Function(BuildContext context) builder,
  EdgeInsets padding = EdgeInsets.zero,
  bool disableMotion = false,
}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  return ProviderScope(
    overrides: [playerProvider.overrideWith(() => player)],
    child: MaterialApp(
      theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            padding: padding,
            viewPadding: padding,
            disableAnimations: disableMotion,
          ),
          child: child!,
        );
      },
      home: Scaffold(body: Builder(builder: builder)),
    ),
  );
}

Finder _heavySheetSurface() => find.byWidgetPredicate(
  (widget) =>
      widget is NoraLiquidGlassSurface &&
      widget.intensity == GlassIntensity.heavy,
);

Widget _openMoreButton(BuildContext context) => Center(
  child: FilledButton(
    onPressed: () => showPlayerMoreSheet(context),
    child: const Text('open_more'),
  ),
);

void main() {
  testWidgets(
    'queue sheet renders flush full-width bottom drawer with top-only radius and safe bottom padding',
    (tester) async {
      final scenarios = [
        (
          size: const Size(390, 844),
          padding: const EdgeInsets.only(top: 44, bottom: 24),
          minBottomGap: 36.0,
          dark: false,
        ),
        (
          size: const Size(390, 844),
          padding: EdgeInsets.zero,
          minBottomGap: 20.0,
          dark: true,
        ),
        (
          size: const Size(768, 1024),
          padding: const EdgeInsets.only(top: 24, bottom: 20),
          minBottomGap: 32.0,
          dark: false,
        ),
      ];

      for (final scenario in scenarios) {
        await tester.binding.setSurfaceSize(scenario.size);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _wrapHost(
            dark: scenario.dark,
            player: _TestPlayer(_samplePlayerState()),
            padding: scenario.padding,
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showQueueSheet(context),
                child: const Text('open_queue'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open_queue'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        final surfaceFinder = _heavySheetSurface();
        expect(surfaceFinder, findsOneWidget);

        final surface = tester.widget<NoraLiquidGlassSurface>(surfaceFinder);
        expect(
          surface.borderRadius,
          const BorderRadius.vertical(top: Radius.circular(28)),
        );

        final rect = tester.getRect(surfaceFinder);
        expect(rect.left, 0.0);
        expect(rect.right, scenario.size.width);
        expect(rect.bottom, scenario.size.height);

        final lensFinder = find
            .descendant(
              of: surfaceFinder,
              matching: find.byType(LiquidGlassLens),
            )
            .first;
        final lens = tester.widget<LiquidGlassLens>(lensFinder);
        expect(lens.style.shape?.cornerRadius, 28.0);
        expect(tester.getRect(lensFinder).bottom, scenario.size.height + 28.0);

        expect(find.text('播放队列 '), findsOneWidget);
        expect(find.text('清空'), findsOneWidget);

        final saveButtonFinder = find.widgetWithText(
          NoraSecondaryButton,
          '保存为歌单',
        );
        expect(saveButtonFinder, findsOneWidget);
        final saveButtonRect = tester.getRect(saveButtonFinder);
        expect(
          scenario.size.height - saveButtonRect.bottom,
          greaterThanOrEqualTo(scenario.minBottomGap),
        );
        expect(tester.takeException(), isNull);

        Navigator.of(tester.element(surfaceFinder)).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }
    },
  );

  testWidgets('save dialog keyboard keeps the queue anchored', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      _wrapHost(
        dark: false,
        player: _TestPlayer(_samplePlayerState()),
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () => showQueueSheet(context),
            child: const Text('open_queue'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open_queue'));
    await tester.pump();
    await tester.pump(MotionDurations.modalEnter);
    final queue = find.ancestor(
      of: find.text('播放队列 '),
      matching: _heavySheetSurface(),
    );
    final queueRect = tester.getRect(queue);
    await tester.tap(find.text('保存为歌单'));
    await tester.pump();
    await tester.pump(MotionDurations.modalEnter);
    expect(find.byType(TextField), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pump();
    expect(tester.getRect(queue), queueRect);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'player menu hands off to flush comments sheet with empty hot comments guidance',
    (tester) async {
      const size = Size(375, 667);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final player = _TestPlayer(_samplePlayerState());
      await tester.pumpWidget(
        _wrapHost(
          dark: false,
          player: player,
          padding: const EdgeInsets.only(top: 20, bottom: 16),
          builder: _openMoreButton,
        ),
      );

      await tester.tap(find.text('open_more'));
      await tester.pump();
      await tester.pump(MotionDurations.playerEnter ~/ 2);
      expect(
        tester.getRect(_heavySheetSurface()).bottom,
        greaterThan(size.height),
      );
      await tester.pumpAndSettle();

      final moreSurfaceFinder = _heavySheetSurface();
      expect(moreSurfaceFinder, findsOneWidget);
      final moreSurface = tester.widget<NoraLiquidGlassSurface>(
        moreSurfaceFinder,
      );
      expect(
        moreSurface.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(28)),
      );
      final moreRect = tester.getRect(moreSurfaceFinder);
      expect(moreRect.left, 0.0);
      expect(moreRect.right, size.width);
      expect(moreRect.bottom, size.height);
      expect(find.text('播放选项'), findsOneWidget);

      await tester.tap(find.text('评论'));
      await tester.pump();
      await tester.pump(MotionDurations.micro ~/ 2);
      expect(find.text('歌曲评论'), findsNothing);
      await tester.pumpAndSettle();

      expect(find.text('播放选项'), findsNothing);
      final surfaces = _heavySheetSurface();
      expect(surfaces, findsOneWidget);
      final commentsSurface = tester.widget<NoraLiquidGlassSurface>(surfaces);
      expect(
        commentsSurface.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(28)),
      );
      final commentsRect = tester.getRect(surfaces);
      expect(commentsRect.left, 0.0);
      expect(commentsRect.right, size.width);
      expect(commentsRect.bottom, size.height);
      final commentsLensFinder = find
          .descendant(
            of: surfaces,
            matching: find.byType(LiquidGlassLens),
          )
          .first;
      expect(
        tester.widget<LiquidGlassLens>(commentsLensFinder).style.shape?.cornerRadius,
        28.0,
      );
      expect(tester.getRect(commentsLensFinder).bottom, size.height + 28.0);
      expect(commentsRect.height, greaterThanOrEqualTo(432.0));
      expect(commentsRect.height, lessThanOrEqualTo(size.height * 0.75));

      expect(find.text('歌曲评论'), findsOneWidget);
      expect(find.text('共 91 条'), findsOneWidget);
      expect(find.text('暂无热门评论'), findsOneWidget);
      expect(find.text('查看最新评论'), findsOneWidget);

      await tester.tap(find.text('查看最新评论'));
      await tester.pump();
      expect(player.requestedCommentSorts, [CommentSort.newest]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('player destinations replace the menu after its content fades', (
    tester,
  ) async {
    const paths = {
      '/player/effects': 'Effects destination',
      '/drive-mode': 'Drive destination',
      '/song/:trackKey/info': 'Song info destination',
    };
    final observer = _PushObserver();
    final router = GoRouter(
      initialLocation: '/player',
      observers: [observer],
      routes: [
        GoRoute(
          path: '/player',
          builder: (context, _) => Scaffold(body: _openMoreButton(context)),
        ),
        for (final entry in paths.entries)
          GoRoute(
            path: entry.key,
            pageBuilder: (_, state) => NoraCupertinoPage(
              key: state.pageKey,
              slideFromEdge: true,
              fromPlayerMenu: state.extra == NoraPageEntry.playerMenu,
              child: Scaffold(body: Text(entry.value)),
            ),
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerProvider.overrideWith(() => _TestPlayer(_samplePlayerState())),
          sourceManagerProvider.overrideWithBuild(
            (_, _) => const SourceManagerState(),
          ),
        ],
        child: MaterialApp.router(
          theme: ThemeData(extensions: [noraLightTokens]),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final (label, destination) in const [
      ('音效', 'Effects destination'),
      ('驾驶模式', 'Drive destination'),
      ('投屏播放', '扫描设备'),
      ('下载', '选择下载音质'),
      ('歌曲信息', 'Song info destination'),
    ]) {
      await tester.tap(find.text('open_more'));
      await tester.pumpAndSettle();
      final menu = find.text('播放选项');
      final menuRoute = ModalRoute.of(tester.element(menu))!;
      final option = find.text(label);
      await tester.ensureVisible(option);
      await tester.tap(option);
      await tester.pump();
      await tester.pump(MotionDurations.micro ~/ 2);
      final result = find.text(destination);
      expect(result, findsNothing, reason: label);
      expect(menuRoute.isActive, isTrue, reason: label);
      expect(menuRoute.animation!.isCompleted, isTrue, reason: label);
      expect(
        find.ancestor(
          of: menu,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is FadeTransition &&
                widget.opacity.value > 0 &&
                widget.opacity.value < 1,
          ),
        ),
        findsOneWidget,
        reason: label,
      );
      await tester.pumpAndSettle();

      expect(result, findsOneWidget, reason: label);
      final destinationRoute = ModalRoute.of(tester.element(result));
      expect(observer.previousRoutes[destinationRoute], same(menuRoute));
      expect(menuRoute.isActive, isFalse, reason: label);
      Navigator.of(tester.element(result)).pop();
      await tester.pumpAndSettle();
      expect(menu, findsNothing, reason: label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('playlist dialog cancels back to the menu and exits before it', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapHost(
        dark: true,
        player: _TestPlayer(_samplePlayerState()),
        builder: _openMoreButton,
      ),
    );
    final open = find.text('open_more');
    final container = ProviderScope.containerOf(tester.element(open));
    final library = container.read(libraryProvider.notifier);
    const playlistTitle = '转场测试歌单';
    expect(library.createPlaylist(playlistTitle), isTrue);

    await tester.tap(open);
    await tester.pumpAndSettle();
    final menu = find.text('播放选项');
    final menuRoute = ModalRoute.of(tester.element(menu))!;
    final add = find.text('加入歌单');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(menuRoute.isCurrent, isTrue);
    expect(library.playlists.single.tracks, isEmpty);

    await tester.tap(add);
    await tester.pumpAndSettle();
    final playlist = find.text(playlistTitle);
    final dialogRoute = ModalRoute.of(tester.element(playlist))!;
    await tester.tap(playlist);
    await tester.pump();
    await tester.pump(MotionDurations.contentFade ~/ 2);
    expect(dialogRoute.animation!.status, AnimationStatus.reverse);
    expect(menuRoute.animation!.status, AnimationStatus.completed);
    expect(
      find.ancestor(
        of: menu,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is FadeTransition &&
              widget.opacity.value > 0 &&
              widget.opacity.value < 1,
        ),
      ),
      findsOneWidget,
    );
    await tester.pumpAndSettle();

    expect(menu, findsNothing);
    expect(library.playlists.single.tracks, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion removes travel across the comment handoff', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrapHost(
        dark: false,
        player: _TestPlayer(_samplePlayerState()),
        builder: _openMoreButton,
        disableMotion: true,
      ),
    );
    await tester.tap(find.text('open_more'));
    await tester.pump();
    final menuRoute = ModalRoute.of(tester.element(find.text('播放选项')))!;
    expect(menuRoute.transitionDuration, Duration.zero);
    expect(menuRoute.reverseTransitionDuration, Duration.zero);

    await tester.ensureVisible(find.text('评论'));
    await tester.tap(find.text('评论'));
    await tester.pumpAndSettle();
    final comments = ModalRoute.of(tester.element(find.text('歌曲评论')))!;
    expect(comments.transitionDuration, Duration.zero);
    expect(find.text('播放选项'), findsNothing);
  });
}
