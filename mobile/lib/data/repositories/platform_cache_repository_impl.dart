import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

final class PlatformCacheRepositoryImpl implements PlatformCacheRepository {
  PlatformCacheRepositoryImpl({
    required this.store,
    DateTime Function()? clock,
    int Function()? lifetimeSeconds,
  }) : _clock = clock ?? _utcNow,
       _lifetimeSeconds =
           lifetimeSeconds ?? (() => 1800 + Random.secure().nextInt(1801));

  static DateTime _utcNow() => DateTime.now().toUtc();
  final PlatformCacheStore store;
  final DateTime Function() _clock;
  final int Function() _lifetimeSeconds;
  final _flights = <String, _Flight>{};
  final _states = <String, CacheSnapshot>{};
  final _events = StreamController<(String, CacheSnapshot)>.broadcast(
    sync: true,
  );
  final _locks = <String, Future<void>>{};
  final _generations = <String, int>{};
  bool _disposed = false;

  @override
  String keyFor(CacheIdentity identity) {
    Object? normalize(Object? value) {
      if (value is Map<String, Object?>) {
        return SplayTreeMap<String, Object?>.from({
          for (final e in value.entries) e.key: normalize(e.value),
        });
      }
      if (value is List) return value.map(normalize).toList();
      if (value == null || value is String || value is num || value is bool) {
        return value;
      }
      throw ArgumentError('Cache parameters must be JSON values');
    }

    return sha256
        .convert(
          utf8.encode(
            jsonEncode([
              identity.platform,
              identity.adapterVersion,
              identity.resourceType,
              normalize(identity.parameters),
              identity.varyFingerprint,
            ]),
          ),
        )
        .toString();
  }

  @override
  Stream<CacheSnapshot> watchCacheState(String key) => Stream.multi((sink) {
    var eventReceived = false;
    var cancelled = false;
    Timer? expiry;
    void publish(CacheSnapshot snapshot) {
      if (cancelled || _disposed) return;
      expiry?.cancel();
      final entry = snapshot.entry;
      final current = snapshot.phase == CachePhase.fresh
          ? _snapshot(entry)
          : snapshot;
      sink.addSync(current);
      if (current.phase == CachePhase.fresh && entry != null) {
        expiry = Timer(entry.expiresAt.difference(_clock()), () {
          publish(CacheSnapshot(phase: CachePhase.stale, entry: entry));
        });
      }
    }

    final sub = _events.stream
        .where((e) => e.$1 == key)
        .listen(
          (e) {
            eventReceived = true;
            publish(e.$2);
          },
          onDone: () {
            expiry?.cancel();
            sink.close();
          },
        );
    Future<void>(() async {
      if (cancelled || _disposed) return;
      try {
        final entry = await store.read(key);
        if (!eventReceived) publish(_states[key] ?? _snapshot(entry));
      } catch (error, stack) {
        if (!cancelled && !_disposed) sink.addError(error, stack);
      }
    });
    sink.onCancel = () {
      cancelled = true;
      expiry?.cancel();
      return sub.cancel();
    };
  });

  CacheSnapshot _snapshot(CacheEntry? entry) => CacheSnapshot(
    phase: entry == null
        ? CachePhase.absent
        : _clock().isBefore(entry.expiresAt)
        ? CachePhase.fresh
        : CachePhase.stale,
    entry: entry,
  );

  void _emit(String key, CacheSnapshot state) {
    if (_disposed) return;
    _states.remove(key);
    _states[key] = state;
    if (_states.length > 128) _states.remove(_states.keys.first);
    _events.add((key, state));
  }

