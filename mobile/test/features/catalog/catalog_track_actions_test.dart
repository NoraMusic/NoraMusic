import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

import '../../support/catalog_test_doubles.dart';
import '../../support/download_test_service.dart';

void main() {
  test(
    'catalog rows prefer an inline cover and fall back to supplemental cover',
    () {
      final track = fakeTrack();
      final fetched = CoverResource(
        sourceCode: SourceCode.kw,
        remoteId: track.key.remoteSongId,
        uri: Uri.parse('https://img.test/kw/${track.key.remoteSongId}.jpg'),
        fetchedAt: testNow,
        expiresAt: testNow.add(const Duration(minutes: 30)),
        cacheKey: 'cover-${track.key}',
      );
      expect(catalogTrackCoverUri(track, fetched), fetched.uri);

      final inline = Uri.parse('https://img.test/inline.jpg');
      final withInline = Track(
        key: track.key,
        title: track.title,
        artists: track.artists,
        sourceLabel: track.sourceLabel,
        coverUrl: inline,
        createdAt: track.createdAt,
        updatedAt: track.updatedAt,
      );
      expect(catalogTrackCoverUri(withInline, fetched), inline);
    },
  );

  testWidgets('catalog row more button opens the selected song actions', (
    tester,
  ) async {
    final track = fakeTrack(title: 'The Truth That You Leave - Pianoboy高至豪');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogTrackCoverProvider.overrideWith((ref, track) async => null),
        ],
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: Scaffold(body: CatalogTrackRow(track: track)),
        ),
      ),
    );
    await tester.tap(find.byTooltip('${track.title} 更多操作'));
    await tester.pumpAndSettle();
    expect(find.byType(CatalogTrackActions), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CatalogTrackActions),
        matching: find.textContaining(track.title),
      ),
      findsOneWidget,
    );
  });

  testWidgets('song actions sheet performs catalog track actions', (
    tester,
  ) async {
    final track = fakeTrack(remoteSongId: '123');
    final service = FakeDownloadService();
    final container = ProviderContainer(
      overrides: [trackDownloadServiceProvider.overrideWithValue(service)],
    );
    addTearDown(container.dispose);
    container.read(libraryProvider.notifier).createPlaylist('通勤');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCatalogTrackActions(context, track),
                child: const Text('更多'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    expect(find.textContaining(track.title), findsOneWidget);
    expect(find.text('加入歌单'), findsOneWidget);
    await tester.tap(find.text('加入歌单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('通勤'));
    await tester.pumpAndSettle();
    expect(
      container.read(libraryProvider.notifier).playlists.single.tracks,
      contains(track),
    );

    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('加入队列'));
    await tester.pumpAndSettle();
    expect(container.read(playerProvider).catalogQueue, contains(track));
    expect(container.read(playerProvider).queue.single.id, '${track.key}');
    expect(find.byType(CatalogTrackActions), findsNothing);

    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下载'));
    await tester.pumpAndSettle();
    expect(container.read(libraryProvider.notifier).downloads, hasLength(1));
    expect(service.calls, 1);
    expect(
      container.read(libraryProvider.notifier).downloads.single.status,
      DownloadTaskStatus.completed,
    );
    expect(find.byType(CatalogTrackActions), findsNothing);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });
}
