import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audio_service/audio_service.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../test/features/player/playback_test_support.dart' show MemorySecrets;

// Six seconds of silent mono FLAC encoded to a stream, with zero total samples
// in STREAMINFO. Core Audio can decode it even though AVAudioFile.length is 0.
const _flacWithoutSampleCount =
    'ZkxhQ4AAACIEAAQAAAAAAAgVAfQA8AAAAAAAAAAAAAAAAAAAAAAAAAAA//ikCADBAAAA2nb/'
    '+KQIAcYAAAC2Dv/4pAgCzwAAAAKG//ikCAPIAAAAbv7/+KQIBN0AAADrk//4pAgF2gAAAIfr/'
    '/ikCAbTAAAAM2P/+KQIB9QAAABfG//4pAgI+QAAALm8//ikCAn+AAAA1cT/+KQICvcAAABhTP'
    '/4pAgL8AAAAA00//ikCAzlAAAAiFn/+KQIDeIAAADkIf/4pAgO6wAAAFCp//ikCA/sAAAAPNH'
    '/+KQIELEAAAAd4v/4pAgRtgAAAHGa//ikCBK/AAAAxRL/+KQIE7gAAACpav/4pAgUrQAAACwH'
    '//ikCBWqAAAAQH//+KQIFqMAAAD09//4pAgXpAAAAJiP//ikCBiJAAAAfij/+KQIGY4AAAASUP'
    '/4pAgahwAAAKbY//ikCBuAAAAAyqD/+KQIHJUAAABPzf/4pAgdkgAAACO1//ikCB6bAAAAlz3'
    '/+KQIH5wAAAD7Rf/4pAggIQAAANVb//ikCCEmAAAAuSP/+KQIIi8AAAANq//4pAgjKAAAAGHT'
    '//ikCCQ9AAAA5L7/+KQIJToAAACIxv/4pAgmMwAAADxO//ikCCc0AAAAUDb/+KQIKBkAAAC2kf'
    '/4pAgpHgAAANrp//ikCCoXAAAAbmH/+KQIKxAAAAACGf/4pAgsBQAAAId0//ikCC0CAAAA6wz'
    '/+HQILgN/vwAAANcG';

AudioFileCache _iosCache() => AudioFileCache(
  directory: () async => Directory(
    p.join((await getTemporaryDirectory()).path, 'NoraMusic', 'audio-cache'),
  ),
  readAvailableBytes: _availableCacheBytes,
);

