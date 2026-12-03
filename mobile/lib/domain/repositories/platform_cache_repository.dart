import 'package:noramusic/domain/models/request_scope.dart';

/// 歌词请求共享在途响应，解析后的歌词随音频文件缓存持久化。
const lyricResponseResources = {'lyrics', 'lyricsSearch', 'translatedLyrics'};

/// 缓存条目所处阶段：缺失、新鲜、过期、刷新中、刷新失败。
enum CachePhase { absent, fresh, stale, refreshing, refreshFailed }

/// 缓存身份：由音源、适配器版本、资源类型、参数与 vary 指纹共同确定一条缓存。
final class CacheIdentity {
  /// 创建缓存身份；[parameters] 以不可变 Map 保存。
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

  /// 影响表征的所有响应头与凭据身份的摘要；绝不在此放入凭据本身。
  final String varyFingerprint;
}

/// 缓存加载器返回的原始响应（状态码、响应头与可选 body）。
final class CacheResponse {
  /// 创建缓存响应；响应头键统一转为小写并以不可变 Map 保存。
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

/// 落库的缓存条目：与身份对应的响应体、响应头与新鲜度时间戳。
final class CacheEntry {
  /// 创建缓存条目。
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

/// 某一时刻缓存的快照：阶段、可选条目与可选错误，供 UI 观察缓存状态。
final class CacheSnapshot {
  /// 创建缓存快照。
  const CacheSnapshot({required this.phase, this.entry, this.error});
  final CachePhase phase;
  final CacheEntry? entry;
  final Object? error;
}

/// 平台缓存的持久化存储接口。
abstract interface class PlatformCacheStore {
  /// 按 key 读取缓存条目，不存在返回 null。
  Future<CacheEntry?> read(String key);
  /// 写入或覆盖指定缓存条目。
  Future<void> write(CacheEntry entry);
  /// 删除指定 key 的缓存。
  Future<void> remove(String key);
  /// 清空缓存。
  Future<void> clear(RequestScope scope);
}

/// 缓存未命中或需刷新时的加载回调：可携带条件请求头，返回原始响应。
typedef CacheLoader = Future<CacheResponse> Function(
  Map<String, String> conditionalHeaders,
  RequestScope scope,
);

/// 平台响应缓存仓库：负责按身份命中/刷新缓存、去重并发请求并对外暴露缓存状态。
abstract interface class PlatformCacheRepository {
  /// 由缓存身份计算稳定缓存 key。
  String keyFor(CacheIdentity identity);
  /// 观察指定 key 的缓存状态变化流。
  Stream<CacheSnapshot> watchCacheState(String key);
  /// 读取缓存；未命中或过期时经 [load] 拉取、用 [validate] 校验响应后落库，
  /// [forceRefresh] 可跳过新鲜度检查强制刷新。
  Future<CacheSnapshot> get(
    CacheIdentity identity, {
    required RequestScope scope,
    required CacheLoader load,
    required void Function(String body) validate,
    bool forceRefresh = false,
  });
  /// 使指定 key 的缓存失效。
  Future<void> invalidate(String key);
  /// 清空全部缓存。
  Future<void> clear(RequestScope scope);
  /// 释放仓库持有的资源。
  Future<void> dispose();
}
