import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/playlist/presentation/playlist_detail_page.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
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

Widget _wrap({required bool dark, double textScale = 1.0}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  return ProviderScope(
    overrides: [
      musicCatalogRepositoryProvider.overrideWithValue(
        _FakePlaylistRepository(),
      ),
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
      home: const PlaylistDetailPage(playlistId: 'kw:123'),
    ),
  );
}

void main() {
  testWidgets(
    'renders playlist hero, omits redundant source tags, and toggles multi-select',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_wrap(dark: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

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
