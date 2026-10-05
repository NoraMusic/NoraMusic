import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

import '../../support/catalog_test_doubles.dart';

class _Tags implements LocalTagReader {
  LocalAudioTags? value;
  int reads = 0;

  @override
  Future<LocalAudioTags?> read(File file, {bool includeArtwork = true}) async {
    reads++;
    return includeArtwork ? value : null;
  }
}

class _Player extends PlayerNotifier {
  _Player(this.track);
  final Track track;

  @override
  PlayerState build() => PlayerState(catalogTrack: track);
}

void main() {
  late Directory directory;
  late File audio;
  late _Tags tags;
  late LocalMusicRepository repository;
  late LibraryPersistence persistence;
  final payload = [73, 68, 51, ...List<int>.filled(100, 0)];

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('nora-player-metadata-');
    audio = await File('${directory.path}/song.mp3').writeAsBytes(payload);
    tags = _Tags();
    persistence = LibraryPersistence();
    repository = LocalMusicRepository(
      LocalAudioDirectories(
        downloads: () async => directory,
        cache: () async => directory,
      ),
      tags: tags,
      persistence: persistence,
    );
  });

  tearDown(() async {
    persistence.dispose();
    await directory.delete(recursive: true);
  });

  ProviderContainer containerFor(Track track) => ProviderContainer(
    overrides: [
      localMusicRepositoryProvider.overrideWithValue(repository),
      playerProvider.overrideWith(() => _Player(track)),
      playerLyricsLoaderProvider.overrideWithValue(
        (_, _) async => throw StateError('Must read the offline lyrics'),
      ),
    ],
  );

  test('local player ignores an LRC sidecar without embedded lyrics', () async {
    final local = (await repository.scan(CancellationSignal())).single.track;
    await File('${directory.path}/song.lrc').writeAsString('[00:02.00]Sidecar');
    final container = containerFor(local);
    addTearDown(container.dispose);

    await container.read(playerProvider.notifier).retryLyrics();

    final state = container.read(playerProvider);
    expect(state.lyricsError, isNull);
    expect(state.lyrics, isNull);
  });

  test(
    'local player reads embedded lyrics even with a different sidecar',
    () async {
      tags.value = const LocalAudioTags(lyrics: '[00:03.00]Embedded');
      await File('${directory.path}/song.lrc')
          .writeAsString('[00:02.00]Sidecar');
      final local = (await repository.scan(CancellationSignal())).single.track;
      final container = containerFor(local);
      addTearDown(container.dispose);

      await container.read(playerProvider.notifier).retryLyrics();

      expect(
        container.read(playerProvider).lyrics!.lines.single.text,
        'Embedded',
      );
    },
  );

  test('recent catalog playback reads the downloaded lyrics offline', () async {
    final original = fakeTrack();
    persistence.save(
      LibraryDocument(
        downloads: [
          StoredDownload(
            id: 'saved',
            track: original,
            status: 'completed',
            message: 'Done',
            path: audio.path,
          ),
        ],
      ),
    );
    tags.value = const LocalAudioTags(lyrics: '[00:01.00]Downloaded');
    final container = containerFor(original);
    addTearDown(container.dispose);

    await container.read(playerProvider.notifier).retryLyrics();

    final state = container.read(playerProvider);
    expect(state.lyricsError, isNull);
    expect(state.lyrics!.trackKey, original.key);
    expect(state.lyrics!.lines.single.text, 'Downloaded');
    expect(tags.reads, 1);
  });

  test('downloaded catalog songs do not fall back to remote lyrics', () async {
    final original = fakeTrack();
    persistence.save(
      LibraryDocument(
        downloads: [
          StoredDownload(
            id: 'saved',
            track: original,
            status: 'completed',
            message: 'Done',
            path: audio.path,
          ),
        ],
      ),
    );
    tags.value = const LocalAudioTags();
    final requested = <Track>[];
    final container = ProviderContainer(
      overrides: [
        localMusicRepositoryProvider.overrideWithValue(repository),
        playerProvider.overrideWith(() => _Player(original)),
        playerLyricsLoaderProvider.overrideWithValue((track, _) async {
          requested.add(track);
          return parseLocalLyrics(track.key, '[00:04.00]Remote');
        }),
      ],
    );
    addTearDown(container.dispose);

    await container.read(playerProvider.notifier).retryLyrics();

    expect(container.read(playerProvider).lyrics, isNull);
    expect(requested, isEmpty);
  });

  test(
    'catalog songs without a download still use the catalog loader',
    () async {
      final original = fakeTrack();
      final requested = <Track>[];
      final container = ProviderContainer(
        overrides: [
          localMusicRepositoryProvider.overrideWithValue(repository),
          playerProvider.overrideWith(() => _Player(original)),
          playerLyricsLoaderProvider.overrideWithValue((track, _) async {
            requested.add(track);
            return parseLocalLyrics(track.key, '[00:04.00]Catalog');
          }),
        ],
      );
      addTearDown(container.dispose);

      await container.read(playerProvider.notifier).retryLyrics();

      expect(requested, [original]);
      expect(
        container.read(playerProvider).lyrics!.lines.single.text,
        'Catalog',
      );
      expect(tags.reads, 0);
    },
  );

  test('an active cover provider reloads after download tags change', () async {
    final oldCover = Uint8List.fromList([1]);
    final newCover = Uint8List.fromList([2, 3]);
    tags.value = LocalAudioTags(artwork: oldCover);
    final container = ProviderContainer(
      overrides: [localMusicRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    await container.read(localMusicProvider.notifier).refresh();
    final local = container.read(localMusicProvider).files.single.track;
    final provider = localEmbeddedTagsProvider(local.key);
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);
    expect((await container.read(provider.future))!.artwork, oldCover);

    tags.value = LocalAudioTags(artwork: newCover);
    final before = await audio.lastModified();
    await audio.writeAsBytes([...payload, 1]);
    await audio.setLastModified(before.add(const Duration(seconds: 1)));
    repository.invalidate();
    await container.read(localMusicProvider.notifier).refresh();

    expect((await container.read(provider.future))!.artwork, newCover);
  });
}
