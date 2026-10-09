import 'package:noramusic/domain/models/track.dart';

/// Normalizes user-facing music text without changing Chinese characters or
/// meaningful letters/numbers from other writing systems.
String normalizeAgentText(String value) =>
    value.trim().toLowerCase().replaceAll(
      RegExp(r'''[\s\-_·•,，。.!！?？:：/\\|()（）\[\]【】{}「」《》'"“”‘’]+'''),
      '',
    );

bool agentArtistMatches(Track track, String artist) {
  final query = normalizeAgentText(artist);
  if (query.isEmpty) return true;
  return track.artists.any((item) {
    final name = normalizeAgentText(item.name);
    return name == query || name.contains(query) || query.contains(name);
  });
}

/// Scores one candidate. Exact title and artist matches dominate version
/// labels such as live, instrumental, accompaniment, and cover.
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

List<String> _tokens(String value) =>
    normalizeAgentText(value)
        .split(RegExp(r'(?<=[\u4e00-\u9fff])|(?=[\u4e00-\u9fff])'))
        .where((item) => item.isNotEmpty)
        .toList(growable: false);

bool _containsVersionMarker(String value) => RegExp(
  r'(live|现场|伴奏|instrumental|karaoke|翻唱|cover|remix)',
  caseSensitive: false,
).hasMatch(value);
