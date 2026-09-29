import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

Future<void> _loadImage(
  ProviderContainer container,
  Uri uri,
  SourceCode source,
) async {
  final loaded = Completer<void>();
  final stream = CatalogNetworkImage(
    uri: uri,
    platform: source.value,
    scheduler: container.read(platformRequestSchedulerProvider),
    cache: container.read(platformCacheRepositoryProvider),
  ).resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener(
    (image, _) {
      image.dispose();
      if (!loaded.isCompleted) loaded.complete();
    },
    onError: (Object error, StackTrace? stack) {
      if (!loaded.isCompleted) loaded.completeError(error, stack);
    },
  );
  stream.addListener(listener);
  try {
    await loaded.future.timeout(const Duration(seconds: 20));
  } finally {
    stream.removeListener(listener);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Netease real recommendation and chart images decode on device', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final repository = container.read(musicCatalogRepositoryProvider);
    final cancellation = CancellationSignal();
    addTearDown(cancellation.cancel);
    final source = SourceCode('wy');
    final scope = RequestScope(
      requestId: 'live-cover',
      generation: 0,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 90)),
      cancellation: cancellation,
      forceRefresh: true,
    );
    final playlists = await repository.recommendedPlaylists(
      CatalogListRequest(source: source, page: PageRequest(pageSize: 4)),
      scope: scope,
    );
    expect(playlists.items, isNotEmpty);
    for (final playlist in playlists.items.take(2)) {
      expect(playlist.coverUrl, isNotNull);
      await _loadImage(container, playlist.coverUrl!, source);
    }
    final charts = await repository.charts(
      CatalogListRequest(source: source, page: PageRequest(pageSize: 3)),
      scope: scope,
    );
    expect(charts.items, isNotEmpty);
    await _loadImage(container, charts.items.first.coverUrl!, source);
    final tracks = await repository.playlistTracks(
      CatalogEntityKey(
        source: source,
        remoteId: charts.items.first.id,
        kind: CatalogEntityKind.playlist,
      ),
      PageRequest(pageSize: 3),
      scope: scope,
    );
    expect(tracks.items, isNotEmpty);
    for (final track in tracks.items) {
      expect(track.coverUrl, isNotNull);
      await _loadImage(container, track.coverUrl!, source);
    }
    final search = await repository.search(
      SearchRequest(query: '晴天', source: source, pageSize: 3),
      scope: scope,
    );
    expect(search.tracks, isNotEmpty);
    for (final track in search.tracks) {
      expect(track.coverUrl, isNotNull);
      await _loadImage(container, track.coverUrl!, source);
    }
  });

  testWidgets('Kuwo chart track covers resolve independently on device', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final repository = container.read(musicCatalogRepositoryProvider);
    final cancellation = CancellationSignal();
    addTearDown(cancellation.cancel);
    final source = SourceCode.kw;
    final scope = RequestScope(
      requestId: 'live-kw-cover',
      generation: 0,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 90)),
      cancellation: cancellation,
      forceRefresh: true,
    );
    final charts = await repository.charts(
      CatalogListRequest(source: source, page: PageRequest(pageSize: 1)),
      scope: scope,
    );
    expect(charts.items, isNotEmpty);
    final tracks = await repository.playlistTracks(
      CatalogEntityKey(
        source: source,
        remoteId: charts.items.first.id,
        kind: CatalogEntityKind.playlist,
      ),
      PageRequest(pageSize: 3),
      scope: scope,
    );
    expect(tracks.items, isNotEmpty);
    final cover = await repository.cover(tracks.items.first, scope: scope);
    expect(cover, isNotNull);
    await _loadImage(container, cover!.uri, source);
  });
}
