import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

final class PlatformCacheRepositoryImpl implements PlatformCacheRepository {
  PlatformCacheRepositoryImpl({required this.store, DateTime Function()? clock})
    : _clock = clock ?? _utcNow;

  static DateTime _utcNow() => DateTime.now().toUtc();
  static final retainedUntil = DateTime.utc(9999);
  final PlatformCacheStore store;
  final DateTime Function() _clock;
  final _flights = <String, _Flight>{};
  final _events = StreamController<(String, CacheSnapshot)>.broadcast(
    sync: true,
  );
  final _locks = <String, Future<void>>{};
  final _generations = <String, int>{};
  bool _disposed = false;
  int _epoch = 0;
  Future<void>? _clearing;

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
    void publish(CacheSnapshot snapshot) {
      if (cancelled || _disposed) return;
      final entry = snapshot.entry;
      final current = snapshot.phase == CachePhase.fresh
          ? _snapshot(entry)
          : snapshot;
      sink.addSync(current);
    }

    final sub = _events.stream
        .where((e) => e.$1 == key || e.$1 == '*')
        .listen(
          (e) {
            eventReceived = true;
            publish(e.$2);
          },
          onDone: () {
            sink.close();
          },
        );
    Future<void>(() async {
      if (cancelled || _disposed) return;
      try {
        final entry = await store.read(key);
        if (!eventReceived) publish(_snapshot(entry));
      } catch (error, stack) {
        if (!cancelled && !_disposed) sink.addError(error, stack);
      }
    });
    sink.onCancel = () {
      cancelled = true;
      return sub.cancel();
    };
  });

  CacheSnapshot _snapshot(CacheEntry? entry) => CacheSnapshot(
    phase: entry == null ? CachePhase.absent : CachePhase.fresh,
    entry: entry,
  );

  void _emit(String key, CacheSnapshot state) {
    if (_disposed) return;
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
    final clearing = _clearing;
    if (clearing != null) await lifetime.wait(clearing);
    final epoch = _epoch;
    final key = keyFor(identity);
    final generation = _generations[key] ?? 0;
    var cached = await lifetime.wait(store.read(key));
    if ((_generations[key] ?? 0) != generation ||
        _disposed ||
        epoch != _epoch) {
      throw requestFailure('Cancelled');
    }
    if (!forceRefresh && cached != null) {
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
    if ((_generations[key] ?? 0) != generation ||
        _disposed ||
        epoch != _epoch) {
      throw requestFailure('Cancelled');
    }
    var flight = _flights[key];
    if (flight == null) {
      flight = _Flight(scope.generation, scope.priority);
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
      priority: flight.priority,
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
      final noStore =
          (headers['cache-control'] ?? '')
              .split(',')
              .any((value) => value.trim().toLowerCase() == 'no-store') ||
          (headers['vary'] ?? '')
              .split(',')
              .any((value) => value.trim() == '*');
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
        expiresAt: retainedUntil,
      );
      await _serial(key, () async {
        if (!_current(key, flight)) return;
        if (noStore) {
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
        noStore ? const CacheSnapshot(phase: CachePhase.absent) : result,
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
  Future<void> clear(RequestScope scope) {
    if (_disposed) throw StateError('Cache repository disposed');
    if (_clearing case final current?) return current;
    RequestLifetime(scope).check();
    _epoch++;
    for (final flight in _flights.values) {
      flight.cancel.cancel();
    }
    _flights.clear();
    final result = _clearing = () async {
      await Future.wait(_locks.values.toList());
      await store.clear(scope);
      _emit('*', const CacheSnapshot(phase: CachePhase.absent));
    }();
    return result.whenComplete(() => _clearing = null);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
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
  _Flight(this.generation, this.priority);
  final int generation;
  final RequestPriority priority;
  final cancel = CancellationSignal();
  int subscribers = 0;
  late final Future<CacheSnapshot> result;
}
