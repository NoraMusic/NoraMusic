import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';

import '../../support/catalog_test_doubles.dart';

class TestPlayer extends PlayerNotifier {
  TestPlayer(this.track);
  final Track track;
  @override
  PlayerState build() => PlayerState(catalogTrack: track);
  void change(Track next) => state = PlayerState(catalogTrack: next);
}

void main() {
  Track withCover(String id) {
    final base = fakeTrack(remoteSongId: id);
    return Track(
      key: base.key,
      title: base.title,
      artists: base.artists,
      sourceLabel: base.sourceLabel,
      createdAt: testNow,
      updatedAt: testNow,
      coverUrl: Uri.parse('https://img.test/thumbnail-$id.jpg'),
    );
  }

  final track = withCover('100');
  CoverResource cover(Track track) => CoverResource(
    sourceCode: track.key.sourceCode,
    remoteId: track.key.remoteSongId,
    uri: Uri.parse('https://img.test/500/${track.key.remoteSongId}.jpg'),
    fetchedAt: testNow,
    expiresAt: testNow.add(const Duration(minutes: 45)),
    cacheKey: 'cover-${track.key}',
  );
  String displayed(WidgetTester tester) =>
      (tester.widget<CoverImage>(find.byType(CoverImage)).image!
              as NetworkImage)
          .url;

  Future<void> mount(WidgetTester tester, ProviderContainer container) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NoraTheme.dark, home: const PlayerPage()),
      ),
    );
  }

  testWidgets('thumbnail is replaced by resolved platform cover', (
    tester,
  ) async {
    final result = Completer<CoverResource?>();
    final container = ProviderContainer(
      overrides: [
        playerProvider.overrideWith(() => TestPlayer(track)),
        catalogTrackCoverProvider.overrideWith((ref, track) => result.future),
      ],
    );
    await mount(tester, container);
    expect(displayed(tester), track.coverUrl.toString());
    result.complete(cover(track));
    await tester.pump();
    await tester.pump();
    expect(displayed(tester), cover(track).uri.toString());
    expect(
      (tester.widget<CoverImage>(find.byType(CoverImage)).fallbackImage
              as NetworkImage)
          .url,
      track.coverUrl.toString(),
    );
  });

  testWidgets('failed cover lookup retains original thumbnail', (tester) async {
    final container = ProviderContainer(
      overrides: [
        playerProvider.overrideWith(() => TestPlayer(track)),
        catalogTrackCoverProvider.overrideWith((ref, track) async {
          throw StateError('offline');
        }),
      ],
    );
    await mount(tester, container);
    await tester.pump();
    await tester.pump();
    expect(displayed(tester), track.coverUrl.toString());
  });

  testWidgets('late cover from previous song cannot overwrite current song', (
    tester,
  ) async {
    final old = Completer<CoverResource?>();
    final next = withCover('200');
    final container = ProviderContainer(
      overrides: [
        playerProvider.overrideWith(() => TestPlayer(track)),
        catalogTrackCoverProvider.overrideWith(
          (ref, requested) => requested.key == track.key
              ? old.future
              : Future.value(cover(next)),
        ),
      ],
    );
    await mount(tester, container);
    (container.read(playerProvider.notifier) as TestPlayer).change(next);
    await tester.pump();
    await tester.pump();
    old.complete(cover(track));
    await tester.pump();
    await tester.pump();
    expect(displayed(tester), cover(next).uri.toString());
  });
}
