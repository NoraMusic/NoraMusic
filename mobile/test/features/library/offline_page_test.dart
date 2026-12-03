import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/application/offline_library.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/library/presentation/offline_page.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/tokens/profile_tokens.dart';

import '../player/playback_test_support.dart' show MemorySecrets;

class _Library extends LibraryNotifier {
  @override
  PageState<void> build() => const PageContent(null);
}

class _OfflinePlayer extends PlayerNotifier {
  List<Track> queue = [];
  bool offline = false;

  @override
  PlayerState build() => const PlayerState();

  @override
  Future<void> playCatalogQueue(
    List<Track> tracks, {
    Track? startTrack,
    bool offlineOnly = false,
  }) async {
    queue = tracks;
    offline = offlineOnly;
    state = state.copyWith(catalogTrack: startTrack ?? tracks.first);
  }
}

Track _track(
  String title,
  String artist, {
  SourceCode source = SourceCode.kw,
}) => Track(
  key: SongKey(sourceCode: source, remoteSongId: title),
  title: title,
  artists: [ArtistRef(name: artist)],
  sourceLabel: source.value,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  final download = _track('下载样本', '下载歌手', source: SourceCode.local);
  final cache = _track('缓存样本', 'DJ 示例');
  final entries = [
    OfflineTrack(
      download,
      file: LocalAudioFile(
        track: download,
        path: '/unused/sample.mp3',
        origin: LocalAudioOrigin.download,
      ),
    ),
    OfflineTrack(cache),
    for (var i = 1; i <= 16; i++) OfflineTrack(_track('缓存 $i', '示例歌手')),
  ];

  Future<_OfflinePlayer> pumpPage(
    WidgetTester tester, {
    required Size size,
    required bool dark,
    double scale = 1,
    String startAt = '/library/offline',
    List<OfflineTrack>? removed,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.reset);
    final router = AppRouter.create(initialLocation: startAt);
    addTearDown(router.dispose);
    final player = _OfflinePlayer();
    final tokens = dark ? noraDarkTokens : noraLightTokens;
    final available = entries.toList();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerProvider.overrideWith(() => player),
          libraryProvider.overrideWith(_Library.new),
          if (startAt == '/profile')
            cloudRepositoryProvider.overrideWith((ref) {
              final cloud =
                  CloudRepository(
                      CloudStore(NativeDatabase.memory()),
                      MemorySecrets(),
                    )
                    ..session = {}
                    ..account = {'email': 'Nora QA@example.test'};
              ref.onDispose(cloud.dispose);
              return cloud;
            }),
          offlineInventoryProvider.overrideWith(
            (ref) async => available.toList(),
          ),
          offlineTrackRemovalProvider.overrideWith(
            (ref) => (selected) async {
              removed?.addAll(selected);
              available.removeWhere(selected.contains);
              ref.invalidate(offlineInventoryProvider);
              return 0;
            },
          ),
          catalogArtworkProvider.overrideWith((ref, request) => null),
          localAudioTagsProvider.overrideWith((ref, file) async => null),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return player;
  }

  Finder filter(String label) => find.ancestor(
    of: find.textContaining(label),
    matching: find.byType(TextButton),
  );
  final list = find.descendant(
    of: find.byType(OfflinePage),
    matching: find.byType(CustomScrollView),
  );

  testWidgets(
    'opens the merged page from the profile grid and scopes playback to each filter',
    (tester) async {
      final removed = <OfflineTrack>[];
      final player = await pumpPage(
        tester,
        size: const Size(360, 800),
        dark: false,
        startAt: '/profile',
        removed: removed,
      );
      expect(find.text('Nora QA'), findsOneWidget);
      expect(find.text('会员'), findsOneWidget);
      expect(find.text('已登录'), findsOneWidget);
      expect(find.text('18 首离线'), findsOneWidget);
      expect(find.text('我的歌单'), findsOneWidget);
      final cards = [
        for (final title in ['我的收藏', '最近播放', '离线与本地', '一起听'])
          tester.getRect(
            find.ancestor(
              of: find.text(title),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is SizedBox &&
                    widget.height == NoraProfileTokens.shortcutHeight,
              ),
            ),
          ),
      ];
      expect(cards.map((rect) => rect.size), everyElement(const Size(154, 74)));
      expect(cards[0].top, cards[1].top);
      expect(cards[2].top, cards[3].top);
      expect(cards[1].left - cards[0].right, 12);
      expect(cards[2].top - cards[0].bottom, 12);
      expect(cards[0].left, cards[2].left);
      expect(cards[1].left, cards[3].left);

      await tester.tap(find.text('离线与本地'));
      await tester.pumpAndSettle();
      expect(find.text('共 18 首离线歌曲'), findsOneWidget);
      expect(find.text('离线播放不耗流量'), findsOneWidget);
      expect(find.text('发现'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(DownloadedMark), findsNothing);

      expect(filter('全部'), findsOneWidget);
      expect(filter('本地'), findsNothing);
      expect(find.text('从文件导入'), findsNothing);
      expect(find.text(download.title), findsOneWidget);
      expect(find.text(cache.title), findsOneWidget);

      await tester.tap(filter('已下载'));
      await tester.pumpAndSettle();
      expect(find.text(cache.title), findsNothing);
      expect(find.text(download.title), findsOneWidget);
      await tester.tap(find.text('播放全部'));
      await tester.pumpAndSettle();
      expect(player.queue, [download]);
      expect(player.offline, isTrue);
      expect(find.byType(GlobalPlayerBar), findsOneWidget);

      await tester.tap(filter('缓存'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('随机播放'));
      await tester.pumpAndSettle();
      expect(
        player.queue,
        unorderedEquals(entries.skip(1).map((entry) => entry.track)),
      );
      expect(player.offline, isTrue);

      await tester.tap(find.byTooltip('搜索离线歌曲'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'dj');
      await tester.pumpAndSettle();
      expect(find.byType(TrackRow), findsOneWidget);
      await tester.enterText(find.byType(TextField), '缓存样本');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TrackRow, cache.title), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('共 18 首离线歌曲'), findsOneWidget);

      await tester.tap(find.byTooltip('${cache.title} 更多操作'));
      await tester.pumpAndSettle();
      expect(find.text('加入歌单'), findsOneWidget);
      await tester.tap(find.text('删除播放缓存'));
      await tester.pumpAndSettle();
      expect(find.text('移除离线歌曲？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(removed, isEmpty);

      await tester.tap(find.byTooltip('更多管理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('批量管理'));
      await tester.pumpAndSettle();
      expect(find.text('播放全部'), findsNothing);
      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      expect(find.text('已选 17 首'), findsOneWidget);
      await tester.tap(find.text('移除离线'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '移除'));
      await tester.pumpAndSettle();
      expect(removed, entries.skip(1));
      expect(find.text('共 1 首离线歌曲'), findsOneWidget);
      expect(find.text('暂无播放缓存'), findsOneWidget);

      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.text('发现'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (size, scale) in [
    (const Size(320, 740), 2.0),
    (const Size(800, 440), 1.35),
  ]) {
    testWidgets(
      'keeps the last row and filter labels visible at $size, ${scale}x',
      (tester) async {
        await pumpPage(tester, size: size, dark: true, scale: scale);
        expect(find.text('共 18 首离线歌曲'), findsOneWidget);
        final downloadBadge = find.descendant(
          of: find.widgetWithText(TrackRow, download.title),
          matching: find.text('已下载'),
        );
        expect(
          tester.renderObject<RenderParagraph>(downloadBadge).didExceedMaxLines,
          isFalse,
        );
        final playAllBottom = tester.getBottomLeft(find.text('播放全部')).dy;
        expect(
          playAllBottom,
          lessThan(tester.getTopLeft(filter('缓存')).dy),
        );
        await tester.tap(find.text('播放全部'));
        await tester.pumpAndSettle();
        final controller = tester.widget<CustomScrollView>(list).controller!;
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();
        final row = tester.getRect(find.widgetWithText(TrackRow, '缓存 16'));
        final miniPlayer = tester.getRect(find.byType(GlobalPlayerBar));
        expect(row.bottom, lessThan(miniPlayer.top));
        expect(miniPlayer.bottom, lessThan(size.height - 24));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'supports unified hero, filter, search, anchored menu and batch removal',
    (tester) async {
      final removed = <OfflineTrack>[];
      final player = await pumpPage(
        tester,
        size: const Size(375, 812),
        dark: false,
        removed: removed,
      );

      expect(find.text('共 18 首离线歌曲'), findsOneWidget);
      expect(find.text('离线播放不耗流量'), findsOneWidget);
      expect(find.text('按歌名排序'), findsOneWidget);

      await tester.tap(filter('已下载'));
      await tester.pumpAndSettle();
      expect(find.text(cache.title), findsNothing);
      expect(find.text(download.title), findsOneWidget);
      await tester.tap(find.text('播放全部'));
      await tester.pumpAndSettle();
      expect(player.queue, [download]);
      expect(player.offline, isTrue);

      await tester.tap(filter('缓存'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('随机播放'));
      await tester.pumpAndSettle();
      expect(
        player.queue,
        unorderedEquals(entries.skip(1).map((entry) => entry.track)),
      );
      expect(player.offline, isTrue);

      await tester.tap(find.byTooltip('搜索离线歌曲'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'dj');
      await tester.pumpAndSettle();
      expect(find.byType(TrackRow), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);

      await tester.tap(find.byTooltip('${cache.title} 更多操作'));
      await tester.pumpAndSettle();
      expect(find.text('加入歌单'), findsOneWidget);
      await tester.tap(find.text('删除播放缓存'));
      await tester.pumpAndSettle();
      expect(find.text('移除离线歌曲？'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(removed, isEmpty);

      await tester.tap(find.byTooltip('更多管理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('已下载优先'));
      await tester.pumpAndSettle();
      expect(find.text('已下载优先'), findsOneWidget);

      await tester.tap(find.byTooltip('更多管理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('批量管理'));
      await tester.pumpAndSettle();
      expect(find.text('播放全部'), findsNothing);
      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      expect(find.text('已选 17 首'), findsOneWidget);
      await tester.tap(find.text('移除离线'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '移除'));
      await tester.pumpAndSettle();
      expect(removed, unorderedEquals(entries.skip(1)));
      expect(find.text('共 1 首离线歌曲'), findsOneWidget);
      expect(find.text('暂无播放缓存'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
