import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/sources/application/source_switch_providers.dart';

const _mediaHost = 'playlist-audio.invalid';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final source in ['tx', 'kw', 'qs']) {
    testWidgets(
      'iOS plays imported $source tracks after the highest quality fails',
      (_) => _playImportedTrack(SourceCode(source)),
      skip: !Platform.isIOS,
    );
  }
}

Future<void> _playImportedTrack(SourceCode source) async {
  final temporary = await Directory.systemTemp.createTemp('nora-playlist-test');
  addTearDown(() => temporary.delete(recursive: true));
  final now = DateTime.now().toUtc();
  final sample = await DemoCatalog().search(
    SearchRequest(query: '晨光', source: SourceCode.demo, pageSize: 1),
    scope: RequestScope(
      requestId: 'playlist-audio-fixture',
      generation: 0,
      deadline: now.add(const Duration(seconds: 10)),
      cancellation: CancellationSignal(),
    ),
  );
  final audio = await DemoPlaybackResolver(
    cacheDirectory: () async => temporary,
    enabled: true,
    mediaBase: '',
  ).resolve(sample.tracks.single);
  final bytes = await File.fromUri(Uri.parse(audio.url)).readAsBytes();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  final rangePattern = RegExp(r'^bytes=(\d+)-(\d*)$');
  final mediaRequests = <String>[];
  server.listen((request) async {
    final response = request.response;
    mediaRequests.add(request.uri.path);
    if (request.uri.path == '/missing.wav') {
      response.statusCode = HttpStatus.notFound;
      response.contentLength = 0;
      await response.close();
      return;
    }
    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    final range = rangeHeader == null
        ? null
        : rangePattern.firstMatch(rangeHeader);
    final start = range == null ? 0 : int.parse(range[1]!);
    final end = int.tryParse(range?[2] ?? '') ?? bytes.length - 1;
    response.headers
      ..contentType = ContentType('audio', 'wav')
      ..set(HttpHeaders.acceptRangesHeader, 'bytes');
    if (range != null) {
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

  final handler = NoraAudioHandler(manageIosSession: true);
  addTearDown(handler.dispose);
  await handler.configureSession();
  final platform = source.value == 'qs' ? SourceCode.kw : source;
  final playable = _fixtureTrack(platform, now, withPayload: true);
  final imported = source.value == 'tx'
      ? playable
      : _fixtureTrack(source, now, withPayload: false);
  final track = StoredPlaylist.fromJson(
    StoredPlaylist(
      id: 'playlist-fixture',
      title: '导入测试歌单',
      tracks: [imported],
      origins: const {PlaylistOrigin.imported},
      platform: source.value,
    ).toJson(),
  ).tracks.single;
  final resolver = TrackResolver(runtime: _FixtureRuntime(platform, now));
  handler.bindResolver(resolver);
  final catalog = _FixtureCatalog(playable);
  final persistence = LibraryPersistence();
  addTearDown(persistence.dispose);
  final service = AudioPlaybackService(
    handler,
    catalog,
    resolver: resolver,
    coordinator: SourceSwitchCoordinator(
      catalog: catalog,
      resolver: resolver,
      matches: PersistentTrackMatchCache(persistence),
    ),
  );
  addTearDown(service.dispose);
  var playback = Completer<void>();
  final subscription = service.engineEvents.listen((event) {
    if (!playback.isCompleted &&
        event.originalKey == track.key &&
        event.generation == service.playbackGeneration &&
        event.state.playing &&
        event.state.updatePosition > const Duration(milliseconds: 250)) {
      playback.complete();
    }
  });
  addTearDown(subscription.cancel);

  // Give AVPlayer an HTTP hostname while keeping the audio server off the
  // network. Only the Dart HttpClient can route this hostname to the fixture.
  await HttpOverrides.runZoned(
    () async {
      for (final prefetch in [false, true]) {
        playback = Completer<void>();
        mediaRequests.clear();
        if (prefetch) {
          final prepared = await service.prepareNext(track);
          expect(prepared?.resolvedResource?.quality, 'flac24bit');
          await service.playPrepared(track, prepared!);
        } else {
          await service.play(track);
        }
        await playback.future.timeout(const Duration(seconds: 10));
        expect(service.currentResourceTrack?.key, playable.key);
        expect(service.currentMediaItem?.id, track.key.toString());
        expect(
          mediaRequests,
          containsAllInOrder(['/missing.wav', '/song.wav']),
        );
        await service.stop();
      }
    },
    findProxyFromEnvironment: (uri, _) =>
        uri.host == _mediaHost ? 'PROXY 127.0.0.1:${server.port}' : 'DIRECT',
  );
}

Track _fixtureTrack(
  SourceCode source,
  DateTime now, {
  required bool withPayload,
}) {
  final key = SongKey(sourceCode: source, remoteSongId: '12345');
  const title = '导入测试曲';
  return Track(
    key: key,
    title: title,
    artists: const [ArtistRef(name: 'NoraMusic')],
    duration: const Duration(seconds: 24),
    sourceLabel: source.value,
    coverUrl: Uri.https(_mediaHost, '/cover.jpg'),
    providerPayload: withPayload
        ? ProviderPayload(
            key: key,
            fetchedAt: now,
            completeness: PayloadCompleteness.complete,
            musicInfo: {
              'source': source.value,
              'songmid': key.remoteSongId,
              'name': title,
              'singer': 'NoraMusic',
              'meta': {'songId': key.remoteSongId},
            },
          )
        : null,
    createdAt: now,
    updatedAt: now,
  );
}

final class _FixtureCatalog extends Fake implements MusicCatalogRepository {
  _FixtureCatalog(this.track);

  final Track track;

  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    searchTypes: source == track.key.sourceCode ? const {SearchType.track} : {},
  );

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async => CatalogSearchPage(
    query: request.query,
    source: request.source,
    pageInfo: const PageInfo(page: 1, pageSize: 8, hasMore: false),
    tracks: request.source == track.key.sourceCode ? [track] : [],
    fetchedAt: track.updatedAt,
  );
}

final class _FixtureRuntime implements ActiveSourceRuntime {
  _FixtureRuntime(SourceCode source, DateTime now)
    : active = const ActiveSourceState.idle()
          .beginActivation(
            scriptId: SourceScriptId('a0000000-0000-4000-8000-000000000001'),
            scriptSha256: 'fixture',
          )
          .handshakeSucceeded(
            capabilities: {
              source: const SourceCapability(
                actions: {RuntimeProtocol.actionMusicUrl},
                qualities: {'flac24bit', '128k'},
              ),
            },
            at: now,
          );

  @override
  final ActiveSourceState active;

  @override
  Future<ResolvedUrlEnvelope> resolveMusicUrl({
    required SourceCode platform,
    required String quality,
    required Map<String, Object?> musicInfo,
    RuntimeCall? call,
  }) async => ResolvedUrlEnvelope(
    source: platform,
    action: RuntimeProtocol.actionMusicUrl,
    quality: quality,
    url: Uri.http(
      _mediaHost,
      quality == 'flac24bit' ? '/missing.wav' : '/song.wav',
    ).toString(),
    runtimeGeneration: active.runtimeGeneration,
  );
}
