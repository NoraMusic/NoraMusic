import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:drift/native.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/domain/playback_session.dart';

Track song(String id, {SourceCode source = SourceCode.kw}) => Track(
  key: SongKey(sourceCode: source, remoteSongId: id),
  title: '歌曲$id',
  artists: const [ArtistRef(name: '歌手')],
  duration: const Duration(seconds: 221),
  sourceLabel: source.value,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

PlaybackSession session(
  List<Track> songs, {
  int current = 1,
  PlaybackMode mode = PlaybackMode.shuffle,
}) => PlaybackSession(
  queue: [
    for (final song in songs)
      PlaybackQueueItem(track: song, catalogTrack: song),
  ],
  currentId: songs.isEmpty ? null : songs[current].key.toString(),
  mode: mode,
  updatedAt: DateTime.utc(2026, 10, 13),
);

class MemorySecrets implements SecretStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

class FakeCloud extends CloudRepository {
  FakeCloud({Map<String, Map<String, dynamic>>? entities})
    : entities = entities ?? {},
      super(CloudStore(NativeDatabase.memory()), MemorySecrets());
  final Map<String, Map<String, dynamic>> entities;
  final batches = <Map<String, dynamic>>[];
  bool failNext = false;
  Completer<void>? gate;

  Future<void> login([String id = 'alice']) async {
    await ready;
    base = Uri.parse('https://music.example');
    account = {'id': id};
    this.session = {};
  }

  @override
  Future<Map<String, dynamic>> syncBatch(
    ServiceCall call,
    Map<String, dynamic> body, {
    String? expectedPartition,
  }) async {
    final accountId = account!['id'];
    batches.add(body);
    if (gate case final pending?) await pending.future;
    if (failNext) {
      failNext = false;
      throw const ServiceFailure('NETWORK_ERROR');
    }
    final operations = (body['operations'] as List)
        .cast<Map<String, dynamic>>();
    for (final op in operations) {
      entities['$accountId:${op['entityId']}'] = {
        'entityType': op['entityType'],
        'entityId': op['entityId'],
        'payload': op['payload'],
      };
    }
    return {
      'ackedOperationIds': [for (final op in operations) op['operationId']],
    };
  }

  @override
  Future<Map<String, dynamic>> syncSnapshotV2(
    ServiceCall call, {
    String? expectedPartition,
  }) async {
    if (gate case final pending?) await pending.future;
    return {
      'entities': [
        for (final entry in entities.entries)
          if (entry.key.startsWith('${account!['id']}:')) entry.value,
      ],
    };
  }
}

class FakePlayback implements PlaybackService {
  final played = <Track>[];
  @override
  PlaybackState get currentPlaybackState => PlaybackState(
    processingState: AudioProcessingState.ready,
    playing: played.isNotEmpty,
  );
  @override
  MediaItem? get currentMediaItem => null;
  @override
  Stream<PlaybackState> get playbackStates => const Stream.empty();
  @override
  Stream<MediaItem?> get mediaItems => const Stream.empty();
  @override
  Future<void> play(
    Track track, {
    AudioQuality? preferred,
    bool offlineOnly = false,
  }) async {
    played.add(track);
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> setVolume(double volume) async {}
}

class FakeLyricsCache extends AudioFileCache {
  FakeLyricsCache()
    : super(directory: () async => throw StateError('Unused directory'));
  @override
  Future<LyricsDocument?> cachedLyrics(SongKey key) async => null;
}
