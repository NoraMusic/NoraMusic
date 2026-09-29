import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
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
import 'package:noramusic/features/sources/application/source_switch_providers.dart';

Track matchingTrack(
  String platform, {
  String id = '1',
  String title = 'Song',
  String artist = 'Artist',
  int? durationMs = 200000,
  bool payload = true,
}) {
  final key = SongKey(sourceCode: SourceCode(platform), remoteSongId: id);
  final now = DateTime.utc(2026);
  return Track(
    key: key,
    title: title,
    artists: [ArtistRef(name: artist)],
    duration: durationMs == null ? null : Duration(milliseconds: durationMs),
    sourceLabel: platform,
    providerPayload: payload && platform != 'qs'
        ? ProviderPayload(
            key: key,
            fetchedAt: now,
            completeness: PayloadCompleteness.complete,
            musicInfo: {
              'source': platform,
              'songmid': id,
              'name': title,
              'singer': artist,
              'meta': <String, dynamic>{},
            },
          )
        : null,
    createdAt: now,
    updatedAt: now,
  );
}

SourceException sourceFailure([String code = ErrorCodes.resourceUnavailable]) =>
    SourceException(
      AppError(
        code: code,
        message: 'Controlled source failure',
        kind: AppErrorKind.network,
        retryable: true,
      ),
    );

class MatchingCatalog implements MusicCatalogRepository {
  final searches = <String>[];
  final details = <SongKey>[];
  Set<String> searchable = SourceSwitchCoordinator.platformOrder.toSet();
  Set<String> detailSources = {'kw', 'tx', 'wy', 'mg'};
  Future<List<Track>> Function(SourceCode, RequestScope)? onSearch;
  Future<Track> Function(SongKey, RequestScope)? onDetails;

  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    searchTypes: searchable.contains(source.value) ? {SearchType.track} : {},
    trackDetails: detailSources.contains(source.value),
  );
  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    searches.add(request.source.value);
    return CatalogSearchPage(
      query: request.query,
      source: request.source,
      tracks:
          await onSearch?.call(request.source, scope) ??
          [matchingTrack(request.source.value)],
      pageInfo: PageInfo(page: 1, pageSize: request.pageSize, hasMore: false),
      fetchedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<Track> trackDetails(SongKey key, {required RequestScope scope}) async {
    details.add(key);
    if (!detailSources.contains(key.sourceCode.value)) {
      throw const CatalogException(
        AppError(
          code: ErrorCodes.catalogUnsupported,
          message: 'Track details unsupported',
          kind: AppErrorKind.unsupported,
          retryable: false,
        ),
      );
    }
    return await onDetails?.call(key, scope) ??
        matchingTrack(key.sourceCode.value, id: key.remoteSongId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MatchingRuntime implements ActiveSourceRuntime {
  MatchingRuntime({
    List<String> platforms = SourceSwitchCoordinator.platformOrder,
  }) {
    active = const ActiveSourceState.idle()
        .beginActivation(
          scriptId: SourceScriptId('00000000-0000-4000-8000-000000000001'),
          scriptSha256: 'test-hash',
        )
        .handshakeSucceeded(
          capabilities: {
            for (final platform in platforms)
              SourceCode(platform): const SourceCapability(
                actions: {'musicUrl'},
                qualities: {'320k'},
              ),
          },
          at: DateTime.utc(2026),
        );
  }
  @override
  late ActiveSourceState active;
  final calls = <String>[];
  final cancellations = <CancellationSignal>[];
  bool qualityInUrl = false;
  Future<void> Function(SourceCode, RuntimeCall?)? onResolve;

  void setQualities(Set<String> qualities) {
    active = active
        .deactivate()
        .beginActivation(
          scriptId: SourceScriptId('00000000-0000-4000-8000-000000000001'),
          scriptSha256: 'test-hash',
        )
        .handshakeSucceeded(
          capabilities: {
            for (final platform in SourceSwitchCoordinator.platformOrder)
              SourceCode(platform): SourceCapability(
                actions: const {'musicUrl'},
                qualities: qualities,
              ),
          },
          at: DateTime.utc(2026),
        );
  }

  @override
  Future<ResolvedUrlEnvelope> resolveMusicUrl({
    required SourceCode platform,
    required String quality,
    required Map<String, Object?> musicInfo,
    RuntimeCall? call,
  }) async {
    calls.add(platform.value);
    if (call != null) cancellations.add(call.cancellation);
    await onResolve?.call(platform, call);
    return ResolvedUrlEnvelope(
      source: platform,
      action: RuntimeProtocol.actionMusicUrl,
      quality: quality,
      url:
          'https://audio.example.org/${platform.value}${qualityInUrl ? '-$quality' : ''}.mp3',
      runtimeGeneration: active.runtimeGeneration,
    );
  }
}

class SourceSwitchFixture {
  SourceSwitchFixture({
    List<String> platforms = SourceSwitchCoordinator.platformOrder,
    Duration budget = const Duration(seconds: 32),
  }) {
    runtime = MatchingRuntime(platforms: platforms);
    matches = PersistentTrackMatchCache(persistence);
    resolver = TrackResolver(runtime: runtime);
    coordinator = SourceSwitchCoordinator(
      catalog: catalog,
      resolver: resolver,
      matches: matches,
      attemptBudget: budget,
    );
  }
  final catalog = MatchingCatalog();
  final persistence = LibraryPersistence();
  late final MatchingRuntime runtime;
  late final TrackResolver resolver;
  late final PersistentTrackMatchCache matches;
  late final SourceSwitchCoordinator coordinator;
  final signals = <CancellationSignal>[];

  SourceSwitchSession session(Track track, {bool enabled = true}) {
    final cancellation = CancellationSignal();
    signals.add(cancellation);
    return coordinator.session(
      track,
      allowSwitch: enabled,
      cancellation: cancellation,
    );
  }

  void dispose() {
    for (final signal in signals) {
      signal.cancel();
    }
    persistence.dispose();
  }
}
