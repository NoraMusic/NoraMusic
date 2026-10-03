import 'package:flutter/material.dart';
import 'package:noramusic/domain/models/track.dart';

/// Canonical queue projection used by the player UI.
///
/// Catalog and local tracks are both represented by [Track]. The projection
/// keeps queue presentation independent from repository models while retaining
/// the original catalog item when one is available.
final class PlaybackQueueItem {
  const PlaybackQueueItem({required this.track, this.catalogTrack});

  final Track track;
  final Track? catalogTrack;

  String get id => track.key.toString();
  String get title => track.title;
  String get artist => track.artists.map((item) => item.name).join('、');
  String? get album => track.album?.title;
  String get source => track.sourceLabel;
  List<Color> get coverGradient => const [Color(0xFF475569), Color(0xFF0EA5E9)];
  Duration get duration => track.duration ?? Duration.zero;
  String get durationText {
    final total = duration.inSeconds;
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  String get firstChar => title.isEmpty ? '?' : title.characters.first;
}
