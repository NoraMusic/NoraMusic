import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/catalog.dart';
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
  void playQueuedTrack(String id) {
    state = state.copyWith(
      currentTrack: state.queue.firstWhere((track) => track.id == id),
    );
  }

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
  TextScaler? textScaler,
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
            textScaler: textScaler,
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
  for (final scenario in [
    (
      label: 'portrait',
      size: const Size(390, 844),
      dark: false,
      textScale: 1.0,
    ),
    (
      label: 'large text in landscape',
      size: const Size(667, 375),
      dark: true,
      textScale: 2.0,
    ),
  ]) {
    testWidgets(
      'queue sheet centers the current track on open (${scenario.label})',
      (tester) async {
        await tester.binding.setSurfaceSize(scenario.size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final date = DateTime.utc(2026);
        final queue = List.generate(200, (index) {
          final track = Track(
            key: SongKey(
              sourceCode: SourceCode.kw,
              remoteSongId: 'queue-$index',
            ),
            title: '歌曲 ${index + 1}',
            artists: const [ArtistRef(name: '歌手')],
            sourceLabel: 'kw',
            createdAt: date,
            updatedAt: date,
          );
          return PlaybackQueueItem(track: track);
        });
        final player = _TestPlayer(
          PlayerState(queue: queue, currentTrack: queue[28]),
        );
        await tester.pumpWidget(
          _wrapHost(
            dark: scenario.dark,
            player: player,
            disableMotion: scenario.dark,
            textScaler: TextScaler.linear(scenario.textScale),
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showQueueSheet(context),
                child: const Text('open_queue'),
              ),
            ),
          ),
        );

        final list = find.byType(ListView);
        final scrollable = find.descendant(
          of: list,
          matching: find.byType(Scrollable),
        );
        ScrollPosition position() =>
            tester.state<ScrollableState>(scrollable).position;
        Future<double> openQueue() async {
          await tester.tap(find.text('open_queue'));
          await tester.pump();
          final firstOffset = position().pixels;
          await tester.pumpAndSettle();
          return firstOffset;
        }

        Future<void> closeQueue() async {
          Navigator.of(tester.element(list)).pop();
          await tester.pumpAndSettle();
        }

        final openingOffset = await openQueue();
        final currentRow = find.ancestor(
          of: find.text(queue[28].title),
          matching: find.byType(GlassCard),
        );
        expect(position().pixels, openingOffset);
        expect(
          tester.getCenter(currentRow).dy,
          closeTo(tester.getCenter(list).dy, 0.01),
        );

        await tester.drag(list, const Offset(0, -96));
        await tester.pumpAndSettle();
        final manualOffset = position().pixels;
        expect(manualOffset, greaterThan(openingOffset));
        player.playQueuedTrack(queue.first.id);
        await tester.pump();
        expect(position().pixels, manualOffset);

        await closeQueue();
        expect(await openQueue(), 0);
        await tester.tap(find.text(queue.first.title));
        await tester.pumpAndSettle();
        expect(list, findsNothing);

        player.playQueuedTrack(queue.last.id);
        expect(await openQueue(), position().maxScrollExtent);
        expect(find.text(queue.last.title).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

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

  testWidgets('save dialog keyboard keeps the queue anchored', (tester) async {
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
    'player menu morphs its glass and slides between options and comments',
    (tester) async {
      const size = Size(375, 667);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);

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
      await tester.pump(MotionDurations.playerOptionsEnter ~/ 2);
      final moreSurface = find.ancestor(
        of: find.text('播放选项'),
        matching: find.byType(BackdropFilter),
      );
      expect(tester.getRect(moreSurface).bottom, greaterThan(size.height));
      await tester.pumpAndSettle();

      final moreClip = find.ancestor(
        of: moreSurface,
        matching: find.byType(ClipRRect),
      );
      expect(
        tester.widget<ClipRRect>(moreClip).borderRadius,
        const BorderRadius.vertical(top: Radius.circular(28)),
      );
      final moreRect = tester.getRect(moreSurface);
      final glass = tester.element(moreSurface);
      final menu = find.text('播放选项');
      final comments = find.text('歌曲评论');
      final menuRoute = ModalRoute.of(tester.element(menu));
      final titleLeft = tester.getTopLeft(menu).dx;
      expect(moreRect.left, 0.0);
      expect(moreRect.right, size.width);
      expect(moreRect.bottom, size.height);
      expect(moreRect.height, closeTo(size.height * 0.92, 0.01));

      await tester.tap(find.text('评论'));
      await tester.pump();
      await tester.pump(MotionDurations.playerOptionsTransition ~/ 3);
      final midRect = tester.getRect(moreSurface);
      final commentsSurface = find.ancestor(
        of: comments,
        matching: find.byType(BackdropFilter),
      );
      expect(tester.element(moreSurface), same(glass));
      expect(tester.element(commentsSurface), same(glass));
      expect(ModalRoute.of(tester.element(comments)), same(menuRoute));
      expect(midRect.bottom, size.height);
      expect(
        midRect.height,
        inExclusiveRange(size.height * 0.72, moreRect.height),
      );
      expect(tester.getTopLeft(menu).dx, lessThan(titleLeft));
      expect(tester.getTopLeft(comments).dx, greaterThan(titleLeft));
      await tester.pumpAndSettle();

      expect(menu, findsNothing);
      expect(tester.element(commentsSurface), same(glass));
      final commentsRect = tester.getRect(commentsSurface);
      expect(commentsRect.left, 0.0);
      expect(commentsRect.right, size.width);
      expect(commentsRect.bottom, size.height);
      expect(commentsRect.height, closeTo(size.height * 0.72, 0.01));

      expect(find.text('91'), findsOneWidget);
      expect(
        tester.getCenter(find.text('91')).dy,
        closeTo(tester.getCenter(comments).dy, 1),
      );
      expect(
        tester.getTopLeft(find.text('牵丝戏')).dy,
        greaterThan(tester.getTopLeft(comments).dy),
      );
      expect(find.byType(EditableText), findsNothing);
      expect(find.text('暂无热门评论'), findsOneWidget);
      expect(find.text('查看最新评论'), findsOneWidget);
      final segmented = find.byType(
        CupertinoSlidingSegmentedControl<CommentSort>,
      );
      expect(
        tester
            .widget<CupertinoSlidingSegmentedControl<CommentSort>>(segmented)
            .groupValue,
        CommentSort.hot,
      );
      expect(
        find.descendant(
          of: commentsSurface,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is SizedBox && widget.width == 36 && widget.height == 4,
          ),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('查看最新评论'));
      await tester.pump();
      expect(player.requestedCommentSorts, [CommentSort.newest]);
      await tester.tap(find.text('最新'));
      await tester.pumpAndSettle();
      expect(player.requestedCommentSorts, [
        CommentSort.newest,
        CommentSort.newest,
      ]);

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(MotionDurations.playerOptionsTransition ~/ 3);
      expect(tester.getTopLeft(comments).dx, greaterThan(titleLeft));
      expect(tester.getTopLeft(menu).dx, lessThan(titleLeft));
      await tester.pumpAndSettle();
      expect(comments, findsNothing);
      expect(tester.element(moreSurface), same(glass));
      expect(tester.getRect(moreSurface), moreRect);
      expect(ModalRoute.of(tester.element(menu)), same(menuRoute));

      await tester.tap(find.text('评论'));
      await tester.pumpAndSettle();
      final pull = await tester.startGesture(
        Offset(commentsRect.center.dx, commentsRect.top + 16),
      );
      await pull.moveBy(const Offset(0, 24));
      await pull.moveBy(Offset(0, commentsRect.height * 0.4));
      await pull.up();
      await tester.pumpAndSettle();
      expect(comments, findsNothing);
      expect(menu, findsNothing);
      expect(menuRoute!.isActive, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact panes and full-screen destinations return to one menu', (
    tester,
  ) async {
    const size = Size(390, 844);
    const insets = FakeViewPadding(top: 47, bottom: 34);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.padding = insets;
    tester.view.viewPadding = insets;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final source = const ActiveSourceState.idle()
        .beginActivation(
          scriptId: SourceScriptId('00000000-0000-0000-0000-000000000000'),
          scriptSha256: 'test',
        )
        .handshakeSucceeded(
          capabilities: {
            SourceCode.kw: const SourceCapability(
              qualities: {'128k', '320k', 'flac', 'flac24bit'},
            ),
          },
          at: DateTime.utc(2026),
        );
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
              playerMenuTransition: entry.key == '/drive-mode'
                  ? NoraPlayerMenuTransition.drive
                  : NoraPlayerMenuTransition.parallax,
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
            (_, _) => SourceManagerState(active: source),
          ),
        ],
        child: MaterialApp.router(
          theme: ThemeData(extensions: [noraLightTokens]),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('open_more'));
    await tester.pumpAndSettle();
    final menu = find.text('播放选项');
    final menuRoute = ModalRoute.of(tester.element(menu))!;
    final stage = find.ancestor(
      of: menu,
      matching: find.byType(BackdropFilter),
    );
    final glass = tester.element(stage);
    final menuRect = tester.getRect(stage);

    for (final (label, destination, heightFactor) in const [
      ('投屏播放', '扫描设备', 0.31),
      ('下载', '选择下载音质', null),
      ('音效', 'Effects destination', null),
      ('歌曲信息', 'Song info destination', null),
      ('驾驶模式', 'Drive destination', null),
    ]) {
      final option = find.text(label);
      await tester.ensureVisible(option);
      await tester.tap(option);
      await tester.pump();
      await tester.pump(MotionDurations.micro ~/ 2);
      final result = find.text(destination);
      expect(result, findsOneWidget, reason: label);
      expect(menuRoute.isActive, isTrue, reason: label);
      expect(menuRoute.animation!.isCompleted, isTrue, reason: label);
      final destinationRoute = ModalRoute.of(tester.element(result));
      if (heightFactor != null || label == '下载') {
        final surface = find.ancestor(
          of: result,
          matching: find.byType(BackdropFilter),
        );
        expect(tester.element(surface), same(glass));
        expect(destinationRoute, same(menuRoute));
        expect(tester.getRect(surface).bottom, closeTo(size.height, 0.01));
        await tester.pumpAndSettle();
        if (heightFactor != null) {
          expect(
            tester.getRect(surface).height,
            closeTo(size.height * heightFactor, 0.01),
          );
        } else {
          for (final quality in [
            '自动 · Hi-Res 24bit',
            '标准 128k',
            '高品 320k',
            '无损 FLAC',
            'Hi-Res 24bit',
          ]) {
            expect(find.text(quality).hitTestable(), findsOneWidget);
          }
          final lastQuality = find.text('Hi-Res 24bit');
          expect(
            tester.getRect(lastQuality).bottom,
            lessThan(size.height - insets.bottom),
          );

          const landscape = Size(812, 375);
          const landscapeInsets = FakeViewPadding(
            left: 44,
            right: 44,
            bottom: 21,
          );
          tester.view.physicalSize = landscape;
          tester.view.padding = landscapeInsets;
          tester.view.viewPadding = landscapeInsets;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          await tester.pumpAndSettle();
          expect(lastQuality.hitTestable(), findsNothing);
          await tester.ensureVisible(lastQuality);
          expect(lastQuality.hitTestable(), findsOneWidget);
          expect(
            tester.getRect(lastQuality).bottom,
            lessThan(landscape.height - landscapeInsets.bottom),
          );

          tester.view.physicalSize = size;
          tester.view.padding = insets;
          tester.view.viewPadding = insets;
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          await tester.pumpAndSettle();
        }
      } else {
        expect(observer.previousRoutes[destinationRoute], same(menuRoute));
        if (label == '驾驶模式') {
          expect(
            destinationRoute!.transitionDuration,
            MotionDurations.playerDriveTransition,
          );
          expect(tester.getRect(stage), menuRect);
          expect(tester.getTopLeft(result).dy, greaterThan(0));
        } else {
          expect(
            destinationRoute!.transitionDuration,
            MotionDurations.playerMenuPush,
          );
          expect(tester.getRect(stage).left, lessThan(menuRect.left));
          expect(tester.getTopLeft(result).dx, greaterThan(0));
        }
        await tester.pumpAndSettle();
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(result, findsNothing, reason: label);
      expect(menuRoute.isCurrent, isTrue, reason: label);
      expect(tester.element(stage), same(glass));
      expect(tester.getRect(stage), menuRect);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('playlist dialog scales over the menu and preserves it on save', (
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
    await tester.pump();
    final cancel = find.text('取消');
    final route = ModalRoute.of(tester.element(cancel))!;
    expect(route.transitionDuration, MotionDurations.playerPlaylistDialog);
    final dialogScale = find.ancestor(
      of: cancel,
      matching: find.byType(ScaleTransition),
    );
    expect(
      tester.widget<ScaleTransition>(dialogScale).scale.value,
      closeTo(0.88, 0.01),
    );
    await tester.pumpAndSettle();
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(menuRoute.isCurrent, isTrue);
    expect(library.playlists.single.tracks, isEmpty);

    await tester.tap(add);
    await tester.pumpAndSettle();
    final playlist = find.text(playlistTitle);
    final dialogRoute = ModalRoute.of(tester.element(playlist))!;
    await tester.tap(playlist);
    await tester.pump();
    await tester.pump(MotionDurations.playerPlaylistDialog ~/ 2);
    expect(dialogRoute.animation!.status, AnimationStatus.reverse);
    expect(menuRoute.animation!.status, AnimationStatus.completed);
    await tester.pumpAndSettle();

    expect(menu, findsOneWidget);
    expect(menuRoute.isCurrent, isTrue);
    expect(library.playlists.single.tracks, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reduced motion switches pages immediately and the scrim closes both',
    (tester) async {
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
      await tester.pump();
      final comments = ModalRoute.of(tester.element(find.text('歌曲评论')))!;
      expect(comments, same(menuRoute));
      await tester.pumpAndSettle();
      expect(find.text('播放选项'), findsNothing);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('歌曲评论'), findsNothing);
      expect(find.text('播放选项'), findsNothing);
      expect(menuRoute.isActive, isFalse);
    },
  );
}
