import 'package:noramusic/domain/models/song_key.dart';

enum PlaybackOrigin {
  singleTrack,
  playlist,
  album,
  search,
  favorites,
  recent,
  room,
  local,
}

enum PlaybackMode { sequence, listLoop, shuffle, singleLoop }

enum IncompleteReason { userSelectedLoaded, limitReached }

final class QueueEntry {
  QueueEntry({
    required this.queueEntryId,
    required this.trackKey,
    required this.titleSnapshot,
    required this.artistSnapshot,
    this.coverSnapshot,
    this.sourcePlaylistId,
    required this.sourceContextId,
    required this.insertedAt,
    this.requestedBy,
  }) {
    if (queueEntryId.trim().isEmpty ||
        sourceContextId.trim().isEmpty ||
        titleSnapshot.trim().isEmpty) {
      throw FormatException('Queue entry identity and title are required');
    }
  }

  final String queueEntryId;
  final SongKey trackKey;
  final String titleSnapshot;
  final String artistSnapshot;
  final Uri? coverSnapshot;
  final String? sourcePlaylistId;
  final String sourceContextId;
  final DateTime insertedAt;
  final String? requestedBy;
}

final class PlaybackContext {
  PlaybackContext({
    required this.contextId,
    required this.origin,
    required List<QueueEntry> entries,
    required this.currentIndex,
    required this.mode,
    required this.createdAt,
    this.isComplete = true,
    this.incompleteReason,
  }) : entries = List.unmodifiable(entries) {
    if (contextId.trim().isEmpty ||
        entries.isEmpty ||
        currentIndex < 0 ||
        currentIndex >= entries.length ||
        entries.any((item) => item.sourceContextId != contextId) ||
        entries.map((item) => item.queueEntryId).toSet().length !=
            entries.length ||
        (isComplete ? incompleteReason != null : incompleteReason == null)) {
      throw FormatException('Invalid playback context');
    }
  }

  final String contextId;
  final PlaybackOrigin origin;
  final List<QueueEntry> entries;
  final int currentIndex;
  final PlaybackMode mode;
  final DateTime createdAt;
  final bool isComplete;
  final IncompleteReason? incompleteReason;
}
