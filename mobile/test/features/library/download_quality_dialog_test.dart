import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';

void main() {
  final track = Track(
    key: SongKey(sourceCode: SourceCode('wy'), remoteSongId: '1001'),
    title: '测试歌曲',
    artists: const [ArtistRef(name: '测试歌手')],
    sourceLabel: '网易',
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );

  test('uses runtime source qualities when catalog hints are empty', () {
    final kuwoTrack = Track(
      key: SongKey(sourceCode: SourceCode('kw'), remoteSongId: '2002'),
      title: '酷我歌曲',
      artists: const [ArtistRef(name: '测试歌手')],
      sourceLabel: '酷我',
      qualityHints: const [AudioQuality.standard],
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    final options = downloadQualityOptions(
      tracks: [track, kuwoTrack],
      declaredQualities: {
        SourceCode('wy'): {'320k'},
        SourceCode('kw'): {'flac24bit'},
      },
    );

    expect(
      options,
      equals([
        AudioQuality.high,
        AudioQuality.hires,
      ]),
    );
  });

  test('does not use song hints when the source has no declaration', () {
    final hinted = Track(
      key: track.key,
      title: track.title,
      artists: track.artists,
      sourceLabel: track.sourceLabel,
      qualityHints: const [AudioQuality.high],
      createdAt: track.createdAt,
      updatedAt: track.updatedAt,
    );

    expect(
      downloadQualityOptions(
        tracks: [hinted],
        declaredQualities: const {},
      ),
      isEmpty,
    );
  });
}
