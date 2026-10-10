import 'package:noramusic/domain/models/track.dart';

/// 归一化用户输入的曲目文本：去掉空白与标点，不改动中文字符及其他文字体系中有意义的字母数字。
String normalizeAgentText(String value) =>
    value.trim().toLowerCase().replaceAll(
      RegExp(r'''[\s\-_·•,，。.!！?？:：/\\|()（）\[\]【】{}「」《》'"“”‘’]+'''),
      '',
    );

/// 判断曲目是否命中查询歌手：任一歌手名与查询互为包含即算匹配，空查询恒匹配。
bool agentArtistMatches(Track track, String artist) {
  final query = normalizeAgentText(artist);
  if (query.isEmpty) return true;
  return track.artists.any((item) {
    final name = normalizeAgentText(item.name);
    return name == query || name.contains(query) || query.contains(name);
  });
}

/// 为单个候选曲目打分：歌名与歌手的精确匹配权重远高于 live、伴奏、翻唱等版本标记差异。
int scoreAgentTrack(Track track, {required String query, String? artist}) {
  final title = normalizeAgentText(track.title);
  final wanted = normalizeAgentText(query);
  if (title.isEmpty || wanted.isEmpty) return -100000;

  var score = 0;
  if (title == wanted) {
    score += 1000;
  } else if (title.contains(wanted) || wanted.contains(title)) {
    score += 650;
  } else {
    final titleTokens = _tokens(track.title);
    final queryTokens = _tokens(query);
    final overlap = queryTokens.where(titleTokens.contains).length;
    score += overlap * 100;
  }

  if (artist != null && artist.trim().isNotEmpty) {
    final wantedArtist = normalizeAgentText(artist);
    final exactArtist = track.artists.any(
      (item) => normalizeAgentText(item.name) == wantedArtist,
    );
    score += exactArtist
        ? 420
        : (agentArtistMatches(track, artist) ? 220 : -360);
  }

  final lowerTitle = track.title.toLowerCase();
  if (!_containsVersionMarker(query) &&
      RegExp(
        r'(live|现场|伴奏|instrumental|karaoke|翻唱|cover|remix)',
        caseSensitive: false,
      ).hasMatch(lowerTitle)) {
    score -= 90;
  }
  return score;
}

/// 对候选曲目按分数从高到低排序并剔除低分结果；先按曲目 key 去重，避免同一首歌重复出现。
List<Track> rankAgentTracks(
  Iterable<Track> tracks, {
  required String query,
  String? artist,
  int minimumScore = 100,
}) {
  final indexed = <String, Track>{};
  for (final track in tracks) {
    indexed.putIfAbsent(track.key.toString(), () => track);
  }
  final ranked = [
    for (final entry in indexed.entries)
      (
        track: entry.value,
        score: scoreAgentTrack(entry.value, query: query, artist: artist),
      ),
  ]..removeWhere((item) => item.score < minimumScore);
  ranked.sort((a, b) => b.score.compareTo(a.score));
  return [for (final item in ranked) item.track];
}

/// 在 CJK 字符边界处切分归一化文本，用于中文歌名的 token 重叠打分。
List<String> _tokens(String value) =>
    normalizeAgentText(value)
        .split(RegExp(r'(?<=[\u4e00-\u9fff])|(?=[\u4e00-\u9fff])'))
        .where((item) => item.isNotEmpty)
        .toList(growable: false);

/// 文本中是否含有 live、现场、伴奏、翻唱等版本标记词。
bool _containsVersionMarker(String value) => RegExp(
  r'(live|现场|伴奏|instrumental|karaoke|翻唱|cover|remix)',
  caseSensitive: false,
).hasMatch(value);
