import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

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
}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  return ProviderScope(
    overrides: [
      playerProvider.overrideWith(() => player),
    ],
    child: MaterialApp(
      theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(padding: padding, viewPadding: padding),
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

  testWidgets(
    'player more sheet dismisses before opening flush comments sheet with empty hot comments guidance',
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
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showNoraSheet(
                context,
                fullBleed: true,
                child: const PlayerMoreSheet(),
              ),
              child: const Text('open_more'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open_more'));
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
}
