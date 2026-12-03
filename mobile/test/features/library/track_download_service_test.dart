import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/sources/application/source_switch_providers.dart';

void main() {
  late Directory root;
  late AudioFileCache cache;
  late Track track;
  late _DownloadRuntime runtime;
  late _AudioResponses responses;
  late PersistentTrackMatchCache matches;
  late FileTrackDownloadService downloader;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('nora-download-quality-');
    addTearDown(() => root.delete(recursive: true));
    cache = AudioFileCache(
      directory: () async => Directory('${root.path}/cache'),
      validate: (_, _) async {},
    );
    addTearDown(() async {
      await cache.trim();
      await cache.changes.close();
    });
    track = _track(SourceCode.kw);
    runtime = _DownloadRuntime();
    responses = _AudioResponses();
    final persistence = LibraryPersistence();
    addTearDown(persistence.dispose);
    matches = PersistentTrackMatchCache(persistence);
    final resolver = TrackResolver(runtime: runtime);
    downloader = FileTrackDownloadService(
      loadTrack: (track, _) async => track,
      resolveUrl: resolver.reResolve,
      directory: () async => Directory('${root.path}/downloads'),
      audioCache: cache,
      coordinator: SourceSwitchCoordinator(
        catalog: _UnusedCatalog(),
        resolver: resolver,
        matches: matches,
      ),
      http: Dio()..httpClientAdapter = responses,
    );
    addTearDown(downloader.dispose);
  });

  Future<void> cacheTrack(Track track, String quality) async {
    final sample = await File('${root.path}/${track.key.sourceCode}-$quality')
        .writeAsBytes(_audioBytes(quality));
    final lease = await cache.cacheFile(
      track,
      ResolvedTrackUrl(
        key: track.key,
        url: sample.uri.toString(),
        quality: quality,
        platform: track.key.sourceCode,
        fromCache: false,
        runtimeGeneration: 1,
      ),
      canWrite: () => true,
    );
    expect(lease, isNotNull);
    lease!.release();
  }

  Future<TrackDownloadResult> download(AudioQuality? quality) async {
    final call = ServiceCall();
    try {
      return await downloader.download(
        track,
        call,
        quality: quality,
        onProgress: (_, _) {},
      );
    } finally {
      call.finish();
    }
  }

  for (final (selection, cached, expected) in [
    (AudioQuality.lossless, '320k', 'flac'),
    (null, 'flac', 'flac24bit'),
  ]) {
    test('downloads $expected ahead of the complete $cached cache', () async {
      await cacheTrack(track, cached);

      final result = await download(selection);

      expect(result.quality, expected);
      expect(await File(result.path).readAsBytes(), _audioBytes(expected));
      expect(runtime.requests, [expected]);
      expect(responses.requests, [expected]);
      expect(await cache.usedBytes(), _audioBytes(cached).length);
    });
  }

  test('uses the selected cache tier without querying the source', () async {
    await cacheTrack(track, 'flac');
    final lyrics = LyricsDocument(
      trackKey: track.key,
      lines: [LyricLine(start: Duration.zero, text: '已缓存的歌词')],
      fetchedAt: DateTime.utc(2026),
    );
    await cache.updateMetadata(track, lyrics: lyrics);
    await cacheTrack(track, '320k');

    final result = await download(AudioQuality.high);

    expect(result.quality, '320k');
    expect(result.path, endsWith('.mp3'));
    expect(result.cachedLyrics?.lines, lyrics.lines);
    expect((await cache.cachedTracks()).map((entry) => entry.key), [track.key]);
    expect((await cache.cachedLyrics(track.key))?.lines, lyrics.lines);
    expect(runtime.requests, isEmpty);
    expect(responses.requests, isEmpty);
  });

  test('reuses 320k after a lossless transfer fails', () async {
    await cacheTrack(track, '320k');
    responses.unavailable.add('flac');

    final result = await download(AudioQuality.lossless);

    expect(result.quality, '320k');
    expect(runtime.requests, ['flac', '320k']);
    expect(responses.requests, ['flac']);
  });

  test(
    'uses a higher matched cache than the available source quality',
    () async {
      final matched = _track(SourceCode('kg'));
      matches.remember(track, matched);
      runtime.active = _readySource({'128k'});
      await cacheTrack(track, '128k');
      await cacheTrack(matched, '320k');

      final result = await download(AudioQuality.lossless);

      expect(result.quality, '320k');
      expect(result.resourceTrack.key, matched.key);
      expect(runtime.requests, ['128k']);
      expect(responses.requests, isEmpty);
    },
  );

  test(
    'falls back to an eligible cache when there is no active source',
    () async {
      runtime.active = const ActiveSourceState.idle();
      await cacheTrack(track, 'flac24bit');
      await cacheTrack(track, '320k');

      final result = await download(AudioQuality.lossless);

      expect(result.quality, '320k');
      expect(responses.requests, isEmpty);
    },
  );
}

Track _track(SourceCode source) {
  final now = DateTime.utc(2026);
  final key = SongKey(sourceCode: source, remoteSongId: 'song');
  return Track(
    key: key,
    title: 'Test song',
    artists: const [ArtistRef(name: 'Artist')],
    sourceLabel: source.value,
    createdAt: now,
    updatedAt: now,
    providerPayload: ProviderPayload(
      key: key,
      fetchedAt: now,
      completeness: PayloadCompleteness.complete,
      musicInfo: {
        'source': source.value,
        'songmid': key.remoteSongId,
        'name': 'Test song',
        'singer': 'Artist',
        'meta': {'songId': key.remoteSongId},
      },
    ),
  );
}

List<int> _audioBytes(String quality) => switch (quality) {
  'flac' || 'flac24bit' => 'fLaC-$quality'.codeUnits,
  _ => 'ID3-$quality'.codeUnits,
};

ActiveSourceState _readySource(Set<String> qualities) =>
    const ActiveSourceState.idle()
        .beginActivation(
          scriptId: SourceScriptId('a0000000-0000-4000-8000-000000000001'),
          scriptSha256: 'fixture',
        )
        .handshakeSucceeded(
          capabilities: {
            SourceCode.kw: SourceCapability(
              actions: const {RuntimeProtocol.actionMusicUrl},
              qualities: qualities,
            ),
          },
          at: DateTime.utc(2026),
        );

final class _DownloadRuntime implements ActiveSourceRuntime {
  final requests = <String>[];

  @override
  ActiveSourceState active = _readySource({
    '128k',
    '320k',
    'flac',
    'flac24bit',
  });

  @override
  Future<ResolvedUrlEnvelope> resolveMusicUrl({
    required SourceCode platform,
    required String quality,
    required Map<String, Object?> musicInfo,
    RuntimeCall? call,
  }) async {
    requests.add(quality);
    return ResolvedUrlEnvelope(
      source: platform,
      action: RuntimeProtocol.actionMusicUrl,
      quality: quality,
      url: 'https://example.invalid/$quality',
      runtimeGeneration: active.runtimeGeneration,
    );
  }
}

final class _AudioResponses implements HttpClientAdapter {
  final requests = <String>[];
  final unavailable = <String>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final quality = options.uri.pathSegments.last;
    requests.add(quality);
    if (unavailable.contains(quality)) return ResponseBody.fromBytes([], 404);
    final bytes = _audioBytes(quality);
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/octet-stream'],
        Headers.contentLengthHeader: ['${bytes.length}'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final class _UnusedCatalog implements MusicCatalogRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
