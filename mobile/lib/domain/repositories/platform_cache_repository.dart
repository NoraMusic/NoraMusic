import 'package:noramusic/domain/models/request_scope.dart';

enum CachePhase { absent, fresh, stale, refreshing, refreshFailed }

final class CacheIdentity {
  CacheIdentity({
    required this.platform,
    required this.adapterVersion,
    required this.resourceType,
    required Map<String, Object?> parameters,
    this.varyFingerprint = '',
  }) : parameters = Map.unmodifiable(parameters);

  final String platform;
  final String adapterVersion;
  final String resourceType;
  final Map<String, Object?> parameters;

  /// Digest of all representation-affecting headers and credential identity.
  /// Never put credentials themselves here.
  final String varyFingerprint;
}

final class CacheResponse {
  CacheResponse({
    required this.status,
    required Map<String, String> headers,
    this.body,
  }) : headers = Map.unmodifiable({
         for (final entry in headers.entries)
           entry.key.toLowerCase(): entry.value,
       });
  final int status;
  final String? body;
  final Map<String, String> headers;
}

final class CacheEntry {
  CacheEntry({
    required this.key,
    required this.platform,
    required this.adapterVersion,
    required this.resourceType,
    required this.varyFingerprint,
    required this.body,
    required this.headers,
    required this.fetchedAt,
    required this.lastValidatedAt,
    required this.expiresAt,
  });

  final String key;
  final String platform;
  final String adapterVersion;
  final String resourceType;
  final String varyFingerprint;
  final String body;
  final Map<String, String> headers;
  final DateTime fetchedAt;
  final DateTime lastValidatedAt;
  final DateTime expiresAt;
}

final class CacheSnapshot {
  const CacheSnapshot({required this.phase, this.entry, this.error});
  final CachePhase phase;
  final CacheEntry? entry;
  final Object? error;
}

abstract interface class PlatformCacheStore {
  Future<CacheEntry?> read(String key);
  Future<void> write(CacheEntry entry);
  Future<void> remove(String key);
  Future<void> clear(RequestScope scope);
}

typedef CacheLoader = Future<CacheResponse> Function(
  Map<String, String> conditionalHeaders,
  RequestScope scope,
);

abstract interface class PlatformCacheRepository {
  String keyFor(CacheIdentity identity);
  Stream<CacheSnapshot> watchCacheState(String key);
  Future<CacheSnapshot> get(
    CacheIdentity identity, {
    required RequestScope scope,
    required CacheLoader load,
    required void Function(String body) validate,
    bool forceRefresh = false,
  });
  Future<void> invalidate(String key);
  Future<void> clear(RequestScope scope);
  Future<void> dispose();
}
