import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';

import 'playback_test_support.dart' show song;

void main() {
  test(
    'removes only selected cache versions and defers deletion of leased audio',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'offline-cache-removal-',
      );
      final cache = AudioFileCache(directory: () async => root);
      addTearDown(() => root.delete(recursive: true));
      addTearDown(cache.changes.close);
      final selected = song('selected');
      final other = song('other');
      final bytes = [1, 2, 3, 4];

      for (final (track, quality) in [
        (selected, '128k'),
        (selected, '320k'),
        (other, '128k'),
      ]) {
        final id = AudioFileCache.fingerprint('${track.key}-$quality');
        await File('${root.path}/$id.mp3').writeAsBytes(bytes);
        await File('${root.path}/$id.json').writeAsString(
          jsonEncode({
            'validator': 1,
            'song': track.key.toString(),
            'title': track.title,
            'file': '$id.mp3',
            'quality': quality,
            'length': bytes.length,
            'checksum': sha256.convert(bytes).toString(),
            'accessed': 0,
            'uses': 1,
          }),
        );
      }

      final lease = await cache.acquire(selected, null);
      expect(lease, isNotNull);
      expect(await cache.removeTracks({selected.key}), isEmpty);
      expect(await cache.acquire(selected, null), isNull);
      expect((await cache.cachedTracks()).map((track) => track.key), [
        other.key,
      ]);
      expect(await lease!.file.exists(), isTrue);
      expect(await lease.file.readAsBytes(), bytes);
      lease.release();
      await cache.cachedTracks();
      expect(await lease.file.exists(), isFalse);
      expect(await cache.usedBytes(), bytes.length);
    },
  );
}
