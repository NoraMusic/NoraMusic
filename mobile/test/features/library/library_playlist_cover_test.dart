import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

final _firstCover = Uri.parse('https://img1.kuwo.cn/star/albumcover/120/a.jpg');
final _secondCover = Uri.parse(
  'https://img1.kuwo.cn/star/albumcover/120/b.jpg',
);

Track _track(String id, {Uri? cover, SourceCode source = SourceCode.kw}) =>
    Track(
      key: SongKey(sourceCode: source, remoteSongId: id),
      title: '测试歌曲 $id',
      artists: const [ArtistRef(name: '测试歌手')],
      coverUrl: cover,
      sourceLabel: source.value,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

ProviderContainer _container(LibraryPersistence persistence) =>
    ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );

void main() {
  test('pins the first song cover and restores it after track edits', () async {
    final database = CloudStore(NativeDatabase.memory());
    final persistence = LibraryPersistence(database);
    addTearDown(persistence.dispose);
    final container = _container(persistence);
    addTearDown(container.dispose);
    final library = container.read(libraryProvider.notifier);
    expect(library.createPlaylist('Craig'), isTrue);
    final id = library.playlists.single.id;

    final first = _track('first', cover: _firstCover);
    final second = _track('second', cover: _secondCover);
    expect(library.addTrack(id, first), isTrue);
    expect(persistence.load().playlists.single.coverUrl, _firstCover);
    expect(library.addTrack(id, second), isTrue);
    expect(library.removeTracks(id, {first.key.toString()}), 1);
    await persistence.flush();
    final stored = await database.get(
      LibraryPersistence.bucket,
      LibraryPersistence.id,
    );
    final saved = LibraryDocument.fromJson(
      stored!['value'] as Map<String, dynamic>,
    );
    expect(saved.playlists.single.coverUrl, _firstCover);

    final reopened = _container(persistence);
    addTearDown(reopened.dispose);
    final playlist = reopened.read(libraryProvider.notifier).playlists.single;
    expect(playlist.platform, isNull);
    expect(playlist.originLabel, '本地创建');
    expect(playlist.tracks.single.key, second.key);
    expect(playlist.coverUrl, _firstCover);
  });

  test(
    'backfills old playlists and preserves covers across remote snapshots',
    () async {
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      final first = _track('first', cover: _firstCover);
      final second = _track('second', cover: _secondCover);
      final imported = StoredPlaylist(
        id: 'catalog-playlist:kw:imported',
        title: '平台歌单',
        platform: 'kw',
        origins: const {PlaylistOrigin.imported},
        tracks: [first],
        coverUrl: _secondCover,
      );
      await persistence.write(
        LibraryPersistence.id,
        LibraryDocument(
          playlists: [
            StoredPlaylist(
              id: 'local-old',
              title: '旧自建歌单',
              tracks: [first],
              coverUrl: Uri(),
            ),
            imported,
          ],
        ).toJson(),
      );
      final container = _container(persistence);
      addTearDown(container.dispose);
      final library = container.read(libraryProvider.notifier);
      expect(library.byId('local-old')!.coverUrl, _firstCover);
      expect(persistence.load().playlists.first.coverUrl, _firstCover);
      expect(library.byId(imported.id)!.coverUrl, _secondCover);

      await library.applyRemoteDocument({
        'playlists': [
          StoredPlaylist(
            id: 'local-old',
            title: '旧自建歌单',
            tracks: [second],
          ).toJson(),
          imported.toJson(),
        ],
      });
      expect(library.byId('local-old')!.tracks.single.key, second.key);
      expect(library.byId('local-old')!.coverUrl, _firstCover);
      expect(persistence.load().playlists.first.coverUrl, _firstCover);
      expect(library.byId(imported.id)!.originLabel, '酷我 · 平台导入');
    },
  );

  testWidgets('rejects stale artwork during a remote track edit', (
    tester,
  ) async {
    final persistence = _GatedLibraryPersistence();
    addTearDown(persistence.dispose);
    final first = _track('old-first');
    final second = _track('new-first');
    final oldArtwork = Completer<Uri?>();
    final newArtwork = Completer<Uri?>();
    final artwork = FutureProvider.autoDispose.family<Uri?, SongKey>((
      ref,
      key,
    ) {
      return key == first.key ? oldArtwork.future : newArtwork.future;
    });
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        platformCacheRepositoryProvider.overrideWithValue(_UnusedCoverCache()),
        catalogArtworkProvider.overrideWith(
          (ref, request) => ref.watch(artwork(request.track.key)).asData?.value,
        ),
      ],
    );
    addTearDown(container.dispose);
    final library = container.read(libraryProvider.notifier);
    library.createPlaylist('延迟封面');
    final id = library.playlists.single.id;
    library.addTrack(id, first);
    library.addTrack(id, second);
    ImageProvider? image;
    await _watchCover(tester, container, id, (value) => image = value);
    expect(image, isNull);

    final applying = library.applyRemoteDocument({
      'playlists': [
        StoredPlaylist(id: id, title: '延迟封面', tracks: [second]).toJson(),
      ],
    });
    oldArtwork.complete(_firstCover);
    await tester.pumpAndSettle();
    expect(persistence.load().playlists.single.coverUrl, isNull);

    persistence.resumeRemoteWrite.complete();
    await applying;
    await tester.pumpAndSettle();
    expect(library.byId(id)!.tracks.single.key, second.key);
    expect(library.byId(id)!.coverUrl, isNull);

    newArtwork.complete(_secondCover);
    await tester.pumpAndSettle();
    expect((image as CatalogNetworkImage).uri, _secondCover);
    expect(persistence.load().playlists.single.coverUrl, _secondCover);
  });

  testWidgets(
    'retains a local embedded cover reference after removing its song',
    (tester) async {
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      final track = _track('folder/song.flac', source: SourceCode.local);
      // The local cover validator reads the dimensions from the PNG header.
      final artwork = Uint8List.fromList([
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
        13,
        0x49,
        0x48,
        0x44,
        0x52,
        0,
        0,
        2,
        0,
        0,
        0,
        2,
        0,
      ]);
      final container = ProviderContainer(
        overrides: [
          libraryPersistenceProvider.overrideWithValue(persistence),
          localEmbeddedTagsProvider.overrideWith((ref, key) async {
            expect(key, track.key);
            return LocalAudioTags(artwork: artwork);
          }),
        ],
      );
      addTearDown(container.dispose);
      final library = container.read(libraryProvider.notifier);
      library.createPlaylist('本地音频歌单');
      final id = library.playlists.single.id;
      library.addTrack(id, track);
      ImageProvider? image;
      await _watchCover(tester, container, id, (value) => image = value);
      await tester.pumpAndSettle();
      final pinned = persistence.load().playlists.single.coverUrl;
      expect(pinned, isNotNull);
      expect((image as MemoryImage).bytes, artwork);

      library.removeTracks(id, {track.key.toString()});
      await tester.pumpAndSettle();
      expect(library.byId(id)!.tracks, isEmpty);
      expect(persistence.load().playlists.single.coverUrl, pinned);
      expect((image as MemoryImage).bytes, artwork);
    },
  );
}

final class _UnusedCoverCache implements PlatformCacheRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _GatedLibraryPersistence extends LibraryPersistence {
  final resumeRemoteWrite = Completer<void>();

  @override
  Future<void> writeConfirmed(
    String key,
    Map<String, dynamic> value, {
    VoidCallback? check,
    bool fromSync = false,
  }) async {
    await resumeRemoteWrite.future;
    await super.writeConfirmed(key, value, check: check, fromSync: fromSync);
  }
}

Future<void> _watchCover(
  WidgetTester tester,
  ProviderContainer container,
  String id,
  ValueChanged<ImageProvider?> onCover,
) => tester.pumpWidget(
  UncontrolledProviderScope(
    container: container,
    child: Consumer(
      builder: (context, ref, _) {
        ref.watch(libraryProvider);
        final playlist = ref.read(libraryProvider.notifier).byId(id)!;
        onCover(libraryPlaylistCover(ref, playlist));
        return const SizedBox.shrink();
      },
    ),
  ),
);
