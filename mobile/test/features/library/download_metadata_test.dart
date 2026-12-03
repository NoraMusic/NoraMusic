import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/download_metadata.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/application/cover_artwork.dart'
    show downloadedCoverPath;
import 'package:noramusic/features/library/application/local_music.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final key = SongKey(sourceCode: SourceCode.kw, remoteSongId: '1001');
  final lyrics = LyricsDocument(
    trackKey: key,
    lines: [LyricLine(start: const Duration(seconds: 1), text: '测试歌词')],
    fetchedAt: DateTime.utc(2026, 1, 1),
  );

  Track track({bool withAlbum = true}) => Track(
    key: key,
    title: '测试歌曲',
    artists: const [ArtistRef(name: '测试艺人')],
    album: withAlbum ? const AlbumRef(title: '测试专辑') : null,
    coverUrl: Uri.parse('https://example.com/cover.jpg'),
    sourceLabel: '酷我',
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );

  Future<File> audioFixture() async {
    final directory = await Directory.systemTemp.createTemp('nora-metadata-');
    addTearDown(() => directory.delete(recursive: true));
    // The fake writer does not decode audio, but the service still validates
    // the container before publishing the tagged copy.
    return File('${directory.path}/song.mp3')
      ..writeAsBytesSync(<int>[..."ID3".codeUnits, ...List.filled(32, 0)]);
  }

  for (final cachedLyrics in [null, lyrics]) {
    final source = cachedLyrics == null ? 'catalog' : 'playback cache';
    test(
      'writes lyrics from the $source alongside the cover tags',
      () async {
        final file = await audioFixture();
        final writer = RecordingWriter();
        var loads = 0;
        final service = FileDownloadMetadataService(
          loadDetails: (value, _) async => value,
          loadLyrics: (_, _) async {
            loads++;
            return lyrics;
          },
          loadCover: (_, _) async => Uint8List.fromList(<int>[1, 2, 3]),
          writer: writer,
        );

        final outcome = await service.process(
          track(),
          file.path,
          const DownloadRules(),
          ServiceCall(),
          cachedLyrics: cachedLyrics,
        );

        expect(outcome.pendingReason, isNull);
        expect(loads, cachedLyrics == null ? 1 : 0);
        expect(writer.lyrics, '[00:01.00]测试歌词\n');
        expect(writer.cover, orderedEquals(<int>[1, 2, 3]));
      },
    );
  }

  test('details failure does not discard cover and lyrics', () async {
    final file = await audioFixture();
    final writer = RecordingWriter();
    final service = FileDownloadMetadataService(
      loadDetails: (_, _) async =>
          throw const ServiceFailure('NETWORK_UNAVAILABLE'),
      loadLyrics: (_, _) async => lyrics,
      loadCover: (_, _) async => Uint8List.fromList(<int>[4, 5, 6]),
      writer: writer,
    );

    final outcome = await service.process(
      track(withAlbum: false),
      file.path,
      const DownloadRules(),
      ServiceCall(),
    );

    expect(outcome.pendingReason, contains('歌曲资料'));
    expect(writer.lyrics, '[00:01.00]测试歌词\n');
    expect(writer.cover, orderedEquals(<int>[4, 5, 6]));
  });

  test('lyrics failure still embeds the resolved cover for retry', () async {
    final file = await audioFixture();
    final writer = RecordingWriter();
    final service = FileDownloadMetadataService(
      loadDetails: (value, _) async => value,
      loadLyrics: (_, _) async =>
          throw const ServiceFailure('NETWORK_UNAVAILABLE'),
      loadCover: (_, _) async => Uint8List.fromList(<int>[7, 8, 9]),
      writer: writer,
    );

    final outcome = await service.process(
      track(),
      file.path,
      const DownloadRules(),
      ServiceCall(),
    );

    expect(outcome.pendingReason, contains('歌词'));
    expect(writer.lyrics, isNull);
    expect(writer.cover, orderedEquals(<int>[7, 8, 9]));
  });

  test('falls back to the task cover when refreshed details only expose a thumbnail', () async {
    final file = await audioFixture();
    final writer = RecordingWriter();
    final original = track();
    final refreshed = Track(
      key: original.key,
      title: original.title,
      artists: original.artists,
      album: original.album,
      coverUrl: Uri.parse('https://example.com/thumbnail.jpg'),
      sourceLabel: original.sourceLabel,
      createdAt: original.createdAt,
      updatedAt: original.updatedAt,
    );
    final service = FileDownloadMetadataService(
      loadDetails: (_, _) async => refreshed,
      loadLyrics: (_, _) async => lyrics,
      loadCover: (value, _) async => value.coverUrl == refreshed.coverUrl
          ? null
          : Uint8List.fromList(<int>[8, 9, 10]),
      writer: writer,
    );

    final outcome = await service.process(
      original,
      file.path,
      const DownloadRules(),
      ServiceCall(),
    );

    expect(outcome.pendingReason, isNull);
    expect(writer.cover, orderedEquals(<int>[8, 9, 10]));
  });

  test(
    'saves, reads and removes artwork for a download without a tag writer',
    () async {
      final file = await audioFixture();
      final audio = await file.readAsBytes();
      final repository = LocalMusicRepository(
        LocalAudioDirectories(
          downloads: () async => file.parent,
          cache: () async => file.parent,
        ),
      );
      final cancellation = CancellationSignal();
      addTearDown(cancellation.cancel);
      final local = (await repository.scan(cancellation)).single;
      expect((await repository.readTags(local))?.artwork, isNull);

      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
          .drawColor(const ui.Color(0xff106896), ui.BlendMode.src);
      final picture = recorder.endRecording();
      final cover = picture.toImageSync(64, 64);
      final bytes = (await cover.toByteData(format: ui.ImageByteFormat.png))!
          .buffer
          .asUint8List();
      cover.dispose();
      picture.dispose();
      final service = FileDownloadMetadataService(
        loadDetails: (value, _) async => value,
        loadLyrics: (_, _) async => lyrics,
        loadCover: (_, _) async => bytes,
        writer: null,
      );
      final call = ServiceCall();
      addTearDown(call.finish);
      final outcome = await service.process(
        track(),
        file.path,
        const DownloadRules(),
        call,
      );
      expect(outcome.pendingReason, isNull);
      expect(await file.readAsBytes(), orderedEquals(audio));
      repository.invalidate();
      expect(
        (await repository.readArtwork(local.track.key))?.bytes,
        orderedEquals(bytes),
      );
      expect((await repository.readTags(local))?.artwork, orderedEquals(bytes));

      await repository.delete(local);
      expect(await File(downloadedCoverPath(file.path)).exists(), isFalse);
    },
  );

  test('accepts the 700px cover used by the direct playback route', () {
    final png = Uint8List(24)
      ..setAll(0, <int>[
        0x89,
        0x50,
        0x4e,
        0x47,
        0x0d,
        0x0a,
        0x1a,
        0x0a,
        0,
        0,
        0,
        0,
        0x49,
        0x48,
        0x44,
        0x52,
        0,
        0,
        0x02,
        0xbc,
        0,
        0,
        0x02,
        0xbc,
      ]);

    expect(decodeDownloadCover(base64Encode(png)), orderedEquals(png));
  });

  test('accepts Migu WebP covers and preserves their MIME type', () {
    final webp = Uint8List(30)
      ..setAll(0, <int>[
        0x52,
        0x49,
        0x46,
        0x46,
        0,
        0,
        0,
        0,
        0x57,
        0x45,
        0x42,
        0x50,
        0x56,
        0x50,
        0x38,
        0x58,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0xbb,
        0x02,
        0,
        0xbb,
        0x02,
        0,
      ]);

    expect(decodeDownloadCover(base64Encode(webp)), orderedEquals(webp));
    expect(coverMimeType(webp), 'image/webp');
  });
}

final class RecordingWriter implements DownloadTagWriter {
  String? lyrics;
  Uint8List? cover;

  @override
  Future<void> write(
    File file, {
    String? title,
    String? artist,
    String? album,
    String? lyrics,
    Uint8List? cover,
    String? coverMime,
  }) async {
    this.lyrics = lyrics;
    this.cover = cover;
    await file.writeAsBytes(<int>[...await file.readAsBytes(), 0xff]);
  }
}
