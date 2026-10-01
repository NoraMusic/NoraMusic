import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';

/// Decodable fixture artwork without database, sockets, or request timers.
class TestArtworkCache implements PlatformCacheRepository {
  final requests = <CacheIdentity>[];

  @override
  Future<CacheSnapshot> get(
    CacheIdentity identity, {
    required RequestScope scope,
    required CacheLoader load,
    required void Function(String body) validate,
    bool forceRefresh = false,
  }) async {
    requests.add(identity);
    const body =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8'
        '/x8AAwMCAO+a5XcAAAAASUVORK5CYII=';
    validate(body);
    final now = DateTime.now().toUtc();
    return CacheSnapshot(
      phase: CachePhase.fresh,
      entry: CacheEntry(
        key: keyFor(identity),
        platform: identity.platform,
        adapterVersion: identity.adapterVersion,
        resourceType: identity.resourceType,
        varyFingerprint: identity.varyFingerprint,
        body: body,
        headers: const {},
        fetchedAt: now,
        lastValidatedAt: now,
        expiresAt: now.add(const Duration(hours: 1)),
      ),
    );
  }

  @override
  String keyFor(CacheIdentity identity) =>
      '${identity.platform}:${identity.parameters}';
  @override
  Future<void> invalidate(String key) async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<void> clear(RequestScope scope) async {}
  @override
  Stream<CacheSnapshot> watchCacheState(String key) => const Stream.empty();
}
