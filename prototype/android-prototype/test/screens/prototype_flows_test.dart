import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/router.dart';
import 'package:noramusic/data/mock_data.dart';
import 'package:noramusic/data/models.dart';
import 'package:noramusic/data/real_data.dart';
import 'package:noramusic/main.dart';
import 'package:noramusic/screens/sheets/all_sheets.dart';
import 'package:noramusic/state/app_state.dart';
import 'package:noramusic/widgets/common.dart';

Future<void> boot(
  WidgetTester tester, {
  Size size = const Size(430, 932),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  registerAllSheets();
  await tester.pumpWidget(const NoraApp());
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> finish(WidgetTester tester) async {
  if (appState.playing) appState.togglePlay();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 4));
}

void main() {
  setUp(() {
    router.goTab('discover');
    appState.searchSrc = 'all';
    appState.setPlaybackMode(PlaybackMode.sequential);
  });

  testWidgets('play all from discover queues exactly the displayed playlist', (
    tester,
  ) async {
    final pl = REAL_PLAYLISTS.first;
    router.go('pl-detail', arguments: PlaylistTarget(pl.id));
    await boot(tester);
    final songs = resolveSongs(pl.songIds);
    await tester.tap(find.text('播放全部 (${songs.length})'));
    await tester.pump();
    expect(appState.queue, songs.map((s) => s.id).toList());
    appState.next();
    expect(appState.currentSong, songs[1]);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('playlist search with no matches shows an empty state', (
    tester,
  ) async {
    router.go('search');
    await boot(tester);
    await tester.enterText(find.byType(TextField), 'no_such_playlist_123');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('歌单'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('未找到「no_such_playlist_123」相关歌单'), findsOneWidget);
    expect(find.text(REAL_PLAYLISTS.first.name), findsNothing);
    await finish(tester);
  });

  testWidgets(
    'search artist opens that artist, then an album with matching tracks',
    (tester) async {
      router.go('search');
      await boot(tester);
      await tester.enterText(find.byType(TextField), '陈奕迅');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('歌手'));
      await tester.pump(const Duration(milliseconds: 400));
      final row = find.ancestor(
        of: find.text('陈奕迅'),
        matching: find.byType(Pressable),
      );
      await tester.tap(row.last);
      await tester.pump(const Duration(milliseconds: 400));
      expect(router.current, 'artist');
      expect(router.arguments, '陈奕迅');
      expect(find.text('周杰伦'), findsNothing);
      final album = albumsForArtist('陈奕迅').first;
      final card = find.text(album.name).last;
      await tester.ensureVisible(card);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(card);
      await tester.pump(const Duration(milliseconds: 400));
      expect(router.current, 'album');
      expect((router.arguments as AlbumInfo).artist, '陈奕迅');
      expect(find.text('陈奕迅 ›'), findsOneWidget);
      await tester.tap(find.text('播放全部'));
      await tester.pump();
      expect(appState.queue, albumTracks(album).map((s) => s.id).toList());
      expect(tester.takeException(), isNull);
      await finish(tester);
    },
  );

  testWidgets('create room keeps form values across room and settings', (
    tester,
  ) async {
    router.goTab('together');
    router.go('lt-create');
    await boot(tester);
    await tester.enterText(find.byType(TextField), '原型测试房间');
    final button = find.text('创建房间').last;
    await tester.ensureVisible(button);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 400));
    final room = appState.currentRoom!;
    expect(room.name, '原型测试房间');
    expect(room.code, isNot('836254'));
    expect(room.type, 'duo');
    expect(room.needApproval, isFalse);
    expect(find.text('原型测试房间'), findsOneWidget);
    expect(find.text('口令 ${room.code} ⧉'), findsOneWidget);

    router.go('lt-settings');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(room.code), findsOneWidget);
    expect(find.text('原型测试房间'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '已更新房间');
    await tester.tap(find.text('保存修改'));
    await tester.pump();
    router.back();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('已更新房间'), findsOneWidget);
    expect(tester.takeException(), isNull);
    appState.leaveRoom(dissolve: true);
    await finish(tester);
  });

  testWidgets('editing a valid join code clears the stale preview', (
    tester,
  ) async {
    router.go('lt-join');
    await boot(tester, size: const Size(360, 800));
    final fields = find.byType(TextField);
    const code = '836254';
    for (var i = 0; i < code.length; i++) {
      await tester.enterText(fields.at(i), code[i]);
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('深夜华语金曲房'), findsOneWidget);
    await tester.enterText(fields.at(5), '');
    await tester.pump();
    expect(find.text('深夜华语金曲房'), findsNothing);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('system back pops nested screens and exits at the root', (
    tester,
  ) async {
    var exited = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') exited = true;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    router.go('search');
    await boot(tester);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(router.current, 'discover');
    expect(exited, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(exited, isTrue);
    await finish(tester);
  });
}
