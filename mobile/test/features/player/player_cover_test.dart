import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/application/cover_artwork.dart';
import 'package:noramusic/features/player/presentation/player_cover_stage.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

import '../../support/artwork_cache.dart';
import '../../support/catalog_test_doubles.dart';

class TestPlayer extends PlayerNotifier {
  TestPlayer(this.track, {this.resource});
  final Track track;
  final Track? resource;
  @override
  PlayerState build() =>
      PlayerState(catalogTrack: track, resourceTrack: resource);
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
              as CatalogNetworkImage)
          .uri
          .toString();

  Future<void> mount(WidgetTester tester, ProviderContainer container) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const PlayerPage(),
        ),
      ),
    );
  }

  testWidgets('mini player is a circular cover without legacy bar controls', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        platformCacheRepositoryProvider.overrideWithValue(TestArtworkCache()),
        playerProvider.overrideWith(() => TestPlayer(track)),
        catalogTrackCoverProvider.overrideWith((ref, track) async => null),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const Scaffold(body: GlobalPlayerBar()),
        ),
      ),
    );

    expect(find.byType(CoverImage), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsNothing);
    expect(find.byIcon(Icons.favorite_border), findsNothing);
    expect(find.byIcon(Icons.queue_music), findsNothing);
    expect(find.byIcon(Icons.skip_previous), findsNothing);
    expect(find.byIcon(Icons.skip_next), findsNothing);
  });

  testWidgets('tapping the player cover opens the lyrics route', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(
      overrides: [
        platformCacheRepositoryProvider.overrideWithValue(TestArtworkCache()),
        playerProvider.overrideWith(() => TestPlayer(track)),
        catalogTrackCoverProvider.overrideWith((ref, track) async => null),
      ],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: '/player',
      routes: [
        GoRoute(
          path: '/player',
          builder: (_, _) => const PlayerPage(),
          routes: [
            GoRoute(
              path: 'lyrics',
              builder: (_, _) => const Scaffold(body: Text('歌词页')),
            ),
          ],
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
    await tester.pump();

    await tester.tap(find.byType(PlayerCoverStage));
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/player/lyrics');
    expect(find.text('歌词页'), findsOneWidget);
  });

  testWidgets('thumbnail is replaced by resolved platform cover', (
    tester,
  ) async {
    final result = Completer<CoverResource?>();
    final container = ProviderContainer(
      overrides: [
        platformCacheRepositoryProvider.overrideWithValue(TestArtworkCache()),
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
              as CatalogNetworkImage)
          .uri
          .toString(),
      track.coverUrl.toString(),
    );
  });

  testWidgets('failed cover lookup retains original thumbnail', (tester) async {
    final container = ProviderContainer(
      overrides: [
        platformCacheRepositoryProvider.overrideWithValue(TestArtworkCache()),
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

  for (final mini in [false, true]) {
    testWidgets(
      'matched source retains imported artwork as fallback mini=$mini',
      (tester) async {
        final original = withCover('imported');
        final resource = withCover('resource');
        final container = ProviderContainer(
          overrides: [
            platformCacheRepositoryProvider.overrideWithValue(
              TestArtworkCache(),
            ),
            playerProvider.overrideWith(
              () => TestPlayer(original, resource: resource),
            ),
            catalogTrackCoverProvider.overrideWith(
              (ref, track) async => cover(track),
            ),
          ],
        );
        if (mini) {
          addTearDown(container.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: buildThemeData(noraLightTokens),
                home: const Scaffold(body: GlobalPlayerBar()),
              ),
            ),
          );
        } else {
          await mount(tester, container);
        }
        await tester.pump();
        await tester.pump();
        final artwork = tester.widget<CoverImage>(find.byType(CoverImage));
        expect((artwork.image as CatalogNetworkImage).uri, cover(resource).uri);
        expect(
          (artwork.fallbackImage as CatalogNetworkImage).uri,
          original.coverUrl,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  }

  for (final mini in [false, true]) {
    testWidgets(
      'matched resource provides artwork without changing song identity mini=$mini',
      (tester) async {
        final original = fakeTrack(source: SourceCode('qs'));
        final resource = withCover('matched');
        final requested = <Track>[];
        final container = ProviderContainer(
          overrides: [
            platformCacheRepositoryProvider.overrideWithValue(
              TestArtworkCache(),
            ),
            playerProvider.overrideWith(
              () => TestPlayer(original, resource: resource),
            ),
            catalogTrackCoverProvider.overrideWith((ref, track) async {
              requested.add(track);
              return cover(track);
            }),
          ],
        );
        if (mini) {
          addTearDown(container.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: buildThemeData(noraLightTokens),
                home: const Scaffold(body: GlobalPlayerBar()),
              ),
            ),
          );
        } else {
          await mount(tester, container);
        }
        await tester.pump();
        await tester.pump();
        expect(requested, [resource]);
        expect(displayed(tester), cover(resource).uri.toString());
        expect(container.read(playerProvider).catalogTrack, same(original));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final mini in [false, true]) {
    testWidgets('downloaded catalog song uses embedded artwork mini=$mini', (
      tester,
    ) async {
      final bytes = (await tester.runAsync(() async {
        final image = await createTestImage(width: 1000, height: 1000);
        try {
          return (await image.toByteData(format: ui.ImageByteFormat.png))!
              .buffer
              .asUint8List();
        } finally {
          image.dispose();
        }
      }))!;
      final container = ProviderContainer(
        overrides: [
          platformCacheRepositoryProvider.overrideWithValue(TestArtworkCache()),
          playerProvider.overrideWith(() => TestPlayer(track)),
          catalogTrackCoverProvider.overrideWith(
            (ref, track) async => cover(track),
          ),
          localEmbeddedTagsProvider.overrideWith(
            (ref, key) async => LocalAudioTags(artwork: bytes),
          ),
        ],
      );
      if (mini) {
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildThemeData(noraLightTokens),
              home: const Scaffold(body: GlobalPlayerBar()),
            ),
          ),
        );
      } else {
        await mount(tester, container);
      }
      await tester.pump();
      await tester.pump();
      final image = tester.widget<CoverImage>(find.byType(CoverImage)).image;
      expect(image, isA<MemoryImage>());
      expect((image as MemoryImage).bytes, bytes);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'low-resolution embedded artwork is never used as a remote fallback',
    (tester) async {
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a5XcAAAAASUVORK5CYII=',
      );
      expect(hasCoverMinimumDimension(bytes, minimum: 800), isFalse);
      final container = ProviderContainer(
        overrides: [
          platformCacheRepositoryProvider.overrideWithValue(TestArtworkCache()),
          playerProvider.overrideWith(() => TestPlayer(track)),
          catalogTrackCoverProvider.overrideWith(
            (ref, track) async => cover(track),
          ),
          localEmbeddedTagsProvider.overrideWith(
            (ref, key) async => LocalAudioTags(artwork: bytes),
          ),
        ],
      );
      await mount(tester, container);
      await tester.pump();
      await tester.pump();
      final artwork = tester.widget<CoverImage>(find.byType(CoverImage));
      expect(artwork.image, isNull);
      expect(artwork.fallbackImage, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'downloaded song without embedded artwork has no remote fallback',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          platformCacheRepositoryProvider.overrideWithValue(TestArtworkCache()),
          playerProvider.overrideWith(() => TestPlayer(track)),
          catalogTrackCoverProvider.overrideWith(
            (ref, track) async => cover(track),
          ),
          // A non-null tag result means the local download was found; it simply
          // has no artwork to display yet.
          localEmbeddedTagsProvider.overrideWith(
            (ref, key) async => const LocalAudioTags(),
          ),
        ],
      );
      await mount(tester, container);
      await tester.pump();
      await tester.pump();
      final artwork = tester.widget<CoverImage>(find.byType(CoverImage));
      expect(artwork.image, isNull);
      expect(artwork.fallbackImage, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('late cover from previous song cannot overwrite current song', (
    tester,
  ) async {
    final old = Completer<CoverResource?>();
    final next = withCover('200');
    final container = ProviderContainer(
      overrides: [
        platformCacheRepositoryProvider.overrideWithValue(TestArtworkCache()),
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