Future<int?> _availableCacheBytes() =>
    const MethodChannel('noramusic/audio_cache')
        .invokeMethod<int>('availableBytes');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'iOS preloads upcoming audio and gives a newly completed download priority',
    (_) async {
      final directory = await Directory.systemTemp.createTemp('nora-preload');
      addTearDown(() => directory.delete(recursive: true));
      final sample = await _sampleAudio(directory);
      final bytes = await sample.readAsBytes();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requests = <String>[];
      server.listen((request) async {
        requests.add(request.uri.path);
        await _serveWave(request, bytes);
      });

      final now = DateTime.now().toUtc();
      final current = _fixtureTrack('current', now);
      final next = _fixtureTrack('next', now);
      final later = _fixtureTrack('later', now);
      final root = Uri.http('127.0.0.1:${server.port}');
      final resolver = _FixtureResolver({
        current.key: sample.uri,
        next.key: root.resolve('/next.wav'),
        later.key: root.resolve('/later.wav'),
      });
      final cache = _iosCache();
      final keys = {current.key, next.key, later.key};
      addTearDown(() => cache.removeTracks(keys));
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      final local = LocalMusicRepository(
        LocalAudioDirectories(
          downloads: () async => directory,
          cache: cache.directory,
        ),
        persistence: persistence,
      );
      final handler = NoraAudioHandler(manageIosSession: true);
      addTearDown(handler.dispose);
      await handler.configureSession();
      expect(await _availableCacheBytes(), greaterThan(0));
      handler.bindCache(cache, () => true);
      handler.bindResolver(resolver);
      final service = AudioPlaybackService(
        handler,
        _FixtureCatalog(),
        resolver: resolver,
        resolveDownloaded: local.resolveDownloaded,
      );
      addTearDown(service.dispose);
      final cloud = CloudRepository(
        CloudStore(NativeDatabase.memory()),
        MemorySecrets(),
      );
      addTearDown(() async {
        cloud.dispose();
        await cloud.store.close();
      });
      final container = ProviderContainer(
        overrides: [
          audioFileCacheProvider.overrideWithValue(cache),
          audioPlaybackServiceProvider.overrideWithValue(service),
          cloudRepositoryProvider.overrideWithValue(cloud),
          libraryPersistenceProvider.overrideWithValue(persistence),
          localMusicRepositoryProvider.overrideWithValue(local),
        ],
      );
      addTearDown(container.dispose);
      final player = container.read(playerProvider.notifier);
      Future<void> waitForCache(Track track) async {
        await cache.changes.stream
            .asyncMap((_) => cache.cachedTracks())
            .firstWhere((tracks) => tracks.any((item) => item.key == track.key))
            .timeout(const Duration(seconds: 12));
      }

      final nextCache = waitForCache(next);
      await player.playCatalogQueue([current, next, later]);
      await nextCache;
      expect(container.read(playerProvider).catalogTrack?.key, current.key);
      expect(requests, ['/next.wav']);

      final laterCache = waitForCache(later);
      final nextPlaying = _playing(service, next);
      await service.seek(const Duration(milliseconds: 23750));
      await nextPlaying;
      await laterCache;
      expect(requests, ['/next.wav', '/later.wav']);

      final download = await File(p.join(directory.path, 'download.wav'))
          .writeAsBytes(_shortWave(bytes));
      await persistence.write(
        LibraryPersistence.id,
        LibraryDocument(
          downloads: [
            StoredDownload(
              id: 'later-download',
              track: later,
              status: 'completed',
              message: '',
              path: download.path,
            ),
          ],
        ).toJson(),
      );
      final laterPlaying = _playing(service, later);
      player.playQueuedTrack(later.key.toString());
      await laterPlaying;
      expect(service.currentMediaItem?.duration, const Duration(seconds: 6));
      expect(requests, ['/next.wav', '/later.wav']);
      expect(resolver.calls, [current.key, next.key, later.key]);
      await service.stop();
    },
    skip: !Platform.isIOS,
  );

  testWidgets(
    'iOS verifies and caches an online track after playback completes',
    (_) async {
      final fixtureDir = await Directory.systemTemp.createTemp(
        'nora-cache-test',
      );
      addTearDown(() => fixtureDir.delete(recursive: true));
      final now = DateTime.now().toUtc();
      final bytes = await (await _sampleAudio(fixtureDir)).readAsBytes();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) => _serveWave(request, bytes));

      final track = _fixtureTrack('completed', now);
      final cache = _iosCache();
      addTearDown(() => cache.removeTracks({track.key}));
      final handler = NoraAudioHandler(manageIosSession: true);
      addTearDown(handler.dispose);
      await handler.configureSession();
      handler.bindCache(cache, () => true);

      await handler.playTrack(
        track,
        resolvedResource: ResolvedTrackUrl(
          key: track.key,
          url: 'http://127.0.0.1:${server.port}/fixture.wav',
          quality: '128k',
          platform: track.key.sourceCode,
          fromCache: false,
          runtimeGeneration: 0,
        ),
      );
      await handler.playbackState
          .firstWhere((state) => state.playing)
          .timeout(const Duration(seconds: 10));
      expect(await cache.acquire(track, null), isNull);
      final published = cache.changes.stream
          .asyncMap((_) => cache.cachedTracks())
          .firstWhere((tracks) => tracks.any((item) => item.key == track.key));
      await handler.playbackState
          .firstWhere(
            (state) => state.processingState == AudioProcessingState.completed,
          )
          .timeout(track.duration! + const Duration(seconds: 15));
      await handler.localStop();
      await published.timeout(const Duration(seconds: 15));

      final cached = await cache.acquire(track, null);
      expect(cached, isNotNull);
      try {
        expect(await cached!.file.readAsBytes(), bytes);
      } finally {
        cached?.release();
      }
    },
    skip: !Platform.isIOS,
  );

  testWidgets(
    'iOS caches FLAC with no declared sample count and rejects short audio',
    (_) async {
      final bytes = base64Decode(_flacWithoutSampleCount);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        request.response.headers
          ..contentType = ContentType('audio', 'x-flac')
          ..chunkedTransferEncoding = true;
        request.response.add(bytes);
        await request.response.close();
      });
      final now = DateTime.now().toUtc();
      final track = Track(
        key: SongKey(
          sourceCode: SourceCode.demo,
          remoteSongId: 'flac-cache-test-${now.microsecondsSinceEpoch}',
        ),
        title: 'FLAC cache sample',
        artists: const [ArtistRef(name: 'NoraMusic')],
        sourceLabel: SourceCode.demo.value,
        createdAt: now,
        updatedAt: now,
      );
      final resolved = ResolvedTrackUrl(
        key: track.key,
        url: 'http://127.0.0.1:${server.port}/fixture.flac',
        quality: 'flac',
        platform: track.key.sourceCode,
        fromCache: false,
        runtimeGeneration: 0,
      );
      final cache = _iosCache();
      addTearDown(() => cache.removeTracks({track.key}));
      await cache.cacheStream(
        track,
        resolved,
        originalTrack: track,
        expectedDuration: const Duration(seconds: 15),
      );
      expect(await cache.acquire(track, null), isNull);

      await cache.cacheStream(
        track,
        resolved,
        originalTrack: track,
        expectedDuration: const Duration(seconds: 6),
      );
      final cached = await cache.acquire(track, null);
      expect(cached, isNotNull, reason: cache.lastError);
      try {
        expect(await cached!.file.readAsBytes(), bytes);
      } finally {
        cached?.release();
      }
    },
    skip: !Platform.isIOS,
  );
}

