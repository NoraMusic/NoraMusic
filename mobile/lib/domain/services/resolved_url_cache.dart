import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';

/// 一条已解析 URL 的缓存项。
///
/// 解析出的 URL 是普通 CDN 直链，脚本未声明有效期（unknown TTL），因此宿主
/// 侧按不超过 [ResolvedUrlCache.maxTtl] 的本地期限缓存，过期即丢弃重新解析。
/// 读取和命中都不续期，避免把临时直链当成长期资产。
final class ResolvedUrlCacheEntry {
  /// 创建缓存项，记录直链、音质、平台、解析时刻与运行时代次。
  const ResolvedUrlCacheEntry({
    required this.url,
    required this.quality,
    required this.platform,
    required this.resolvedAt,
    required this.runtimeGeneration,
  });

  final String url;
  final String quality;
  final SourceCode platform;

  /// 解析时的单调时间点，用于 TTL 判定，不受系统校时影响。
  final Duration resolvedAt;

  /// 解析该 URL 时的运行时代次；切换音源后不得继续命中旧直链。
  final int runtimeGeneration;
}

/// 解析 URL 的短期限缓存。
///
/// 播放缓存与用户下载资产分开：这里只缓存"解析结果直链"，不是音频字节，
/// 也不会在用户未点击下载时提升为下载。键是 `曲目 + 音质`。
final class ResolvedUrlCache {
  /// 创建解析 URL 缓存；[maxTtl] 必须为正。
  ResolvedUrlCache({
    required this.clock,
    this.maxTtl = defaultMaxTtl,
  }) {
    if (maxTtl <= Duration.zero) {
      throw FormatException('Resolved URL cache TTL must be positive');
    }
  }

  /// unknown TTL 的保守上限：10 分钟。
  static const Duration defaultMaxTtl = Duration(minutes: 10);

  final MonotonicClock clock;
  final Duration maxTtl;
  final Map<String, ResolvedUrlCacheEntry> _entries = {};

  /// 当前缓存条目数量。
  int get length => _entries.length;

  /// 由曲目主键与音质拼出缓存键 `key#quality`。
  static String keyFor(SongKey key, String quality) => '$key#$quality';

  /// 命中且未过期才返回；过期项顺手清除。命中不续期。
  ResolvedUrlCacheEntry? get(SongKey key, String quality) {
    final cacheKey = keyFor(key, quality);
    final entry = _entries[cacheKey];
    if (entry == null) return null;
    if (clock.now() - entry.resolvedAt > maxTtl) {
      _entries.remove(cacheKey);
      return null;
    }
    return entry;
  }

  /// 写入或覆盖某曲目某音质的解析结果；直接替换同键旧条目，不做合并。
  void put(SongKey key, ResolvedUrlCacheEntry entry) {
    _entries[keyFor(key, entry.quality)] = entry;
  }

  /// 失效某曲目（可限定音质）。播放失败 / 403 / 410 时调用，触发一次有界重解析。
  void invalidate(SongKey key, {String? quality}) {
    if (quality != null) {
      _entries.remove(keyFor(key, quality));
      return;
    }
    final prefix = '$key#';
    _entries.removeWhere((k, _) => k.startsWith(prefix));
  }

  /// 清空全部缓存条目（如停用音源或用户清理播放缓存时调用）。
  void clear() => _entries.clear();
}
