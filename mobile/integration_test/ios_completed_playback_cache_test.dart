import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'iOS verifies and caches an online track after playback completes',
    (_) async {
      final fixtureDir = await Directory.systemTemp.createTemp(
        'nora-cache-test',
      );
      addTearDown(() => fixtureDir.delete(recursive: true));
      final now = DateTime.now().toUtc();
      final sample = await DemoCatalog().search(
        SearchRequest(query: '晨光', source: SourceCode.demo, pageSize: 1),
        scope: RequestScope(
          requestId: 'ios-cache-fixture',
          generation: 0,
          deadline: now.add(const Duration(seconds: 10)),
          cancellation: CancellationSignal(),
        ),
      );
      final audio = await DemoPlaybackResolver(
        cacheDirectory: () async => fixtureDir,
        enabled: true,
        mediaBase: '',
      ).resolve(sample.tracks.single);
      final bytes = await File.fromUri(Uri.parse(audio.url)).readAsBytes();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final range = RegExp(r'^bytes=(\d+)-(\d*)$');
      server.listen((request) async {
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
      });

      final track = Track(
        key: SongKey(
          sourceCode: SourceCode.demo,
          remoteSongId: 'cache-test-${now.microsecondsSinceEpoch}',
        ),
        title: sample.tracks.single.title,
        artists: sample.tracks.single.artists,
        duration: sample.tracks.single.duration,
        sourceLabel: SourceCode.demo.value,
        createdAt: now,
        updatedAt: now,
      );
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
      await cache.cacheCompletedStream(
        track,
        resolved,
        originalTrack: track,
        expectedDuration: const Duration(seconds: 15),
      );
      expect(await cache.acquire(track, null), isNull);

      await cache.cacheCompletedStream(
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
