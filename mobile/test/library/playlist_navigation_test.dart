import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

class _IdlePlayer extends PlayerNotifier {
  @override
  PlayerState build() => const PlayerState();
}

class _EmptyLocalMusic extends LocalMusicNotifier {
  @override
  LocalMusicState build() => const LocalMusicState();
}

Future<String> _showPlaylists(
  WidgetTester tester, {
  required bool grouped,
}) async {
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final container = ProviderContainer(
    overrides: [
      playerProvider.overrideWith(_IdlePlayer.new),
      localMusicProvider.overrideWith(_EmptyLocalMusic.new),
    ],
  );
  addTearDown(container.dispose);
  final library = container.read(libraryProvider.notifier);
  library.createPlaylist('通勤路上');
  final id = library.playlists.single.id;
  final router = GoRouter(
    initialLocation: grouped ? '/library' : '/library/playlists',
    routes: [
      GoRoute(path: '/library', builder: (_, _) => const LibraryPage()),
      GoRoute(
        path: '/library/playlists',
        builder: (_, _) => const UserPlaylistsPage(),
      ),
      GoRoute(
        path: '/library/playlists/:playlistId',
        builder: (_, state) => LibraryPlaylistDetailPage(
          playlistId: state.pathParameters['playlistId']!,
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: buildThemeData(noraLightTokens),
        routerConfig: router,
      ),
    ),
  );
  // LibraryPage also mounts the global player surface, which may keep a frame
  // scheduled; advance past the playlist entrance animations directly.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
  return id;
}

void main() {
  for (final grouped in [true, false]) {
    final page = grouped ? 'library' : 'playlist management';
    for (final target in ['cover', 'title', 'padding', 'gap']) {
      testWidgets('$page opens playlist with one tap on $target', (
        tester,
      ) async {
        final id = await _showPlaylists(tester, grouped: grouped);
        final row = find.byKey(ValueKey('playlist-$id'));
        final rect = tester.getRect(row);
        final point = switch (target) {
          'cover' => Offset(rect.left + 38, rect.center.dy),
          'title' => Offset(rect.left + 100, rect.center.dy),
          'padding' => Offset(rect.left + 4, rect.center.dy),
          _ => Offset(rect.right - 72, rect.center.dy),
        };

        await tester.tapAt(point);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.byType(LibraryPlaylistDetailPage), findsOneWidget);
        expect(find.text('通勤路上'), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('$page action button does not open the playlist', (
      tester,
    ) async {
      await _showPlaylists(tester, grouped: grouped);

      await tester.tap(find.byTooltip(grouped ? '更多操作' : '删除歌单'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(LibraryPlaylistDetailPage), findsNothing);
      expect(find.text(grouped ? '查看歌单' : '删除歌单？'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
