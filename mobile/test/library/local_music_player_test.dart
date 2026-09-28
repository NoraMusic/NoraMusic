import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

class _LocalFiles extends LocalMusicNotifier {
  _LocalFiles(this.files);
  final List<LocalAudioFile> files;

  @override
  LocalMusicState build() => LocalMusicState(files: files, scanned: true);
}

class _DelayedTags implements LocalTagReader {
  _DelayedTags(this.first);
  final Completer<LocalAudioTags?> first;

  @override
  Future<LocalAudioTags?> read(File file, {bool includeArtwork = true}) =>
      file.path.contains('first') ? first.future : Future.value(null);
}

class _LocalPlayback implements PlaybackService {
  final events = StreamController<PlaybackState>.broadcast();
  Track? played;
  Object? failure;

  @override
  PlaybackState get currentPlaybackState =>
      PlaybackState(processingState: AudioProcessingState.ready, playing: true);
  @override
  Stream<PlaybackState> get playbackStates => events.stream;
  @override
  MediaItem? get currentMediaItem => null;
  @override
  Stream<MediaItem?> get mediaItems => const Stream.empty();
  @override
  Future<void> play(Track track, {AudioQuality? preferred}) async {
    played = track;
    if (failure != null) throw failure!;
    events.add(currentPlaybackState);
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setSpeed(double speed) async {}
}

void main() {
  test(
    'local playback loads sidecar and discards previous late lyrics',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'nora-local-player-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final first = File('${directory.path}/first.mp3');
      final second = File('${directory.path}/second.mp3');
      await first.writeAsBytes([73, 68, 51, 1]);
      await second.writeAsBytes([73, 68, 51, 1]);
      await File('${directory.path}/second.lrc')
          .writeAsString('[00:03.00]第二首歌词');
      final now = DateTime.now().toUtc();
      LocalAudioFile fixture(File file) => LocalAudioFile(
        track: Track(
          key: SongKey(sourceCode: SourceCode.local, remoteSongId: file.path),
          title: file.uri.pathSegments.last,
          artists: const [ArtistRef.unknown],
          sourceLabel: 'local',
          createdAt: now,
          updatedAt: now,
        ),
        path: file.path,
        origin: LocalAudioOrigin.download,
      );
      final files = [fixture(first), fixture(second)];
      final pending = Completer<LocalAudioTags?>();
      final repository = LocalMusicRepository(
        LocalAudioDirectories(
          downloads: () async => directory,
          cache: () async => directory,
        ),
        tags: _DelayedTags(pending),
      );
      final playback = _LocalPlayback();
      final container = ProviderContainer(
        overrides: [
          appLoggerProvider.overrideWithValue(AppLogger(write: (_) {})),
          audioPlaybackServiceProvider.overrideWithValue(playback),
          localMusicRepositoryProvider.overrideWithValue(repository),
          localMusicProvider.overrideWith(() => _LocalFiles(files)),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await playback.events.close();
      });
      container.listen(playerProvider, (_, _) {});
      final player = container.read(playerProvider.notifier);
      await player.playCatalogTrack(files.first.track);
      await player.playCatalogTrack(files.last.track);
      for (
        var i = 0;
        i < 100 && container.read(playerProvider).lyrics == null;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(container.read(playerProvider).lyrics!.lines.single.text, '第二首歌词');
      pending.complete(const LocalAudioTags(lyrics: '[00:01.00]第一首歌词'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(playerProvider).lyrics!.lines.single.text, '第二首歌词');
    },
  );

  test(
    'local track plays without online metadata; missing file reports error',
    () async {
      final now = DateTime.now().toUtc();
      final track = Track(
        key: SongKey(sourceCode: SourceCode.local, remoteSongId: 'local-file'),
        title: 'Local song',
        artists: const [ArtistRef.unknown],
        sourceLabel: 'local',
        createdAt: now,
        updatedAt: now,
      );
      final playback = _LocalPlayback();
      final logger = AppLogger(write: (_) {});
      var lyricsRequests = 0;
      var commentRequests = 0;
      final container = ProviderContainer(
        overrides: [
          appLoggerProvider.overrideWithValue(logger),
          audioPlaybackServiceProvider.overrideWithValue(playback),
          playerLyricsLoaderProvider.overrideWith(
            (ref) => (Track track, RequestScope scope) async {
              lyricsRequests++;
              return null as LyricsDocument?;
            },
          ),
          playerCommentsLoaderProvider.overrideWith(
            (ref) => (Track track, RequestScope scope, CommentSort sort) async {
              commentRequests++;
              return null as CommentsDocument?;
            },
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await playback.events.close();
      });
      container.listen(playerProvider, (_, _) {});
      final player = container.read(playerProvider.notifier);
      await player.playCatalogTrack(track);
      expect(playback.played?.key, track.key);
      expect(container.read(playerProvider).catalogTrack?.key, track.key);
      expect(lyricsRequests, 0);
      expect(commentRequests, 0);

      playback.failure = const FileSystemException('gone');
      await player.playCatalogTrack(track);
      expect(container.read(playerProvider).playbackError, contains('本地音频已移动'));
    },
  );
}
