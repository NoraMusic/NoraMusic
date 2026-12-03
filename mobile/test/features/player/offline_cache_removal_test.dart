import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';

import 'playback_test_support.dart' show song;

void main() {
  test('publishes streamed audio with its checksum and lyrics', () async {
    final root = await Directory.systemTemp.createTemp('streamed-audio-cache-');
    addTearDown(() => root.delete(recursive: true));
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final first = [...'ID3'.codeUnits, ...List.filled(32768, 27)];
    final second = List.filled(32768, 31);
    final bytes = [...first, ...second];
    server.listen((request) async {
      final response = request.response;
      response.headers.contentType = ContentType('audio', 'mpeg');
      response.contentLength = bytes.length;
      response.add(first);
      await response.flush();
      response.add(second);
      await response.close();
    });
    final track = song('streamed');
    final original = song('original');
    final cache = AudioFileCache(
      directory: () async => root,
      validate: (_, _) async {},
    );
    addTearDown(cache.changes.close);
    await cache.updateMetadata(original, lyrics: _lyrics(original));
    final source = cache.source(
      track,
      ResolvedTrackUrl(
        key: track.key,
        url: 'http://127.0.0.1:${server.port}/audio',
        quality: '128k',
        platform: track.key.sourceCode,
        fromCache: false,
        runtimeGeneration: 1,
      ),
      originalTrack: original,
    );
    addTearDown(source.close);

    final response = await source.request();
    expect(await response.stream.expand((chunk) => chunk).toList(), bytes);
    await source.completion;

    expect(source.publishedPath, isNotNull);
    final sidecar = await root.list().firstWhere(
      (entry) => entry.path.endsWith('.json'),
    );
    final record = jsonDecode(await File(sidecar.path).readAsString()) as Map;
    expect(record['checksum'], sha256.convert(bytes).toString());
    expect(record['length'], bytes.length);
    final reopened = AudioFileCache(directory: () async => root);
    addTearDown(reopened.changes.close);
    final lyrics = await reopened.cachedLyrics(original.key);
    expect(lyrics?.lines.single.text, '播放器缓存歌词');
    expect(lyrics?.translatedLines.single.text, '译文');
    expect(lyrics?.romanizedLines.single.text, '音译');
    expect((await reopened.cachedLyrics(track.key))?.lines, lyrics?.lines);

    final file = File(source.publishedPath!);
    await source.close();
    await file.delete();
    expect(await reopened.cachedLyrics(original.key), isNull);
    expect(await File(sidecar.path).exists(), isFalse);
  });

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

      await cache.updateMetadata(selected, lyrics: _lyrics(selected, '旧歌词'));
      await cache.updateMetadata(selected, lyrics: _lyrics(selected, '更新后的歌词'));
      await cache.updateMetadata(other, lyrics: _lyrics(other));
      final lyrics = await cache.cachedLyrics(selected.key);
      expect(lyrics?.lines.single.text, '更新后的歌词');

      final lease = await cache.acquire(selected, null);
      expect(lease, isNotNull);
      expect(await cache.removeTracks({selected.key}), isEmpty);
      expect(await cache.acquire(selected, null), isNull);
      expect(await cache.cachedLyrics(selected.key), isNull);
      expect(await cache.cachedLyrics(other.key), isNotNull);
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

  test(
    'manual clear survives a restart before the player releases its lease',
    () async {
      final root = await Directory.systemTemp.createTemp('nora-cache-clear-');
      addTearDown(() => root.delete(recursive: true));
      final track = song('leased');
      final file = await _seed(root, track, length: 20);
      final cache = AudioFileCache(directory: () async => root);
      final reopened = AudioFileCache(directory: () async => root);
      addTearDown(cache.changes.close);
      addTearDown(reopened.changes.close);

      final lease = (await cache.acquire(track, null))!;
      try {
        await cache.updateMetadata(track, lyrics: _lyrics(track));
        expect(await cache.cachedLyrics(track.key), isNotNull);
        await cache.clear();
        expect(await file.exists(), isTrue);
        expect(await cache.usedBytes(), 20);
        expect(await reopened.acquire(track, null), isNull);
        expect(await reopened.cachedLyrics(track.key), isNull);
        await reopened.cleanupInterrupted();
        expect(await root.list().isEmpty, isTrue);
        expect(await reopened.usedBytes(), 0);
      } finally {
        lease.release();
        await cache.trim();
      }
    },
  );

  test(
    'watermarks evict unplayed and oldest audio while preserving a lease',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'nora-cache-eviction-',
      );
      addTearDown(() => root.delete(recursive: true));
      final preloaded = song('preloaded');
      final current = song('playing');
      final oldest = await _seed(root, song('oldest'), length: 20, playedAt: 1);
      final warm = await _seed(root, preloaded, length: 10);
      final leased = await _seed(root, current, length: 25, playedAt: 0);
      final recent = await _seed(root, song('recent'), length: 40);
      final cache = AudioFileCache(directory: () async => root)..maxBytes = 100;
      addTearDown(cache.changes.close);
      await cache.cleanupInterrupted();
      await cache.updateMetadata(preloaded, lyrics: _lyrics(preloaded));
      await cache.updateMetadata(current, lyrics: _lyrics(current));
      await cache.recordPlayed(recent, 100);
      final inspected = (await cache.acquire(preloaded, null))!;
      inspected.release();
      final lease = (await cache.acquire(current, null))!;
      try {
        await cache.trim();
        expect(await warm.exists(), isFalse);
        expect(await oldest.exists(), isFalse);
        expect(await recent.exists(), isTrue);
        expect(await leased.exists(), isTrue);
        expect(await cache.cachedLyrics(preloaded.key), isNull);
        expect(await cache.cachedLyrics(current.key), isNotNull);
        expect(await cache.usedBytes(), 65);
      } finally {
        lease.release();
      }
    },
  );

  test(
    'a low-space transfer declines staging before creating a file',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'nora-cache-low-space-',
      );
      addTearDown(() => root.delete(recursive: true));
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final response = request.response;
        response.headers.contentType = ContentType('audio', 'mpeg');
        response.contentLength = 4;
        response.add('ID3x'.codeUnits);
        await response.close();
      });
      final cache = AudioFileCache(
        directory: () async => root,
        readAvailableBytes: () async => 0,
      );
      addTearDown(cache.changes.close);
      final track = song('empty-disk');
      final source = cache.source(
        track,
        ResolvedTrackUrl(
          key: track.key,
          url: 'http://127.0.0.1:${server.port}/audio',
          quality: '128k',
          platform: track.key.sourceCode,
          fromCache: false,
          runtimeGeneration: 1,
        ),
      );
      try {
        expect(await source.prepareForPlayback(), isFalse);
        expect(await root.list().isEmpty, isTrue);
      } finally {
        await source.close();
        await cache.trim();
      }
    },
  );
}

LyricsDocument _lyrics(Track track, [String text = '播放器缓存歌词']) =>
    LyricsDocument(
      trackKey: track.key,
      lines: [LyricLine(start: Duration.zero, text: text)],
      translatedLines: [LyricLine(start: Duration.zero, text: '译文')],
      romanizedLines: [LyricLine(start: Duration.zero, text: '音译')],
      fetchedAt: DateTime.utc(2026),
    );

Future<File> _seed(
  Directory root,
  Track track, {
  required int length,
  int? playedAt,
}) async {
  final id = AudioFileCache.fingerprint(track.key.toString());
  final bytes = List.filled(length, 1);
  final file = await File('${root.path}/$id.mp3').writeAsBytes(bytes);
  await File('${root.path}/$id.json').writeAsString(
    jsonEncode({
      'validator': 1,
      'length': length,
      'uses': 0,
      'accessed': 0,
      'lastPlayedAt': playedAt,
      'song': track.key.toString(),
      'quality': '128k',
      'file': '$id.mp3',
      'checksum': sha256.convert(bytes).toString(),
    }),
  );
  return file;
}
