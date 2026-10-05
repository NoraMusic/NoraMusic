import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:path/path.dart' as p;

import '../support/catalog_test_doubles.dart';

class _Tags implements LocalTagReader {
  final calls = <(String, bool)>[];
  Completer<LocalAudioTags?>? pendingSummary;
  final summaryStarted = Completer<void>();
  String title = 'Tagged title';
  final artwork = Uint8List.fromList([1, 2, 3]);

  @override
  Future<LocalAudioTags?> read(File file, {bool includeArtwork = true}) async {
    calls.add((file.path, includeArtwork));
    if (!includeArtwork && pendingSummary != null) {
      if (!summaryStarted.isCompleted) summaryStarted.complete();
      return pendingSummary!.future;
    }
    return LocalAudioTags(
      title: title,
      artist: 'Artist',
      artwork: includeArtwork ? artwork : null,
      lyrics: includeArtwork ? '[00:01]Lyrics' : null,
    );
  }
}

void main() {
  late Directory root;
  late Directory downloads;
  late Directory cache;
  late LocalAudioDirectories directories;
  late LibraryPersistence persistence;
  late _Tags tags;
  final audio = [73, 68, 51, ...List<int>.filled(4093, 7)];

  setUp(() async {
    root = await Directory.systemTemp.createTemp('nora-local-index-');
    downloads = await Directory(p.join(root.path, 'downloads')).create();
    cache = await Directory(p.join(root.path, 'cache')).create();
    directories = LocalAudioDirectories(
      downloads: () async => downloads,
      cache: () async => cache,
    );
    persistence = LibraryPersistence();
    tags = _Tags();
  });

  tearDown(() async {
    persistence.dispose();
    await root.delete(recursive: true);
  });

  test(
    'inventory is published before a slow metadata read completes',
    () async {
      await File(p.join(downloads.path, 'one.mp3')).writeAsBytes(audio);
      await File(p.join(downloads.path, 'two.mp3')).writeAsBytes(audio);
      tags.pendingSummary = Completer<LocalAudioTags?>();
      final repository = LocalMusicRepository(directories, tags: tags);
      final snapshots = <List<LocalAudioFile>>[];
      final scanning = repository.scan(
        CancellationSignal(),
        onProgress: snapshots.add,
      );
      await tags.summaryStarted.future;
      expect(snapshots.last, hasLength(2));
      expect(tags.calls.every((call) => !call.$2), isTrue);
      tags.pendingSummary!.complete(const LocalAudioTags(title: 'Ready'));
      expect(await scanning, hasLength(2));
    },
  );

  test('persistent index hydrates immediately and only changed downloads read tags', () async {
    final file = await File(p.join(downloads.path, 'song.mp3'))
        .writeAsBytes(audio);
    final repository = LocalMusicRepository(
      directories,
      tags: tags,
      persistence: persistence,
    );
    await repository.scan(CancellationSignal());
    expect(tags.calls, [(file.path, false)]);
    final reopened = LocalMusicRepository(
      directories,
      tags: tags,
      persistence: persistence,
    );
    expect(reopened.cachedFiles.single.track.title, 'Tagged title');
    expect(reopened.cachedFiles.single.tags!.artwork, isNull);
    await reopened.scan(CancellationSignal());
    expect(tags.calls, hasLength(1));
    tags.title = 'Changed title';
    await file.writeAsBytes([...audio, 9]);
    expect(
      (await reopened.scan(CancellationSignal())).single.track.title,
      'Changed title',
    );
    expect(tags.calls, hasLength(2));
    await file.delete();
    await expectLater(
      reopened.resolve(reopened.cachedFiles.single.track.key),
      throwsA(isA<FileSystemException>()),
    );
    expect(await reopened.scan(CancellationSignal()), isEmpty);
    expect(
      LocalMusicRepository(directories, persistence: persistence).cachedFiles,
      isEmpty,
    );
  });

  test('deleting a local file removes its audio, lyrics sidecar and index entry', () async {
    final file = await File(p.join(downloads.path, 'song.mp3')).writeAsBytes(audio);
    final sidecar = await File(p.join(downloads.path, 'song.lrc')).writeAsString('[00:01]Lyric');
    final repository = LocalMusicRepository(
      directories,
      tags: tags,
      persistence: persistence,
    );
    final entry = (await repository.scan(CancellationSignal())).single;

    await repository.delete(entry);

    expect(await file.exists(), isFalse);
    expect(await sidecar.exists(), isFalse);
    expect(repository.cachedFiles, isEmpty);
    expect(
      LocalMusicRepository(directories, persistence: persistence).cachedFiles,
      isEmpty,
    );
  });

  test(
    'recent catalog tracks resolve to completed downloads without scanning',
    () async {
      final file = await File(p.join(downloads.path, 'saved.mp3'))
          .writeAsBytes(audio);
      final track = fakeTrack();
      persistence.save(
        LibraryDocument(
          downloads: [
            StoredDownload(
              id: 'saved',
              track: track,
              status: 'completed',
              message: 'Done',
              path: file.path,
            ),
          ],
        ),
      );
      final repository = LocalMusicRepository(
        directories,
        tags: tags,
        persistence: persistence,
      );

      expect(await repository.resolveDownloaded(track), file.uri);
      expect(
        await repository.resolveDownloaded(fakeTrack(remoteSongId: 'other')),
        isNull,
      );
    },
  );

  test(
    'embedded artwork is lazy, shared and invalidated when the file changes',
    () async {
      final file = await File(p.join(downloads.path, 'song.mp3'))
          .writeAsBytes(audio);
      final repository = LocalMusicRepository(directories, tags: tags);
      final entry = (await repository.scan(CancellationSignal())).single;
      expect(entry.tags!.artwork, isNull);
      expect(tags.calls, [(file.path, false)]);
      final first = repository.readTags(entry);
      final second = repository.readTags(entry);
      expect(identical(first, second), isTrue);
      expect((await first)!.artwork, tags.artwork);
      final direct = await repository.readEmbeddedTags(entry.track.key);
      expect(direct!.artwork, tags.artwork);
      final unchanged = (await repository.scan(CancellationSignal())).single;
      await repository.readTags(unchanged);
      expect(tags.calls.where((call) => call.$2), hasLength(1));
      await file.writeAsBytes([...audio, 9]);
      final changed = (await repository.scan(CancellationSignal())).single;
      await repository.readTags(changed);
      expect(tags.calls.where((call) => call.$2), hasLength(2));
    },
  );

  test('cancelled metadata cannot overwrite a newer inventory', () async {
    await File(p.join(downloads.path, 'song.mp3')).writeAsBytes(audio);
    tags.pendingSummary = Completer<LocalAudioTags?>();
    final repository = LocalMusicRepository(directories, tags: tags);
    final cancellation = CancellationSignal();
    final first = repository.scan(cancellation);
    final cancelled = expectLater(first, throwsA(isA<LocalScanCancelled>()));
    await tags.summaryStarted.future;
    cancellation.cancel();
    final late = tags.pendingSummary!;
    tags.pendingSummary = null;
    tags.title = 'New result';
    await repository.scan(CancellationSignal());
    late.complete(const LocalAudioTags(title: 'Old result'));
    await cancelled;
    expect(repository.cachedFiles.single.track.title, 'New result');
  });

  test(
    'fresh page reentry reuses inventory and invalidation discovers new files',
    () async {
      await File(p.join(downloads.path, 'First.mp3')).writeAsBytes(audio);
      var directoryReads = 0;
      final repository = LocalMusicRepository(
        LocalAudioDirectories(
          downloads: () async {
            directoryReads++;
            return downloads;
          },
          cache: () async => cache,
        ),
        tags: tags,
      );
      final container = ProviderContainer(
        overrides: [localMusicRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final controller = container.read(localMusicProvider.notifier);
      await controller.ensureLoaded();
      expect(container.read(localMusicProvider).files, hasLength(1));
      final readsAfterScan = directoryReads;
      await controller.ensureLoaded();
      expect(directoryReads, readsAfterScan);
      await File(p.join(downloads.path, 'Second.mp3')).writeAsBytes(audio);
      repository.invalidate();
      await controller.ensureLoaded();
      expect(container.read(localMusicProvider).files, hasLength(2));
    },
  );

  test(
    'notifier starts from persisted inventory before touching directories',
    () async {
      await File(p.join(downloads.path, 'Persisted.mp3')).writeAsBytes(audio);
      await LocalMusicRepository(
        directories,
        persistence: persistence,
      ).scan(CancellationSignal());
      final repository = LocalMusicRepository(
        LocalAudioDirectories(
          downloads: () => throw StateError('Must not scan synchronously'),
          cache: () => throw StateError('Must not scan synchronously'),
        ),
        persistence: persistence,
      );
      final container = ProviderContainer(
        overrides: [localMusicRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      expect(
        container.read(localMusicProvider).files.single.track.title,
        'Persisted',
      );
      expect(container.read(localMusicProvider).scanning, isFalse);
    },
  );

  test(
    'a restored path outside managed directories cannot be played or tagged',
    () async {
      final outside = await File(p.join(root.path, 'outside.mp3'))
          .writeAsBytes(audio);
      await persistence.write('local-audio-index', {
        'version': 1,
        'files': [
          {
            'path': outside.path,
            'origin': 'download',
            'size': audio.length,
            'modified': 0,
            'changed': 0,
            'title': 'Outside',
            'artist': 'Artist',
          },
        ],
      });
      final repository = LocalMusicRepository(
        directories,
        persistence: persistence,
        tags: tags,
      );
      final entry = repository.cachedFiles.single;
      await expectLater(
        repository.resolve(entry.track.key),
        throwsA(isA<FileSystemException>()),
      );
      await repository.readTags(entry);
      expect(tags.calls, isEmpty);
    },
  );

  test(
    'cold playback lookup does not scan other songs or load their tags',
    () async {
      final selected = await File(p.join(downloads.path, 'selected.mp3'))
          .writeAsBytes(audio);
      final original = LocalMusicRepository(directories, tags: tags);
      final key = (await original.scan(CancellationSignal())).single.track.key;
      await File(p.join(downloads.path, 'another.mp3')).writeAsBytes(audio);
      tags.calls.clear();
      final reopened = LocalMusicRepository(directories, tags: tags);
      expect(await reopened.resolve(key), selected.uri);
      expect(tags.calls, isEmpty);
      expect(reopened.cachedFiles, hasLength(1));
    },
  );

  test(
    'index survives a SQLite reopen without storing artwork or lyrics',
    () async {
      await File(p.join(downloads.path, 'song.mp3')).writeAsBytes(audio);
      final database = File(p.join(root.path, 'library.sqlite'));
      var store = CloudStore(NativeDatabase(database));
      var disk = LibraryPersistence(store);
      await disk.initialize();
      final repository = LocalMusicRepository(
        directories,
        persistence: disk,
        tags: tags,
      );
      final files = await repository.scan(CancellationSignal());
      await repository.readTags(files.single);
      await disk.flush();
      await store.close();
      disk.dispose();

      store = CloudStore(NativeDatabase(database));
      disk = LibraryPersistence(store);
      try {
        await disk.initialize();
        final reopened = LocalMusicRepository(
          directories,
          persistence: disk,
          tags: tags,
        );
        expect(reopened.cachedFiles.single.track.title, 'Tagged title');
        final saved = jsonEncode(disk.read('local-audio-index'));
        expect(saved, isNot(contains('artwork')));
        expect(saved, isNot(contains('lyrics')));
        final reads = tags.calls.length;
        await reopened.scan(CancellationSignal());
        expect(tags.calls, hasLength(reads));
      } finally {
        await store.close();
        disk.dispose();
      }
    },
  );

  test(
    'changes arriving during a scan remain dirty for the next refresh',
    () async {
      await File(p.join(downloads.path, 'song.mp3')).writeAsBytes(audio);
      tags.pendingSummary = Completer<LocalAudioTags?>();
      final repository = LocalMusicRepository(directories, tags: tags);
      final scanning = repository.scan(CancellationSignal());
      await tags.summaryStarted.future;
      repository.invalidate();
      tags.pendingSummary!.complete(null);
      await scanning;
      expect(repository.needsRefresh, isTrue);
    },
  );
}
