import 'dart:math';

import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

final class TrackMatchingService {
  const TrackMatchingService(this.catalog);
  final MusicCatalogRepository catalog;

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
