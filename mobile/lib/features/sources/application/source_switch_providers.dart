import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';

/// 曲目 -> 可用资源匹配缓存的 provider（持久化到本地库文档）。
final trackMatchCacheProvider = Provider<TrackMatchCache>(
  (ref) => PersistentTrackMatchCache(ref.watch(libraryPersistenceProvider)),
);

/// 播放失败自动换源协调器的 provider，串起目录、解析器与匹配缓存。
final sourceSwitchCoordinatorProvider = Provider(
  (ref) => SourceSwitchCoordinator(
    catalog: ref.watch(musicCatalogRepositoryProvider),
    resolver: ref.watch(trackResolverProvider),
    matches: ref.watch(trackMatchCacheProvider),
  ),
);

/// 基于 [LibraryPersistence] 文档存储的曲目匹配缓存。
/// 条目附带元数据指纹，曲目信息变化后自动失效，避免旧匹配污染。
final class PersistentTrackMatchCache implements TrackMatchCache {
  /// 构造时即从持久化文档读入既有匹配条目。
  PersistentTrackMatchCache(this.persistence)
    : _entries = persistence.read(documentKey) ?? {};
  /// 匹配数据在持久化库中的文档键。
  static const documentKey = 'track-source-matches';
  final LibraryPersistence persistence;
  final Map<String, dynamic> _entries;

  /// 生成曲目元数据指纹（标题、歌手、时长、版本号），用于判定缓存是否过期。
  String _metadata(Track track) => jsonEncode([
    track.title,
    track.artists.map((a) => a.name).toList(),
    track.duration?.inMilliseconds,
    track.metadataVersion,
  ]);

  /// 读取原曲目的缓存资源；指纹不符、数据损坏或缺少可用载荷时
  /// 丢弃该条目并返回 null，保证坏缓存不会阻塞播放。
  @override
  Track? get(Track original) {
    final raw = _entries[original.key.toString()];
    if (raw == null) return null;
    try {
      if (raw is! Map || raw['metadata'] != _metadata(original)) {
        forget(original);
        return null;
      }
      final track = restoreLibraryTrack(
        Map<String, dynamic>.from(raw['track'] as Map),
      );
      if (track.providerPayload != null) return track;
    } catch (_) {
      // 可选的匹配缓存损坏不应影响用户访问自己的曲库，静默丢弃即可。
    }
    forget(original);
    return null;
  }

  /// 记录原曲目 -> 可用资源的匹配，附元数据指纹并立即落盘。
  @override
  void remember(Track original, Track resource) {
    _entries[original.key.toString()] = {
      'metadata': _metadata(original),
      'track': storeLibraryTrack(resource),
    };
    _save();
  }

  /// 丢弃指定曲目的匹配条目，仅在确有删除时写回。
  @override
  void forget(Track original) {
    if (_entries.remove(original.key.toString()) != null) _save();
  }

  /// 异步写回持久化；缓存属于非关键数据，失败静默忽略。
  void _save() {
    unawaited(
      persistence.write(documentKey, _entries).catchError((Object _) {}),
    );
  }
}
