import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';

class _FixtureLocalMusic extends LocalMusicNotifier {
  _FixtureLocalMusic(this.files);
  final List<LocalAudioFile> files;

  @override
  LocalMusicState build() => LocalMusicState(files: files, scanned: true);

  @override
  Future<void> refresh() async {}
}

class _Tags implements LocalTagReader {
  _Tags(this.value);
  final LocalAudioTags? value;

  @override
  Future<LocalAudioTags?> read(File file, {bool includeArtwork = true}) async =>
      value;
}

void main() {
  late Directory root;
  late Directory downloads;
  late Directory cache;
  late LocalAudioDirectories directories;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('nora-local-test-');
    downloads = Directory('${root.path}/downloads');
    cache = Directory('${root.path}/cache');
    await downloads.create();
    await cache.create();
    directories = LocalAudioDirectories(
      downloads: () async => downloads,
      cache: () async => cache,
    );
  });
  tearDown(() async => root.delete(recursive: true));

  test(
    'scans only downloads and ignores cache, partial, and non-audio files',
    () async {
      await File('${downloads.path}/一首歌.mp3').writeAsBytes([73, 68, 51, 1]);
      await File('${cache.path}/另一首.flac').writeAsBytes([102, 76, 97, 67, 1]);
      await File('${downloads.path}/pending.part').writeAsBytes([73, 68, 51]);
      await File('${cache.path}/bad.mp3').writeAsBytes([123, 125]);
      await File('${cache.path}/empty.wav').create();
      final repository = LocalMusicRepository(directories);
      final files = await repository.scan(CancellationSignal());

      expect(files.map((file) => file.track.title), ['一首歌']);
      expect(files.single.origin, LocalAudioOrigin.download);
      final key = files.first.track.key;
      expect(await repository.resolve(key), File(files.first.path).uri);
      await File(files.first.path).delete();
      await expectLater(
        repository.resolve(key),
        throwsA(isA<FileSystemException>()),
      );
    },
  );

  test(
    'missing directories are empty; cancellation does not publish a scan',
    () async {
      await downloads.delete();
      await cache.delete();
      final repository = LocalMusicRepository(directories);
      expect(await repository.scan(CancellationSignal()), isEmpty);
      final cancellation = CancellationSignal()..cancel();
      await expectLater(
        repository.scan(cancellation),
        throwsA(isA<LocalScanCancelled>()),
      );
    },
  );

  test('refresh discards results from an earlier scan', () async {
    final first = Completer<Directory>();
    var calls = 0;
    final delayed = LocalAudioDirectories(
      downloads: () => ++calls == 1 ? first.future : Future.value(downloads),
      cache: () async => cache,
    );
    final container = ProviderContainer(
      overrides: [localAudioDirectoriesProvider.overrideWithValue(delayed)],
    );
    addTearDown(container.dispose);
    container.listen(localMusicProvider, (_, _) {});
    final controller = container.read(localMusicProvider.notifier);
    final pending = controller.refresh();
    controller.cancel();
    await File('${downloads.path}/Ready.mp3').writeAsBytes([73, 68, 51, 1]);
    await controller.refresh();
    first.complete(downloads);
    await pending;
    expect(
      container.read(localMusicProvider).files.single.track.title,
      'Ready',
    );
    expect(container.read(localMusicProvider).scanning, isFalse);
  });

  test('download metadata retains the local playback identity', () async {
    await File('${downloads.path}/hash.mp3').writeAsBytes([73, 68, 51, 1]);
    final file = (await LocalMusicRepository(
      directories,
    ).scan(CancellationSignal())).single;
    final now = DateTime.now().toUtc();
    final downloaded = Track(
      key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'remote'),
      title: '真实歌曲',
      artists: const [ArtistRef(name: '歌手')],
      sourceLabel: 'kw',
      createdAt: now,
      updatedAt: now,
    );
    final displayed = file.withDownloadMetadata(downloaded);
    expect(displayed.title, '真实歌曲');
    expect(displayed.artists.single.name, '歌手');
    expect(displayed.key, file.track.key);
    expect(displayed.key.sourceCode, SourceCode.local);
  });

  test('embedded cover and tags are retained for local downloads', () async {
    await File('${downloads.path}/tiny.mp3').writeAsBytes([73, 68, 51, 1]);
    final artwork = Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]);
    final repository = LocalMusicRepository(
      directories,
      tags: _Tags(
        LocalAudioTags(
          title: '标签标题',
          artist: '标签歌手',
          album: '标签专辑',
          artwork: artwork,
          lyrics: '[00:01.25]内嵌歌词',
        ),
      ),
    );
    final file = (await repository.scan(CancellationSignal())).single;
    expect(file.track.title, '标签标题');
    expect(file.track.artists.single.name, '标签歌手');
    expect(file.tags!.artwork, isNull);
    expect((await repository.readTags(file))!.artwork, artwork);
    expect(
      (await repository.lyrics(file.track.key, [
        file,
      ], CancellationSignal()))!.lines.single.text,
      '内嵌歌词',
    );

    await File('${downloads.path}/tiny.lrc')
        .writeAsString('[00:02.50][00:03.00]独立歌词\n');
    final sidecar = await repository.lyrics(file.track.key, [
      file,
    ], CancellationSignal());
    expect(sidecar!.lines.map((line) => line.start.inMilliseconds), [
      2500,
      3000,
    ]);
    expect(sidecar.lines.first.text, '独立歌词');
  });

  test(
    'missing lyrics stay empty and cancelled reads do not publish',
    () async {
      await File('${downloads.path}/untagged.mp3')
          .writeAsBytes([73, 68, 51, 1]);
      final repository = LocalMusicRepository(directories, tags: _Tags(null));
      final file = (await repository.scan(CancellationSignal())).single;
      expect(
        await repository.lyrics(file.track.key, [file], CancellationSignal()),
        isNull,
      );
      final cancellation = CancellationSignal()..cancel();
      await expectLater(
        repository.lyrics(file.track.key, [file], cancellation),
        throwsA(isA<LocalScanCancelled>()),
      );
      final plain = parseLocalLyrics(file.track.key, '第一句\n第二句');
      expect(plain!.lines.single.start, Duration.zero);
      expect(plain.lines.single.text, '第一句\n第二句');
    },
  );

  testWidgets('automatically scans, searches, and has no folder picker', (
    tester,
  ) async {
    LocalAudioFile fixture(String title) {
      final now = DateTime.now().toUtc();
      return LocalAudioFile(
        track: Track(
          key: SongKey(sourceCode: SourceCode.local, remoteSongId: title),
          title: title,
          artists: const [ArtistRef.unknown],
          sourceLabel: 'local',
          createdAt: now,
          updatedAt: now,
        ),
        path: '',
        origin: LocalAudioOrigin.download,
        tags: LocalAudioTags(artwork: Uint8List.fromList([1, 2, 3])),
      );
    }

    final files = [fixture('Downloaded')];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localMusicProvider.overrideWith(() => _FixtureLocalMusic(files)),
        ],
        child: MaterialApp(
          theme: NoraTheme.light,
          home: const LocalMusicPage(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Downloaded'), findsOneWidget);
    final rows = tester.widgetList<TrackRow>(find.byType(TrackRow)).toList();
    expect(rows.first.onTap, isNotNull);
    expect(rows.first.cover, isA<MemoryImage>());
    expect(find.text('选择目录（即将支持）'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Downloaded');
    await tester.pump();
    expect(find.text('Downloaded'), findsOneWidget);
    expect(find.byType(TrackRow), findsOneWidget);
    expect(find.text('Cached'), findsNothing);
  });

  testWidgets('long lists only request artwork for built rows', (tester) async {
    final now = DateTime.now().toUtc();
    final files = List.generate(
      100,
      (index) => LocalAudioFile(
        track: Track(
          key: SongKey(sourceCode: SourceCode.local, remoteSongId: '$index'),
          title: 'Song $index',
          artists: const [ArtistRef.unknown],
          sourceLabel: 'local',
          createdAt: now,
          updatedAt: now,
        ),
        path: 'song-$index.mp3',
        origin: LocalAudioOrigin.download,
      ),
    );
    final loaded = <String>{};
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localMusicProvider.overrideWith(() => _FixtureLocalMusic(files)),
          localAudioTagsProvider.overrideWith((ref, file) async {
            loaded.add(file.path);
            return null;
          }),
        ],
        child: MaterialApp(
          theme: NoraTheme.light,
          home: const LocalMusicPage(),
        ),
      ),
    );
    await tester.pump();
    expect(loaded, isNotEmpty);
    expect(loaded.length, lessThan(20));
    expect(loaded, isNot(contains(files.last.path)));
    await tester.enterText(find.byType(TextField), 'Song 99');
    await tester.pump();
    expect(loaded, contains(files.last.path));
    expect(
      find.descendant(
        of: find.byType(TrackRow),
        matching: find.text('Song 99'),
      ),
      findsOneWidget,
    );
  });
}
