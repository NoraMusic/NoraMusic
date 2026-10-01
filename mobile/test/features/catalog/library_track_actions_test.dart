import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';

import '../../support/catalog_test_doubles.dart';

class _RecentPlayer extends PlayerNotifier {
  _RecentPlayer(this.track);

  final Track track;

  @override
  PlayerState build() => PlayerState(recentTracks: [track]);
}

class _PlaylistLibrary extends LibraryNotifier {
  _PlaylistLibrary(this.track);

  final Track track;

  @override
  PageState<void> build() => const PageContent(null);

  @override
  LibraryPlaylist? byId(String id) =>
      LibraryPlaylist(id: id, title: '我喜欢', tracks: [track]);
}

class _History extends ListeningHistoryNotifier {
  @override
  List<ListeningEntry> build() => [];
}

void main() {
  for (final page in ['recent', 'liked playlist']) {
    testWidgets('$page song opens the catalog actions sheet', (tester) async {
      final track = fakeTrack(title: '测试歌曲');
      await tester.binding.setSurfaceSize(const Size(430, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = ProviderContainer(
        overrides: [
          catalogArtworkProvider.overrideWith((ref, request) => null),
          catalogTrackCoverProvider.overrideWith((ref, track) async => null),
          playerProvider.overrideWith(() => _RecentPlayer(track)),
          libraryProvider.overrideWith(() => _PlaylistLibrary(track)),
          listeningHistoryProvider.overrideWith(_History.new),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildThemeData(noraLightTokens),
            home: page == 'recent'
                ? const RecentPage()
                : const LibraryPlaylistDetailPage(playlistId: 'liked'),
          ),
        ),
      );

      await tester.tap(find.byTooltip('${track.title} 更多操作'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(CatalogTrackActions), findsOneWidget);
      expect(find.text('加入歌单'), findsOneWidget);
      expect(find.text('下一首播放'), findsOneWidget);
      expect(find.text('加入队列'), findsOneWidget);
      expect(find.text('下载'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
