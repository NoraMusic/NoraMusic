import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/presentation/room_pages.dart';
import 'package:noramusic/features/together/presentation/room_widgets.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';

Track song(String id, String title, {String source = 'wy'}) => Track(
  key: SongKey(sourceCode: SourceCode(source), remoteSongId: id),
  title: title,
  artists: const [ArtistRef(name: '测试歌手')],
  sourceLabel: source,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

final favorite = song('1', '收藏的歌曲');
final playlistSong = song('2', '歌单里的歌曲');
final local = song('3', '本地录音', source: 'local');

class TestPlayer extends PlayerNotifier {
  @override
  PlayerState build() => PlayerState(
    favorites: {favorite.key.toString(), local.key.toString()},
    favoriteCatalogTracks: {
      favorite.key.toString(): favorite,
      local.key.toString(): local,
    },
  );
}

class TestLibrary extends LibraryNotifier {
  @override
  PageState<void> build() => const PageContent(null);
  @override
  List<LibraryPlaylist> get playlists => [
    LibraryPlaylist(id: 'p1', title: '通勤歌单', tracks: [playlistSong]),
    const LibraryPlaylist(id: 'p2', title: '空歌单'),
  ];
}

class TestHub extends RoomHubNotifier {
  @override
  RoomHubState build() => const RoomHubState();
}

class TestSettings extends SettingsNotifier {
  @override
  AppSettings build() => const AppSettings();
}

Future<void> mount(
  WidgetTester tester, {
  bool dark = false,
  double scale = 1,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerProvider.overrideWith(TestPlayer.new),
        libraryProvider.overrideWith(TestLibrary.new),
        roomHubProvider.overrideWith(TestHub.new),
        settingsProvider.overrideWith(TestSettings.new),
        catalogArtworkProvider.overrideWith(
          (ref, request) => request.track.coverUrl,
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(
          extensions: [dark ? noraDarkTokens : NoraTokens.lightFallback],
        ),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              size: tester.view.physicalSize,
              textScaler: TextScaler.linear(scale),
            ),
            child: const RoomSongPicker(roomId: 'test-room'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('upgrades platform cover URLs to HTTPS for Android image loading', () {
    expect(
      roomArtworkUrl('http://p1.music.126.net/cover.jpg'),
      'https://p1.music.126.net/cover.jpg',
    );
    expect(
      roomArtworkUrl('http://img4.kuwo.cn/cover.jpg'),
      'https://img4.kuwo.cn/cover.jpg',
    );
    expect(
      roomArtworkUrl('https://example.com/cover.jpg'),
      'https://example.com/cover.jpg',
    );
  });

  testWidgets(
    'defaults to favorites, filters songs and disables local requests',
    (tester) async {
      await mount(tester);
      expect(find.text('收藏的歌曲'), findsNothing);
      await tester.tap(find.text('我的收藏'));
      await tester.pumpAndSettle();
      expect(find.text('收藏的歌曲'), findsOneWidget);
      expect(find.byTooltip('本地歌曲暂不支持一起听'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '不存在');
      await tester.pump();
      expect(find.text('没有找到匹配的歌曲'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '测试歌手');
      await tester.pump();
      expect(find.text('收藏的歌曲'), findsOneWidget);
    },
  );

  testWidgets(
    'opens a playlist found by title, requests a song, and returns to playlists',
    (tester) async {
      await mount(tester);
      await tester.tap(find.text('我的歌单'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '通勤');
      await tester.pump();
      expect(find.text('空歌单'), findsNothing);
      await tester.tap(find.text('通勤歌单'));
      await tester.pumpAndSettle();
      expect(find.text('歌单里的歌曲'), findsOneWidget);
      await tester.tap(find.byTooltip('点歌：歌单里的歌曲'));
      await tester.pumpAndSettle();
      // Uses the room submit path; a closed session is handled by the existing UI.
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('返回我的歌单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('空歌单'));
      await tester.pumpAndSettle();
      expect(find.text('这个歌单还没有歌曲'), findsOneWidget);
    },
  );

  for (final dark in [false, true]) {
    for (final size in [const Size(375, 812), const Size(1024, 768)]) {
      testWidgets('renders picker dark=$dark size=$size with enlarged text', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await mount(tester, dark: dark, scale: 2);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('我的歌单'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
