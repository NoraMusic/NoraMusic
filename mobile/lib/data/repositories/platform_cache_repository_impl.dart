import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

/// 平台缓存仓库实现：内容指纹键、请求去重（in-flight 合并）、
/// 条件请求（ETag / Last-Modified）刷新与状态流广播。
final class PlatformCacheRepositoryImpl implements PlatformCacheRepository {
  /// 注入持久化存储 [store]；[clock] 可替换以便测试时间行为。
  PlatformCacheRepositoryImpl({required this.store, DateTime Function()? clock})
    : _clock = clock ?? _utcNow;

  static DateTime _utcNow() => DateTime.now().toUtc();

  /// 封面等长期缓存靠身份指纹与显式失效更新。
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

  /// 计算缓存键：对身份五元组做 JSON 规范化（Map 键排序）后取 sha256，
  /// 保证参数顺序不影响键值。
  @override
  String keyFor(CacheIdentity identity) {
    // 递归把嵌套 Map 转成按键排序的 SplayTreeMap，使 JSON 输出确定。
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

  /// 订阅某键的缓存状态：先监听事件流，若期间无事件再补发一次磁盘读取，
  /// 避免「读取晚于发布」造成的重复或漏报。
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

  DateTime _expiresAt(String resourceType, DateTime lastValidatedAt) =>
      switch (resourceType) {
        'search' ||
        'playlistSearch' ||
        'charts' ||
        'chartPeriods' ||
        'chartTracks' ||
        'recommendedPlaylists' ||
        'qishuiRecommendations' ||
        'playlistCategories' ||
        'playlistCategoryInfo' ||
        'playlist' ||
        'playlistDetail' ||
        'playlistInfo' ||
        'playlistTracks' ||
        'trackDetails' ||
        'comments' => lastValidatedAt.add(const Duration(minutes: 15)),
        _ => retainedUntil,
      };

  /// 旧快照可用于回源失败时的降级展示。
  CacheSnapshot _snapshot(CacheEntry? entry) => CacheSnapshot(
    phase: entry == null
        ? CachePhase.absent
        : _expiresAt(
            entry.resourceType,
            entry.lastValidatedAt,
          ).isAfter(_clock())
        ? CachePhase.fresh
        : CachePhase.stale,
    entry: entry,
  );

  /// 向所有 [watchCacheState] 订阅者广播键状态变化（`*` 表示全库）。
  void _emit(String key, CacheSnapshot state) {
    if (_disposed) return;
    _events.add((key, state));
  }

  /// 读取或刷新缓存：命中且校验通过直接返回；否则合并到同一 in-flight
  /// 刷新。generation/epoch 用于探测等待期间发生的失效或清空并转为取消。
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
    var cached = lyricResponseResources.contains(identity.resourceType)
        ? null
        : await lifetime.wait(store.read(key));
    if ((_generations[key] ?? 0) != generation ||
        _disposed ||
        epoch != _epoch) {
      throw requestFailure('Cancelled');
    }
    if (!forceRefresh && cached != null) {
      try {
        validate(cached.body);
        final snapshot = _snapshot(cached);
        if (snapshot.phase == CachePhase.fresh) return snapshot;
      } catch (error) {
        if (error is! FormatException &&
            !(error is CatalogException &&
                error.error.code == ErrorCodes.catalogSchemaChanged)) {
          rethrow;
        }
        // 持久化数据已损坏，不能当作一次新鲜命中，删掉后重新拉取。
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

  /// 判断某次刷新是否仍是该键的有效在途请求（未销毁、未取消、未被替换）。
  bool _current(String key, _Flight flight) =>
      !_disposed &&
      !flight.cancel.isCancelled &&
      identical(_flights[key], flight);

  // 失效删除与刷新写入必须按调用顺序落库，否则旧写入会覆盖失效结果。
  /// 同一 key 的写操作排队串行执行。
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

  /// 实际刷新流程：发条件请求，谨慎采纳 304（校验旧正文与 ETag 一致），
  /// 失败时回退为无条件请求一次；写入前后反复确认 flight 仍有效，
  /// 被取消则回滚为旧条目，保证库内容与调用方看到的结果一致。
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
        // 304 不可采信时只做一次无条件重试，沿用同一取消信号与截止时间。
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
      // 只保留缓存协议元数据，绝不明文存放响应凭据或任意响应头。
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
      final transient = lyricResponseResources.contains(identity.resourceType);
      final noStore =
          transient ||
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
        expiresAt: _expiresAt(identity.resourceType, now),
      );
      if (!transient) {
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
      }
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
      // 校验失败的刷新绝不伪装成成功的 fresh 读取结果。
      rethrow;
    } finally {
      if (identical(_flights[key], flight)) _flights.remove(key);
    }
  }

  /// 主动失效某键：递增代数、取消在途刷新、删库并广播 absent。
  @override
  Future<void> invalidate(String key) async {
    _generations[key] = (_generations[key] ?? 0) + 1;
    _flights.remove(key)?.cancel.cancel();
    await _serial(key, () => store.remove(key));
    _emit(key, const CacheSnapshot(phase: CachePhase.absent));
  }

  /// 清空全部缓存：递增 epoch 作废所有在途读、取消全部刷新，
  /// 等既有写完成后一次性删库；并发调用复用同一 Future。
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

  /// 释放仓库：取消全部在途刷新，等写队列收尾后关闭事件流。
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

/// 一次进行中的刷新：携带调度代数与优先级、独立取消信号和订阅计数，
/// 计数归零时由最后退出的等待者取消刷新并清理。
final class _Flight {
  /// 以请求代数与调度优先级创建在途刷新。
  _Flight(this.generation, this.priority);
  final int generation;
  final RequestPriority priority;
  final cancel = CancellationSignal();
  int subscribers = 0;
  late final Future<CacheSnapshot> result;
}
