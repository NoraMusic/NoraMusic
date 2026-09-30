import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

import '../../support/catalog_test_doubles.dart';

void main() {
  test('library play all preserves demo and catalog track order', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final demo = MockDiscoverData.tracks.first;
    final catalog = fakeTrack();

    container.read(playerProvider.notifier).playLibraryQueue([
      demo,
      catalog,
      MockDiscoverData.tracks[1],
    ]);

    final player = container.read(playerProvider);
    expect(player.currentTrack, same(demo));
    expect(player.isPlaying, isTrue);
    expect(player.queue.map((track) => track.id), [
      demo.id,
      catalog.key.toString(),
      MockDiscoverData.tracks[1].id,
    ]);
    expect(player.catalogTracks[catalog.key.toString()], same(catalog));
  });
}