  @override
  Future<CacheSnapshot> get(
    CacheIdentity identity, {
    required RequestScope scope,
    required CacheLoader load,
    required void Function(String body) validate,
    bool forceRefresh = false,
  }) async {
    if (_disposed) throw StateError('Cache repository disposed');
    final lifetime = RequestLifetime(scope)..check();
    final key = keyFor(identity);
    final generation = _generations[key] ?? 0;
    var cached = await lifetime.wait(store.read(key));
    if ((_generations[key] ?? 0) != generation || _disposed) {
      throw requestFailure('Cancelled');
    }
    if (!forceRefresh &&
        cached != null &&
        _clock().isBefore(cached.expiresAt)) {
      try {
        validate(cached.body);
        return _snapshot(cached);
      } catch (error) {
        if (error is! FormatException &&
            !(error is CatalogException &&
                error.error.code == ErrorCodes.catalogSchemaChanged)) {
          rethrow;
        }
        // Corrupt persisted data is not a fresh success.
        await lifetime.wait(_serial(key, () => store.remove(key)));
        cached = null;
      }
    }
    lifetime.check();
    if ((_generations[key] ?? 0) != generation || _disposed) {
      throw requestFailure('Cancelled');
    }
    var flight = _flights[key];
    if (flight == null) {
      flight = _Flight(scope.generation);
      _flights[key] = flight;
      final current = flight;
      current.result = _refresh(identity, key, current, cached, load, validate);
    }
    flight.subscribers++;
    try {
      return await lifetime.wait(flight.result);
    } finally {
      flight.subscribers--;
      if (flight.subscribers == 0 && identical(_flights[key], flight)) {
        flight.cancel.cancel();
        _flights.remove(key);
        _emit(key, _snapshot(cached));
      }
    }
  }

  bool _current(String key, _Flight flight) =>
      !_disposed &&
      !flight.cancel.isCancelled &&
      identical(_flights[key], flight);

  // Invalidation and a completed refresh must not reorder their database writes.
  Future<void> _serial(String key, Future<void> Function() action) async {
    final previous = _locks[key] ?? Future<void>.value();
    final done = Completer<void>();
    _locks[key] = done.future;
    await previous;
    try {
      await action();
    } finally {
      done.complete();
      if (identical(_locks[key], done.future)) _locks.remove(key);
    }
  }

  Future<CacheSnapshot> _refresh(
    CacheIdentity identity,
    String key,
    _Flight flight,
    CacheEntry? cached,
    CacheLoader load,
    void Function(String) validate,
  ) async {
    final scope = RequestScope(
      requestId: 'cache-$key',
      generation: flight.generation,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 120)),
      cancellation: flight.cancel,
    );
    final lifetime = RequestLifetime(scope);
    _emit(key, CacheSnapshot(phase: CachePhase.refreshing, entry: cached));
    try {
      final conditional = <String, String>{
        if (cached?.headers['etag'] case final String value)
          'if-none-match': value,
        if (cached?.headers['last-modified'] case final String value)
          'if-modified-since': value,
      };
      var response = await lifetime.wait(load(conditional, scope));
      var usable304 =
          response.status == 304 && cached != null && conditional.isNotEmpty;
      if (usable304) {
        final etag = response.headers['etag'];
        usable304 = etag == null || etag == cached.headers['etag'];
        final modified = response.headers['last-modified'];
        if (etag == null && modified != null) {
          usable304 = usable304 && modified == cached.headers['last-modified'];
        }
        try {
          validate(cached.body);
        } catch (_) {
          usable304 = false;
        }
      }
      if (response.status == 304 && !usable304) {
        // One unconditional attempt only, with the same cancellation/deadline.
        response = await lifetime.wait(load(const {}, scope));
      }
      if (!_current(key, flight)) throw requestFailure('Cancelled');
      if (response.status != 200 && !(response.status == 304 && usable304)) {
        throw requestFailure('CatalogUnavailable');
      }
      final revalidated = response.status == 304;
      final body = revalidated ? cached!.body : response.body;
      if (body == null) {
        throw const FormatException('Missing cache response body');
      }
      validate(body);
      final headers = <String, String>{
        if (revalidated) ...cached!.headers,
        ...response.headers,
      };
      if (revalidated) {
        headers['date'] = response.headers['date'] ?? HttpDate.format(_clock());
        headers['age'] = response.headers['age'] ?? '0';
      }
      // Only cache metadata, never response credentials or arbitrary headers.
      headers.removeWhere(
        (key, _) => !{
          'etag',
          'last-modified',
          'cache-control',
          'vary',
          'date',
          'age',
          'expires',
        }.contains(key),
      );
      final now = _clock();
      final policy = _CachePolicy(headers, now, _lifetimeSeconds());
      final entry = CacheEntry(
        key: key,
        platform: identity.platform,
        adapterVersion: identity.adapterVersion,
        resourceType: identity.resourceType,
        varyFingerprint: identity.varyFingerprint,
        body: body,
        headers: Map.unmodifiable(headers),
        fetchedAt: revalidated ? cached!.fetchedAt : now,
        lastValidatedAt: now,
        expiresAt: now.add(policy.ttl),
      );
      await _serial(key, () async {
        if (!_current(key, flight)) return;
        if (policy.noStore) {
          await store.remove(key);
        } else {
          await store.write(entry);
          if (!_current(key, flight)) {
            if (cached == null) {
              await store.remove(key);
            } else {
              await store.write(cached);
            }
          }
        }
      });
      if (!_current(key, flight)) throw requestFailure('Cancelled');
      final result = _snapshot(entry);
      _emit(
        key,
        policy.noStore ? const CacheSnapshot(phase: CachePhase.absent) : result,
      );
      return result;
    } catch (error) {
      if (_current(key, flight)) {
        _emit(
          key,
          CacheSnapshot(
            phase: CachePhase.refreshFailed,
            entry: cached,
            error: error,
          ),
        );
      }
      // A failed validation is never represented as a successful/fresh read.
      rethrow;
    } finally {
      if (identical(_flights[key], flight)) _flights.remove(key);
    }
  }

  @override
  Future<void> invalidate(String key) async {
    _generations[key] = (_generations[key] ?? 0) + 1;
    _flights.remove(key)?.cancel.cancel();
    await _serial(key, () => store.remove(key));
    _emit(key, const CacheSnapshot(phase: CachePhase.absent));
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    for (final flight in _flights.values) {
      flight.cancel.cancel();
    }
    _flights.clear();
    await Future.wait(_locks.values);
    await _events.close();
  }
}

