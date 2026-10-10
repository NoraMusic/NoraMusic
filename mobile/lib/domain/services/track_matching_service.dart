import 'dart:math';

import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

/// 跨平台曲目匹配服务：为原曲目在目标平台搜索并挑选最可信的匹配版本。
final class TrackMatchingService {
  /// 以目录仓库创建匹配服务。
  const TrackMatchingService(this.catalog);
  final MusicCatalogRepository catalog;

  /// 在 [platform] 上按「标题 + 歌手」搜索，返回排名最优的匹配曲目；
  /// 无法确定唯一匹配时返回 null，避免误播同名他人版本。
  Future<Track?> findBest(
    Track original,
    SourceCode platform,
    RequestScope scope,
  ) async {
    final result = await RequestLifetime(scope).wait(
      catalog.search(
        SearchRequest(
          query: '${original.title} ${original.artists.first.name}',
          source: platform,
          pageSize: 8,
        ),
        scope: scope,
      ),
    );
    return rankTrackMatches(
      original,
      result.tracks.take(8).where((t) => t.key.sourceCode == platform).toList(),
    ).firstOrNull;
  }
}

/// 对候选曲目做归一化排名：标题与歌手归一化相等、时长接近且去重后，
/// 按时长差升序排列；第一名与第二名时长差相同时视为歧义，返回空列表。
List<Track> rankTrackMatches(Track original, List<Track> candidates) {
  String normalize(String value) => value.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]', unicode: true),
    '',
  );
  final artists = original.artists.map((a) => normalize(a.name)).toSet();
  final seen = <SongKey>{};
  var matches = candidates
      .where(
        (candidate) =>
            candidate.providerPayload != null &&
            normalize(candidate.title) == normalize(original.title) &&
            candidate.artists.any((a) => artists.contains(normalize(a.name))) &&
            (original.duration == null ||
                candidate.duration == null ||
                (candidate.duration! - original.duration!).inMilliseconds
                        .abs() <=
                    max(10000, original.duration!.inMilliseconds ~/ 20)) &&
            seen.add(candidate.key),
      )
      .toList();
  final timed = matches
      .where((t) => original.duration != null && t.duration != null)
      .toList();
  if (timed.isEmpty) return matches.length == 1 ? matches : [];
  matches = timed;
  int gap(Track t) => (t.duration! - original.duration!).inMilliseconds.abs();
  matches.sort((a, b) => gap(a).compareTo(gap(b)));
  if (matches.length > 1 && gap(matches[0]) == gap(matches[1])) return [];
  return matches;
}
