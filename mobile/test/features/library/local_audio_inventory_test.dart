import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:path/path.dart' as p;

class _EmptyTags implements LocalTagReader {
  @override
  Future<LocalAudioTags?> read(File file, {bool includeArtwork = true}) async =>
      null;
}

void main() {
  test(
    'lists downloads while preserving playback of existing file references',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'nora-audio-inventory-',
      );
      addTearDown(() => root.delete(recursive: true));
      final downloads = await Directory(p.join(root.path, 'downloads'))
          .create();
      final imports = await Directory(p.join(root.path, 'imports')).create();
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      final cancellation = CancellationSignal();
      addTearDown(cancellation.cancel);

      final audioBytes = 'RIFF....WAVEfmt '.codeUnits;
      final download = await File(p.join(downloads.path, 'sample.wav'))
          .writeAsBytes(audioBytes);
      final imported = await File(p.join(imports.path, 'sample.wav'))
          .writeAsBytes(audioBytes);
      await File(p.setExtension(imported.path, '.lrc'))
          .writeAsString('[00:01]样本歌词');

      final oldDownloads = LocalMusicRepository(
        LocalAudioDirectories(
          downloads: () async => downloads,
          cache: () async => root,
        ),
        tags: _EmptyTags(),
        persistence: persistence,
      );
      final oldImports = LocalMusicRepository(
        LocalAudioDirectories(
          downloads: () async => imports,
          cache: () async => root,
          origin: LocalAudioOrigin.imported,
        ),
        tags: _EmptyTags(),
      );
      final downloadKey = (await oldDownloads.scan(cancellation))
          .single
          .track
          .key;
      final importKey = (await oldImports.scan(cancellation)).single.track.key;

      final library = LocalMusicRepository(
        LocalAudioDirectories(
          downloads: () async => downloads,
          cache: () async => root,
          imports: () async => imports,
          preserveDownloadKeys: true,
        ),
        tags: _EmptyTags(),
        persistence: persistence,
      );
      expect(library.cachedFiles.single.track.key, downloadKey);
      expect(await library.resolve(importKey), imported.uri);
      expect(library.cachedFiles.single.track.key, downloadKey);

      final entries = await library.scan(
        cancellation,
        onProgress: (files) {
          expect(
            files.map((file) => file.origin),
            everyElement(LocalAudioOrigin.download),
          );
        },
      );
      expect(entries.single.track.key, downloadKey);
      expect(await library.resolve(downloadKey), download.uri);
      expect(await library.resolve(importKey), imported.uri);
      final lyrics = await library.lyrics(importKey, entries, cancellation);
      expect(lyrics?.lines.single.text, '样本歌词');
    },
  );
}