final class _Flight {
  _Flight(this.generation);
  final int generation;
  final cancel = CancellationSignal();
  int subscribers = 0;
  late final Future<CacheSnapshot> result;
}

final class _CachePolicy {
  _CachePolicy(Map<String, String> headers, DateTime now, int randomSeconds) {
    if (randomSeconds < 1800 || randomSeconds > 3600) {
      throw ArgumentError('TTL must be between 1800 and 3600 seconds');
    }
    final directives = <String, String>{};
    var ambiguousMaxAge = false;
    for (final part in (headers['cache-control'] ?? '').split(',')) {
      final index = part.indexOf('=');
      final name = (index < 0 ? part : part.substring(0, index))
          .trim()
          .toLowerCase();
      if (name == 'max-age' && directives.containsKey(name)) {
        ambiguousMaxAge = true;
      }
      directives[name] = index < 0
          ? ''
          : part.substring(index + 1).trim().replaceAll('"', '');
    }
    noStore =
        directives.containsKey('no-store') ||
        (headers['vary'] ?? '').split(',').any((v) => v.trim() == '*');
    int? allowedSeconds;
    final maxAge = int.tryParse(directives['max-age'] ?? '');
    if (maxAge != null) allowedSeconds = maxAge;
    final date = _httpDate(headers['date']);
    final expires = _httpDate(headers['expires']);
    if (maxAge == null && expires != null) {
      allowedSeconds = expires.difference(date ?? now).inSeconds;
    }
    final age = max(
      int.tryParse(headers['age'] ?? '') ?? 0,
      date == null ? 0 : now.difference(date).inSeconds,
    );
    ttl = Duration(
      seconds: allowedSeconds == null
          ? randomSeconds
          : max(0, min(randomSeconds, allowedSeconds - max(0, age))),
    );
    if (directives.containsKey('no-cache') || noStore) ttl = Duration.zero;
    if (ambiguousMaxAge ||
        (directives.containsKey('max-age') && maxAge == null)) {
      ttl = Duration.zero;
    }
  }
  late final bool noStore;
  late Duration ttl;

  static DateTime? _httpDate(String? raw) {
    if (raw == null) return null;
    try {
      return HttpDate.parse(raw);
    } on HttpException {
      return null;
    } on FormatException {
      return null;
    }
  }
}
