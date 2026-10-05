import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:path/path.dart' as p;

final class SongFileMetadata {
  const SongFileMetadata({
    required this.path,
    required this.origin,
    this.sizeBytes,
    this.container,
    this.header,
  });

  final String path;
  final SongFileOrigin origin;
  final int? sizeBytes;
  final String? container;
  final LocalAudioHeader? header;
}

enum SongFileOrigin { download, playbackCache }

final class SongMetadata {
  const SongMetadata({required this.track, this.catalog, this.file});

  final PlaybackQueueItem track;
  final Track? catalog;
  final SongFileMetadata? file;
}

final class SongMetadataMissing implements Exception {
  const SongMetadataMissing();
}

const _headerExtensions = {'.mp3', '.flac', '.m4a'};

final songMetadataProvider = FutureProvider.family<SongMetadata, String>((
  ref,
  trackKey,
) async {
  final player = ref.read(playerProvider);
  final track = [
    ...player.queue,
    if (player.currentTrack != null) player.currentTrack!,
  ].where((item) => item.id == trackKey).firstOrNull;
  if (track == null) throw const SongMetadataMissing();

  final local = ref
      .watch(localMusicProvider)
      .files
      .where((item) => item.track.key.toString() == trackKey)
      .firstOrNull;
  final download = ref
      .read(libraryPersistenceProvider)
      .load()
      .downloads
      .where(
        (item) =>
            item.status == 'completed' &&
            item.path != null &&
            item.track.key.toString() == trackKey,
      )
      .firstOrNull;

  String? path;
  var origin = SongFileOrigin.download;
  if (download != null) {
    path = download.path;
  } else if (local != null) {
    path = local.path;
  } else {
    final cachedTrack =
        player.catalogTracks[trackKey] ?? track.catalogTrack ?? track.track;
    final lease = await ref.read(audioFileCacheProvider).acquire(cachedTrack, null);
    if (lease != null) {
      path = lease.file.path;
      origin = SongFileOrigin.playbackCache;
      lease.release();
    }
  }

  SongFileMetadata? file;
  if (path != null) {
    final handle = File(path);
    int? sizeBytes;
    try {
      sizeBytes = await handle.length().timeout(const Duration(seconds: 3));
    } catch (_) {
      sizeBytes = null;
    }
    final extension = p.extension(path).toLowerCase();
    var header = local?.tags?.header;
    if (header == null && _headerExtensions.contains(extension)) {
      try {
        final repository = ref.read(localMusicRepositoryProvider);
        header =
            (await (local == null
                        ? repository.tags.read(handle)
                        : repository.readTags(local))
                    .timeout(const Duration(seconds: 5)))
                ?.header;
      } catch (_) {
        header = null;
      }
    }
    final container = extension.replaceFirst('.', '').toUpperCase();
    file = SongFileMetadata(
      path: path,
      origin: origin,
      sizeBytes: sizeBytes,
      container: container.isEmpty ? null : container,
      header: header,
    );
  }
  return SongMetadata(
    track: track,
    catalog: player.catalogTracks[trackKey],
    file: file,
  );
});
