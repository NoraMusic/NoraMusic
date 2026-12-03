import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
import 'package:noramusic/data/cloud/sync_entities.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:path/path.dart' as p;

RequestScope scope() => RequestScope(
  requestId: 'demo-test',
  generation: 0,
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
  cancellation: CancellationSignal(),
);

void main() {
  test('search and playlist refer to the same playable cue and lyrics', () async {
    final catalog = DemoCatalog();
    final page = await catalog.search(
      SearchRequest(query: '晨光', source: SourceCode.demo, pageSize: 1),
      scope: scope(),
    );
    final playlist = await catalog.getPlaylistTracks(
      const CatalogEntityKey(
        source: SourceCode.demo,
        remoteId: 'demo-sampler',
        kind: CatalogEntityKind.playlist,
      ),
      PageRequest(pageSize: 2),
      scope: scope(),
    );
    final song = page.tracks.single;
    expect(playlist.items.first.key, song.key);
    expect(playlist.pageInfo.hasMore, isTrue);
    expect(
      (await catalog.getLyrics(song, scope: scope()))!.lines[1].start,
      const Duration(seconds: 6),
    );
    expect(syncTrack(storeLibraryTrack(song)), isNull);
    final album = await catalog.getAlbumTracks(
      const CatalogEntityKey(
        source: SourceCode.demo,
        remoteId: 'sampler',
        kind: CatalogEntityKind.album,
      ),
      PageRequest(pageSize: 1),
      scope: scope(),
    );
    expect(album.items.single.key, song.key);
    expect(
      (await catalog.getComments(
        song,
        sort: CommentSort.hot,
        scope: scope(),
      )).trackKey,
      song.key,
    );

    final directory = await Directory.systemTemp.createTemp('nora-mock-audio');
    addTearDown(() => directory.delete(recursive: true));
    final resolver = DemoPlaybackResolver(
      cacheDirectory: () async => directory,
      enabled: true,
    );
    final (first, second) = await (
      resolver.resolve(song),
      resolver.resolve(song),
    ).wait;
    expect(first.url, second.url);
    final sample = File.fromUri(Uri.parse(first.url));
    final bytes = await sample.readAsBytes();
    expect(String.fromCharCodes(bytes.take(4)), 'RIFF');
    expect(bytes.length, greaterThan(1000));
    expect(
      await DemoPlaybackResolver(
        cacheDirectory: () async => directory,
        enabled: true,
        mediaBase: 'https://music.example.com/fixtures/',
      ).resolve(song).then((resolved) => resolved.url),
      'https://music.example.com/fixtures/morning.wav',
    );

    // Resolved sandbox paths can change across a restore. The song key follows
    // the imported relative identity.
    Future<SongKey> scanRestoredCopy(String container) async {
      final root = Directory(p.join(directory.path, container));
      final folder = await Directory(p.join(root.path, 'import-id'))
          .create(recursive: true);
      await sample.copy(p.join(folder.path, 'Morning.wav'));
      final library = LocalMusicRepository(
        LocalAudioDirectories(
          downloads: () async => root,
          cache: () async => directory,
          origin: LocalAudioOrigin.imported,
        ),
        tags: const _EmptyTags(),
      );
      final key = (await library.scan(CancellationSignal())).single.track.key;
      expect(await File.fromUri(await library.resolve(key)).exists(), isTrue);
      return key;
    }

    expect(
      await scanRestoredCopy('sandbox-a'),
      await scanRestoredCopy('sandbox-b'),
    );
  });

  test(
    'clearing a local Mock cache respects the active player lease',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'nora-cache-test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final song = await DemoCatalog().getTrack(
        SongKey(sourceCode: SourceCode.demo, remoteSongId: 'morning'),
        scope: scope(),
      );
      final original = await DemoCatalog().getTrack(
        SongKey(sourceCode: SourceCode.demo, remoteSongId: 'rain'),
        scope: scope(),
      );
      final resolved = await DemoPlaybackResolver(
        cacheDirectory: () async => directory,
        enabled: true,
      ).resolve(song);
      final cache = AudioFileCache(
        directory: () async => Directory(p.join(directory.path, 'cache')),
      );
      addTearDown(cache.changes.close);

      final lease = (await cache.cacheFile(
        song,
        resolved,
        originalTrack: original,
        canWrite: () => true,
      ))!;
      expect((await cache.cachedTracks()).single.key, song.key);
      expect(await cache.acquire(original, null), isNull);
      final alias = await cache.acquire(original, null, includeOriginal: true);
      expect(alias?.file.path, lease.file.path);
      expect(alias?.resourceTrack?.key, song.key);
      alias?.release();
      await cache.clear();
      expect(await cache.acquire(song, null), isNull);
      expect(await cache.acquire(original, null, includeOriginal: true), isNull);
      expect(await lease.file.exists(), isTrue);
      lease.release();
      await cache.trim();
      expect(await cache.usedBytes(), 0);
      expect(await File.fromUri(Uri.parse(resolved.url)).exists(), isTrue);
    },
  );
}

class _EmptyTags implements LocalTagReader {
  const _EmptyTags();

  @override
  Future<LocalAudioTags?> read(File file, {bool includeArtwork = true}) async =>
      null;
}
