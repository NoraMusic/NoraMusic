import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';

void main() {
  late Directory root;
  late HttpServer server;
  late AudioFileCache cache;
  late Track track;
  var requests = 0;
  final bytes = [73, 68, 51, ...List.generate(4093, (i) => i % 255)];
  setUp(() async {
    root = await Directory.systemTemp.createTemp('nora-cache-test');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    cache = AudioFileCache(
      directory: () async => root,
      validate: (_, _) async {},
    );
    track = Track(
      key: SongKey(sourceCode: SourceCode.kw, remoteSongId: '1'),
      title: 'Song',
      artists: const [ArtistRef(name: 'Artist')],
      sourceLabel: 'kw',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    requests = 0;
  });
  tearDown(() async {
    await server.close(force: true);
    await root.delete(recursive: true);
  });
  ResolvedTrackUrl resolved([String quality = '128k']) => ResolvedTrackUrl(
    key: track.key,
    url: 'http://127.0.0.1:${server.port}/audio',
    quality: quality,
    platform: SourceCode.kw,
    fromCache: false,
    runtimeGeneration: 1,
  );
  void serve({bool unknownLength = false}) {
    server.listen((request) async {
      requests++;
      request.response.headers.contentType = ContentType('audio', 'mpeg');
      if (!unknownLength) request.response.contentLength = bytes.length;
      request.response.add(bytes);
      await request.response.close();
    });
  }

  Future<CachingAudioSource> download([String quality = '128k']) async {
    final source = cache.source(track, resolved(quality));
    final response = await source.request();
    expect(await response.stream.expand((v) => v).toList(), bytes);
    // Playback EOF is earlier than integrity verification and publication.
    await source.completion;
    return source;
  }

  test(
    'playback and ranges share one transfer, persisted cache works offline',
    () async {
      serve();
      final source = await download();
      final response = await source.request(20, 40);
      expect(response.contentLength, 20);
      expect(
        await response.stream.expand((v) => v).toList(),
        bytes.sublist(20, 40),
      );
      expect(requests, 1);
      await source.close();
      await server.close(force: true);
      final reopened = AudioFileCache(
        directory: () async => root,
        validate: (_, _) async {},
      );
      final lease = await reopened.acquire(track, AudioQuality.standard);
      expect(lease, isNotNull);
      expect(await lease!.file.readAsBytes(), bytes);
      expect(await reopened.acquire(track, AudioQuality.lossless), isNull);
      lease.release();
    },
  );
  test('same-length corruption is rejected', () async {
    serve();
    final source = await download();
    await source.close();
    final lease = await cache.acquire(track, AudioQuality.standard);
    final file = lease!.file;
    lease.release();
    await file.writeAsBytes(List.filled(bytes.length, 0));
    expect(await cache.acquire(track, AudioQuality.standard), isNull);
  });
  test(
    'direct local cache playback rejects corruption and missing records',
    () async {
      serve();
      final source = await download();
      await source.close();
      final lease = (await cache.acquire(track, null))!;
      final file = lease.file;
      lease.release();
      final direct = (await cache.acquireFile(file.uri))!;
      direct.release();
      await file.writeAsBytes([...bytes.take(bytes.length - 1), 254]);
      await expectLater(
        cache.acquireFile(file.uri),
        throwsA(isA<FileSystemException>()),
      );
      await file.writeAsBytes(bytes);
      final record = (await root.list().toList()).whereType<File>().firstWhere(
        (file) => file.path.endsWith('.json'),
      );
      await record.delete();
      await expectLater(
        cache.acquireFile(file.uri),
        throwsA(isA<FileSystemException>()),
      );
    },
  );
  test('clear defers deletion until playback lease is released', () async {
    serve();
    final source = await download();
    await source.close();
    final lease = (await cache.acquire(track, AudioQuality.standard))!;
    await cache.clear();
    expect(await lease.file.exists(), isTrue);
    expect(await cache.acquire(track, AudioQuality.standard), isNull);
    lease.release();
    await cache.trim();
    expect(await lease.file.exists(), isFalse);
    expect(await cache.usedBytes(), 0);
  });
  test('capacity cleanup does not remove leased files', () async {
    serve();
    final source = await download();
    await source.close();
    final lease = (await cache.acquire(track, null))!;
    cache.maxBytes = 1;
    await cache.trim();
    expect(await lease.file.exists(), isTrue);
    lease.release();
    await cache.trim();
    expect(await cache.usedBytes(), 0);
  });
  test('unknown length streams but cannot publish complete evidence', () async {
    serve(unknownLength: true);
    final source = cache.source(track, resolved());
    final response = await source.request();
    expect(response.rangeRequestsSupported, isFalse);
    expect(await response.stream.expand((v) => v).toList(), bytes);
    await source.close();
    expect(await cache.acquire(track, null), isNull);
  });
  test(
    'validation failure does not break streamed playback or publish cache',
    () async {
      serve();
      cache = AudioFileCache(
        directory: () async => root,
        validate: (_, _) async {
          throw const FormatException('preview');
        },
      );
      final source = cache.source(track, resolved());
      expect(
        await (await source.request()).stream.expand((v) => v).toList(),
        bytes,
      );
      await source.completion;
      expect(cache.lastError, isNotNull);
      expect(await cache.acquire(track, null), isNull);
      await source.close();
    },
  );
  test(
    'cancellation wakes waiting ranges and deletes incomplete spool',
    () async {
      final sent = Completer<void>();
      server.listen((request) async {
        request.response.headers.contentType = ContentType('audio', 'mpeg');
        request.response.contentLength = bytes.length;
        request.response.add(bytes.sublist(0, 16));
        await request.response.flush();
        sent.complete();
      });
      final source = cache.source(track, resolved());
      final response = await source.request(100, 200);
      final reading = response.stream.toList();
      final assertion = expectLater(reading, throwsA(isA<StateError>()));
      await sent.future;
      await source.close();
      await assertion;
      expect(await cache.acquire(track, null), isNull);
      expect(await root.list().toList(), isEmpty);
    },
  );
  test('cleanup removes crash leftovers and keeps committed audio', () async {
    serve();
    final source = await download();
    await source.close();
    await File('${root.path}/crash.part').writeAsString('partial');
    await File('${root.path}/orphan.mp3').writeAsBytes(bytes);
    await cache.cleanupInterrupted();
    expect(await File('${root.path}/crash.part').exists(), isFalse);
    expect(await File('${root.path}/orphan.mp3').exists(), isFalse);
    final lease = await cache.acquire(track, null);
    expect(lease, isNotNull);
    lease?.release();
  });
  test('clear during transfer prevents late cache publication', () async {
    final release = Completer<void>();
    server.listen((request) async {
      request.response.headers.contentType = ContentType('audio', 'mpeg');
      request.response.contentLength = bytes.length;
      request.response.add(bytes.sublist(0, 16));
      await request.response.flush();
      await release.future;
      request.response.add(bytes.sublist(16));
      await request.response.close();
    });
    final source = cache.source(track, resolved());
    final response = await source.request();
    await cache.clear();
    release.complete();
    expect(await response.stream.expand((v) => v).toList(), bytes);
    await source.close();
    expect(await cache.acquire(track, null), isNull);
  });
  test('completion evidence contains no signed URL', () async {
    serve();
    final source = await download();
    await source.close();
    final record = (await root.list().toList()).whereType<File>().firstWhere(
      (f) => f.path.endsWith('.json'),
    );
    final evidence = jsonDecode(await record.readAsString()) as Map;
    expect(evidence['coveredRanges'], [
      [0, bytes.length],
    ]);
    expect(evidence['checksum'], hasLength(64));
    expect((await record.readAsString()).contains('http'), isFalse);
  });
  test('source release is idempotent and retains the completed file', () async {
    serve();
    final source = await download();
    await source.close();
    await source.close();
    final lease = await cache.acquire(track, null);
    expect(lease, isNotNull);
    lease?.release();
  });
  test(
    'capacity chooses low-frequency assets before frequently used ones',
    () async {
      serve();
      final standard = await download();
      await standard.close();
      final high = await download('320k');
      await high.close();
      final lease = (await cache.acquire(track, AudioQuality.high))!;
      lease.release();
      cache.maxBytes = 9100;
      await cache.trim();
      expect(await cache.acquire(track, AudioQuality.standard), isNull);
      final retained = await cache.acquire(track, AudioQuality.high);
      expect(retained, isNotNull);
      retained?.release();
    },
  );
  test(
    'combined audio and catalog usage trims to half of the shared limit',
    () async {
      serve();
      final source = await download();
      await source.close();
      var catalogBytes = 6000;
      cache.maxBytes = 10000;
      cache.otherUsedBytes = () async => catalogBytes;
      cache.trimOtherCache = (target) async {
        catalogBytes = target;
      };
      await cache.trim();
      expect(await cache.usedBytes() + catalogBytes, lessThanOrEqualTo(5000));
    },
  );
}
