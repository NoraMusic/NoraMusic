import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

import '../../support/catalog_test_doubles.dart';

void main() {
  test('library play all preserves real track order', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final first = fakeTrack();
    final second = fakeTrack(remoteSongId: 'track-2');
    final third = fakeTrack(remoteSongId: 'track-3');

    container.read(playerProvider.notifier).playLibraryQueue([
      first,
      second,
      third,
    ]);

    final player = container.read(playerProvider);
    expect(player.currentTrack?.id, first.key.toString());
    // Catalog playback cannot become ready without an audio handler in this
    // unit test; queue construction itself remains observable.
    expect(player.isPlaying, isFalse);
    expect(player.queue.map((track) => track.id), [
      first.key.toString(),
      second.key.toString(),
      third.key.toString(),
    ]);
    expect(player.catalogTracks[first.key.toString()], same(first));
  });
}
