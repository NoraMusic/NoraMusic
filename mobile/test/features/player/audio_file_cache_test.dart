import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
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
    // Lease release queues filesystem work; drain it before removing the fixture.
    await cache.trim();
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
      final lower = await reopened.acquire(track, AudioQuality.lossless);
      expect(lower, isNotNull);
      lower!.release();
      lease.release();
    },
  );

  test(
    'stream exposes the first delayed chunk before EOF and publishes later',
    () async {
      final firstChunkSent = Completer<void>();
      final releaseRemainder = Completer<void>();
      server.listen((request) async {
        requests++;
        request.response.headers.contentType = ContentType('audio', 'mpeg');
        request.response.contentLength = bytes.length;
        request.response.bufferOutput = false;
        request.response.add(bytes.sublist(0, 128));
        await request.response.flush();
        firstChunkSent.complete();
        await releaseRemainder.future;
        request.response.add(bytes.sublist(128));
        await request.response.close();
      });

      final source = cache.source(track, resolved());
      final response = await source.request();
      final received = <int>[];
      final firstByte = Completer<void>();
      final done = Completer<void>();
      response.stream.listen(
        (chunk) {
          received.addAll(chunk);
          if (!firstByte.isCompleted && chunk.isNotEmpty) {
            firstByte.complete();
          }
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
        onError: (Object error, StackTrace stack) {
          if (!done.isCompleted) done.completeError(error, stack);
        },
      );
      await firstChunkSent.future;
      await firstByte.future.timeout(const Duration(seconds: 2));
      expect(source.finished, isFalse);
      expect(await cache.usedBytes(), 0);
      var transferCompleted = false;
      unawaited(source.completion.then((_) => transferCompleted = true));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(transferCompleted, isFalse);
      releaseRemainder.complete();
      await done.future;
      await source.completion;
      expect(received, bytes);
      expect(await cache.usedBytes(), bytes.length);
      await source.close();
    },
  );

  test('cache diagnostics expose redacted transfer milestones', () async {
    serve();
    final diagnostics = SourceDiagnosticsService();
    addTearDown(diagnostics.dispose);
    final diagnosticCache = AudioFileCache(
      directory: () async => root,
      validate: (_, _) async {},
      diagnostics: diagnostics,
    );
    final source = diagnosticCache.source(track, resolved());
    final response = await source.request();
    await response.stream.expand((chunk) => chunk).toList();
    await source.completion;
    final messages = diagnostics.entries.map((entry) => entry.message).toSet();
    expect(messages, contains('CachingAudioSource 请求开始'));
    expect(messages, contains('收到音频响应头'));
    expect(messages, contains('收到第一批音频字节'));
    expect(
      diagnostics.entries.every((entry) => !entry.text.contains('/audio')),
      isTrue,
    );
    await source.close();
  });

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
    'verified cache moves into downloads without a second HTTP request',
    () async {
      serve();
      final source = await download('320k');
      await source.close();
      final destination = await Directory('${root.path}/downloads').create();
      final service = FileTrackDownloadService(
        loadTrack: (_, _) => throw StateError('Should not load details'),
        resolveUrl: (_, {preferred}) =>
            throw StateError('Should not resolve URL'),
        directory: () async => destination,
        audioCache: cache,
        maximumQuality: () => AudioQuality.lossless,
      );
      addTearDown(service.dispose);
      final result = await service.download(
        track,
        ServiceCall(),
        onProgress: (_, _) {},
      );
      expect(result.quality, '320k');
      expect(await File(result.path).readAsBytes(), bytes);
      expect(await cache.usedBytes(), 0);
      expect(requests, 1);
    },
  );
  for (final namePattern in ['%t - %s', '%t - %a - %s']) {
    test(
      'cache from a matched resource is used by the original download task ($namePattern)',
      () async {
        serve();
        final original = Track(
          key: SongKey(sourceCode: SourceCode('qs'), remoteSongId: 'original'),
          title: track.title,
          artists: track.artists,
          album: const AlbumRef(title: 'Original album'),
          coverUrl: Uri.parse('https://cover.example/original-thumbnail.jpg'),
          sourceLabel: 'qs',
          createdAt: track.createdAt,
          updatedAt: track.updatedAt,
        );
        final resource = Track(
          key: SongKey(sourceCode: SourceCode('kg'), remoteSongId: 'resource'),
          title: track.title,
          artists: track.artists,
          sourceLabel: 'kg',
          providerPayload: ProviderPayload(
            key: SongKey(
              sourceCode: SourceCode('kg'),
              remoteSongId: 'resource',
            ),
            fetchedAt: DateTime.utc(2026),
            completeness: PayloadCompleteness.complete,
            musicInfo: {
              'source': 'kg',
              'songmid': 'resource',
              'name': 'Song',
              'singer': 'Artist',
              'meta': {'lrcUrl': 'https://lyrics.example/song.lrc'},
            },
          ),
          createdAt: track.createdAt,
          updatedAt: track.updatedAt,
        );
        final source = cache.source(
          resource,
          ResolvedTrackUrl(
            key: resource.key,
            url: 'http://127.0.0.1:${server.port}/audio',
            quality: '320k',
            platform: SourceCode('kg'),
            fromCache: false,
            runtimeGeneration: 1,
          ),
          originalTrack: original,
        );
        final response = await source.request();
        await response.stream.expand((v) => v).toList();
        await source.completion;
        await source.close();

        final destination = await Directory('${root.path}/downloads').create();
        var detailCalls = 0;
        final service = FileTrackDownloadService(
          loadTrack: (cachedTrack, _) async {
            detailCalls++;
            expect(cachedTrack.key, resource.key);
            expect(cachedTrack.album, isNull);
            expect(
              cachedTrack.coverUrl,
              Uri.parse('https://cover.example/original-thumbnail.jpg'),
            );
            expect(cachedTrack.providerPayload?.musicInfo['meta'], {
              'lrcUrl': 'https://lyrics.example/song.lrc',
            });
            return Track(
              key: resource.key,
              title: resource.title,
              artists: resource.artists,
              album: const AlbumRef(title: 'Matched album'),
              sourceLabel: resource.sourceLabel,
              createdAt: resource.createdAt,
              updatedAt: resource.updatedAt,
            );
          },
          resolveUrl: (_, {preferred}) =>
              throw StateError('Should not resolve URL'),
          directory: () async => destination,
          audioCache: cache,
          maximumQuality: () => AudioQuality.lossless,
        );
        addTearDown(service.dispose);
        final result = await service.download(
          original,
          ServiceCall(),
          rules: DownloadRules(namePattern: namePattern),
          onProgress: (_, _) {},
        );

        expect(result.quality, '320k');
        expect(result.resourceTrack.key, resource.key);
        expect(
          result.resourceTrack.coverUrl,
          Uri.parse('https://cover.example/original-thumbnail.jpg'),
        );
        expect(detailCalls, namePattern.contains('%a') ? 1 : 0);
        if (namePattern.contains('%a')) {
          expect(result.resourceTrack.album?.title, 'Matched album');
          expect(result.path, contains('Matched album'));
        } else {
          expect(result.resourceTrack.album, isNull);
        }
        expect(await File(result.path).readAsBytes(), bytes);
        expect(await cache.usedBytes(), 0);
        expect(requests, 1);
      },
    );
  }
  test(
    'leased cache is copied then deleted when playback releases it',
    () async {
      serve();
      final source = await download();
      await source.close();
      final lease = (await cache.acquire(track, AudioQuality.standard))!;
      final destination = await Directory('${root.path}/downloads').create();
      final transferred = await cache.transferToDownload(
        track,
        AudioQuality.lossless,
        destination,
      );
      expect(transferred, isNotNull);
      expect(await transferred!.file.readAsBytes(), bytes);
      await transferred.commit();
      expect(await cache.usedBytes(), 0);
      expect(await lease.file.exists(), isTrue);
      lease.release();
      await cache.trim();
      expect(await lease.file.exists(), isFalse);
    },
  );
  test('failed publication leaves the verified cache intact', () async {
    serve();
    final source = await download();
    await source.close();
    final destination = await Directory('${root.path}/downloads').create();
    final service = FileTrackDownloadService(
      loadTrack: (_, _) => throw StateError('Should not load details'),
      resolveUrl: (_, {preferred}) =>
          throw StateError('Should not resolve URL'),
      directory: () async => destination,
      audioCache: cache,
    );
    addTearDown(service.dispose);
    await expectLater(
      service.download(
        track,
        ServiceCall(),
        rules: const DownloadRules(namePattern: '%invalid'),
        onProgress: (_, _) {},
      ),
      throwsFormatException,
    );
    expect(await cache.usedBytes(), bytes.length);
    expect(await destination.list().toList(), isEmpty);
  });
  test('corrupt cache cannot be transferred', () async {
    serve();
    final source = await download();
    await source.close();
    final lease = (await cache.acquire(track, null))!;
    final cached = lease.file;
    lease.release();
    await cached.writeAsBytes(List.filled(bytes.length, 0));
    final destination = await Directory('${root.path}/downloads').create();
    expect(
      await cache.transferToDownload(track, AudioQuality.lossless, destination),
      isNull,
    );
    expect(await destination.list().toList(), isEmpty);
  });
  test('cache without full transfer evidence cannot be transferred', () async {
    serve();
    final source = await download();
    await source.close();
    final record = (await root.list().toList()).whereType<File>().firstWhere(
      (file) => file.path.endsWith('.json'),
    );
    final data =
        jsonDecode(await record.readAsString()) as Map<String, dynamic>;
    data['coveredRanges'] = [
      [0, bytes.length - 1],
    ];
    await record.writeAsString(jsonEncode(data));
    final destination = await Directory('${root.path}/downloads').create();
    expect(
      await cache.transferToDownload(track, AudioQuality.lossless, destination),
      isNull,
    );
    expect(await cache.usedBytes(), bytes.length);
  });
  test('destination write failure preserves verified cache', () async {
    serve();
    final source = await download();
    await source.close();
    final blocked = File('${root.path}/blocked');
    await blocked.writeAsString('not a directory');
    await expectLater(
      cache.transferToDownload(
        track,
        AudioQuality.lossless,
        Directory(blocked.path),
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await cache.usedBytes(), bytes.length);
    final lease = await cache.acquire(track, AudioQuality.lossless);
    expect(lease, isNotNull);
    lease!.release();
  });
  test(
    'cancellation before cache commit restores the original entry',
    () async {
      serve();
      final source = await download();
      await source.close();
      final destination = await Directory('${root.path}/downloads').create();
      var checks = 0;
      await expectLater(
        cache.transferToDownload(
          track,
          AudioQuality.lossless,
          destination,
          check: () {
            if (++checks == 4) throw StateError('cancelled');
          },
        ),
        throwsStateError,
      );
      expect(await destination.list().toList(), isEmpty);
      expect(await cache.usedBytes(), bytes.length);
      final lease = await cache.acquire(track, null);
      expect(lease, isNotNull);
      lease!.release();
    },
  );
  test('cache above quality ceiling is not transferred', () async {
    serve();
    final source = await download('flac');
    await source.close();
    final destination = await Directory('${root.path}/downloads').create();
    expect(
      await cache.transferToDownload(track, AudioQuality.high, destination),
      isNull,
    );
    expect(await cache.usedBytes(), bytes.length);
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