Future<File> _sampleAudio(Directory directory) async {
  final track = await DemoCatalog().getTrack(
    SongKey(sourceCode: SourceCode.demo, remoteSongId: 'morning'),
    scope: RequestScope(
      requestId: 'ios-cache-fixture',
      generation: 0,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 10)),
      cancellation: CancellationSignal(),
    ),
  );
  final audio = await DemoPlaybackResolver(
    cacheDirectory: () async => directory,
    enabled: true,
    mediaBase: '',
  ).resolve(track);
  return File.fromUri(Uri.parse(audio.url));
}

Track _fixtureTrack(String name, DateTime now) => Track(
  key: SongKey(
    sourceCode: SourceCode.demo,
    remoteSongId: 'cache-$name-${now.microsecondsSinceEpoch}',
  ),
  title: name,
  artists: const [ArtistRef(name: 'NoraMusic')],
  duration: const Duration(seconds: 24),
  sourceLabel: SourceCode.demo.value,
  createdAt: now,
  updatedAt: now,
);

Future<void> _serveWave(HttpRequest request, Uint8List bytes) async {
  final range = RegExp(r'^bytes=(\d+)-(\d*)$');
  final match = range.firstMatch(request.headers.value('range') ?? '');
  final start = int.tryParse(match?[1] ?? '') ?? 0;
  final end = int.tryParse(match?[2] ?? '') ?? bytes.length - 1;
  final response = request.response;
  response.headers
    ..contentType = ContentType('audio', 'wav')
    ..set(HttpHeaders.acceptRangesHeader, 'bytes');
  if (match != null) {
    response.statusCode = HttpStatus.partialContent;
    response.headers.set(
      HttpHeaders.contentRangeHeader,
      'bytes $start-$end/${bytes.length}',
    );
  }
  response.contentLength = end - start + 1;
  response.add(bytes.sublist(start, end + 1));
  await response.close();
}

Uint8List _shortWave(Uint8List bytes) {
  const headerLength = 44;
  final byteRate = ByteData.sublistView(bytes).getUint32(28, Endian.little);
  final dataLength = byteRate * 6;
  final short = bytes.sublist(0, headerLength + dataLength);
  ByteData.sublistView(short)
    ..setUint32(4, short.length - 8, Endian.little)
    ..setUint32(40, dataLength, Endian.little);
  return short;
}

Future<PlaybackEngineEvent> _playing(
  AudioPlaybackService service,
  Track track,
) => service.engineEvents
    .firstWhere(
      (event) =>
          event.originalKey == track.key &&
          event.state.playing &&
          event.state.updatePosition >= const Duration(milliseconds: 150),
    )
    .timeout(const Duration(seconds: 12));

final class _FixtureCatalog extends Fake implements MusicCatalogRepository {
  @override
  Future<CoverResource?> cover(
    Track track, {
    required RequestScope scope,
  }) async => null;
}

final class _FixtureResolver implements PlaybackUrlResolver {
  _FixtureResolver(this.sources);

  final Map<SongKey, Uri> sources;
  final calls = <SongKey>[];

  @override
  bool get requiresProviderPayload => false;

  @override
  Future<ResolvedTrackUrl> resolve(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  }) async {
    calls.add(track.key);
    return ResolvedTrackUrl(
      key: track.key,
      url: sources[track.key]!.toString(),
      quality: '128k',
      platform: track.key.sourceCode,
      fromCache: false,
      runtimeGeneration: 0,
    );
  }
}
