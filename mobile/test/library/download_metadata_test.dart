import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/data/repositories/platform_cache_repository_impl.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/features/library/application/download_metadata.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

import '../support/artwork_cache.dart';
import '../support/catalog_test_doubles.dart';
import '../support/source_switch_test_support.dart';

class _CoverCatalog extends MatchingCatalog {
  @override
  Future<CoverResource?> cover(
    Track track, {
    required RequestScope scope,
  }) async {
    expect(scope.forceRefresh, isTrue);
    return null;
  }
}

/// Exercise the provider's real cache validation while controlling only HTTP.
class _CoverCache extends TestArtworkCache {
  _CoverCache(this.repository, this.body);
  final PlatformCacheRepository repository;
  final String body;
  int loads = 0;

  @override
  String keyFor(CacheIdentity identity) => repository.keyFor(identity);

  @override
  Future<CacheSnapshot> get(
    CacheIdentity identity, {
    required RequestScope scope,
    required CacheLoader load,
    required void Function(String body) validate,
    bool forceRefresh = false,
  }) => repository.get(
    identity,
    scope: scope,
    forceRefresh: forceRefresh,
    validate: validate,
    load: (headers, _) async {
      loads++;
      // A rejected thumbnail must be discarded before issuing a new request.
      expect(headers, isEmpty);
      return CacheResponse(status: 200, headers: const {}, body: body);
    },
  );
}

class _TagWriter implements DownloadTagWriter {
  int calls = 0;
  String? lyrics;
  Completer<void>? pending;
  bool fail = false;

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
    calls++;
    this.lyrics = lyrics;
    if (pending != null) await pending!.future;
    if (fail) throw StateError('write failed');
    file.writeAsBytesSync([0x1, 0x2], mode: FileMode.append);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late File audio;
  late ServiceCall call;
  late _TagWriter writer;
  late Track enriched;
  late LyricsDocument lyrics;
  late FileDownloadMetadataService service;
  var detailsCalls = 0;
  var detailsRefreshed = false;
  var coverRefreshed = false;
  Track? coverTrack;
  final cover = Uint8List.fromList([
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
    3,
    0xe8,
    0,
    0,
    3,
    0xe8,
  ]);

  setUp(() async {
    detailsCalls = 0;
    detailsRefreshed = false;
    coverRefreshed = false;
    coverTrack = null;
    dir = await Directory.systemTemp.createTemp('nora-tags-');
    audio = File('${dir.path}/track.mp3');
    await audio.writeAsBytes([73, 68, 51, ...List.filled(64, 0)]);
    call = ServiceCall(timeout: const Duration(seconds: 15));
    writer = _TagWriter();
    final source = fakeTrack();
    enriched = Track(
      key: source.key,
      title: source.title,
      artists: source.artists,
      album: const AlbumRef(title: '测试专辑'),
      sourceLabel: source.sourceLabel,
      createdAt: source.createdAt,
      updatedAt: source.updatedAt,
    );
    lyrics = LyricsDocument(
      trackKey: enriched.key,
      lines: [
        LyricLine(start: const Duration(seconds: 1), end: null, text: '第一句'),
      ],
      fetchedAt: DateTime.utc(2026, 9, 27),
    );
    service = FileDownloadMetadataService(
      loadDetails: (_, scope) async {
        detailsCalls++;
        detailsRefreshed = scope.forceRefresh;
        return enriched;
      },
      loadLyrics: (_, _) async => lyrics,
      loadCover: (track, scope) async {
        coverTrack = track;
        coverRefreshed = scope.forceRefresh;
        return cover;
      },
      writer: writer,
    );
  });
  tearDown(() async {
    call.finish();
    await dir.delete(recursive: true);
  });

  test('tags and separate standard LRC commit after audio is saved', () async {
    final result = await service.process(
      fakeTrack(),
      audio.path,
      const DownloadRules(lyricFormat: '标准LRC歌词', separateLrc: true),
      call,
    );
    expect(result.pendingReason, isNull);
    expect(result.checksum, isNotNull);
    expect(writer.calls, 1);
    expect(writer.lyrics, '[00:01.00]第一句\n');
    expect(await File('${dir.path}/track.lrc').readAsString(), writer.lyrics);
    expect((await audio.readAsBytes()).last, 2);
  });

  test('cover validation rejects thumbnails before tag writing', () async {
    expect(hasCoverMinimumDimension(cover, minimum: 800), isTrue);
    final thumbnail = Uint8List.fromList([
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
      1,
      0xf4,
      0,
      0,
      1,
      0xf4,
    ]);
    expect(hasCoverMinimumDimension(thumbnail, minimum: 800), isFalse);
  });

  testWidgets('download replaces a cached thumbnail with a full-size cover', (
    tester,
  ) async {
    await tester.runAsync(() async {
      Future<Uint8List> png(int size) async {
        final image = await createTestImage(width: size, height: size);
        try {
          return (await image.toByteData(format: ui.ImageByteFormat.png))!
              .buffer
              .asUint8List();
        } finally {
          image.dispose();
        }
      }

      final thumbnail = await png(300);
      final fullCover = await png(1000);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final store = CacheDao(db);
      final repository = PlatformCacheRepositoryImpl(store: store);
      final cache = _CoverCache(repository, base64Encode(fullCover));
      final uri = Uri.parse('https://cover.example/full.png');
      final identity = CacheIdentity(
        platform: 'kw',
        adapterVersion: '3',
        resourceType: 'coverImage',
        parameters: {'url': uri.toString()},
        varyFingerprint: CatalogNetworkImage.userAgent,
      );
      await store.write(
        CacheEntry(
          key: cache.keyFor(identity),
          platform: identity.platform,
          adapterVersion: identity.adapterVersion,
          resourceType: identity.resourceType,
          varyFingerprint: identity.varyFingerprint,
          body: base64Encode(thumbnail),
          headers: const {'etag': 'old-thumbnail'},
          fetchedAt: testNow,
          lastValidatedAt: testNow,
          expiresAt: DateTime.utc(9999),
        ),
      );
      final catalog = _CoverCatalog()
        ..onDetails = (key, scope) async {
          expect(scope.forceRefresh, isTrue);
          return Track(
            key: key,
            title: enriched.title,
            artists: enriched.artists,
            coverUrl: uri,
            sourceLabel: 'kw',
            createdAt: testNow,
            updatedAt: testNow,
          );
        };
      final container = ProviderContainer(
        overrides: [
          musicCatalogRepositoryProvider.overrideWithValue(catalog),
          platformCacheRepositoryProvider.overrideWithValue(cache),
        ],
      );
      Uint8List? writtenCover;
      const channel = MethodChannel('noramusic/download_tags');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        method,
      ) async {
        writtenCover = (method.arguments as Map)['cover'] as Uint8List?;
        return true;
      });
      try {
        final service = container.read(downloadMetadataServiceProvider);
        for (var i = 0; i < 2; i++) {
          final outcome = await service.process(
            enriched,
            audio.path,
            const DownloadRules(basic: false, lyrics: false),
            call,
          );
          expect(outcome.pendingReason, isNull);
          expect(writtenCover, fullCover);
          expect(
            hasCoverMinimumDimension(writtenCover!, minimum: 1000),
            isTrue,
          );
        }
        // The second download can reuse the now-verified full-size image.
        expect(cache.loads, 1);
        expect(
          (await store.read(cache.keyFor(identity)))!.body,
          base64Encode(fullCover),
        );
      } finally {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        );
        container.dispose();
        await repository.dispose();
        await db.close();
      }
    });
  });

  test('cover metadata refreshes a recent-playback snapshot', () async {
    final snapshot = Track(
      key: enriched.key,
      title: enriched.title,
      artists: enriched.artists,
      album: enriched.album,
      coverUrl: Uri.parse('https://example.com/thumbnail.jpg'),
      sourceLabel: enriched.sourceLabel,
      createdAt: enriched.createdAt,
      updatedAt: enriched.updatedAt,
    );

    final result = await service.process(
      snapshot,
      audio.path,
      const DownloadRules(basic: false, lyrics: false),
      call,
    );

    expect(result.pendingReason, isNull);
    expect(detailsCalls, 1);
    expect(detailsRefreshed, isTrue);
    expect(coverRefreshed, isTrue);
    expect(coverTrack, same(enriched));
  });

  test(
    'cover refresh keeps the snapshot fallback on transient details failure',
    () async {
      service = FileDownloadMetadataService(
        loadDetails: (_, _) async => throw const ServiceFailure('TIMEOUT'),
        loadLyrics: (_, _) async => null,
        loadCover: (track, _) async {
          coverTrack = track;
          return cover;
        },
        writer: writer,
      );

      final result = await service.process(
        fakeTrack(),
        audio.path,
        const DownloadRules(basic: false, lyrics: false),
        call,
      );

      expect(result.pendingReason, isNull);
      expect(coverTrack?.key, fakeTrack().key);
    },
  );

  test('download cover fallback upgrades platform thumbnail URLs', () {
    final qq = Track(
      key: fakeTrack(source: SourceCode('tx')).key,
      title: 'QQ',
      artists: const [ArtistRef(name: '测试作者')],
      coverUrl: Uri.parse(
        'https://y.gtimg.cn/music/photo_new/T002R300x300M000album.jpg',
      ),
      sourceLabel: 'QQ',
      createdAt: testNow,
      updatedAt: testNow,
    );
    expect(
      downloadCoverUris(qq, null).first.toString(),
      'https://y.gtimg.cn/music/photo_new/T002R800x800M000album.jpg',
    );

    final netease = Uri.parse('http://p1.music.126.net/album.jpg?foo=bar');
    expect(
      upgradeDownloadCoverUri(netease).toString(),
      'https://p1.music.126.net/album.jpg?foo=bar&param=1000y1000',
    );

    final kuwo = Uri.parse(
      'http://img4.kuwo.cn/star/albumcover/120/s4s80/24/225945998.jpg',
    );
    expect(
      upgradeDownloadCoverUri(kuwo).toString(),
      'http://img4.kuwo.cn/star/albumcover/0/s4s80/24/225945998.jpg',
    );
  });

  test('dedicated thumbnail cover is upgraded before its raw URL', () {
    final track = Track(
      key: fakeTrack(source: SourceCode('tx')).key,
      title: 'QQ',
      artists: const [ArtistRef(name: '测试作者')],
      coverUrl: Uri.parse(
        'https://y.gtimg.cn/music/photo_new/T002R300x300M000album.jpg',
      ),
      sourceLabel: 'QQ',
      createdAt: testNow,
      updatedAt: testNow,
    );
    expect(
      downloadCoverUris(
        track,
        Uri.parse(
          'https://y.gtimg.cn/music/photo_new/T002R300x300M000album.jpg',
        ),
      ).first.toString(),
      'https://y.gtimg.cn/music/photo_new/T002R800x800M000album.jpg',
    );
  });

  test('default download rules embed the available timed lyrics', () async {
    final result = await service.process(
      fakeTrack(),
      audio.path,
      const DownloadRules(),
      call,
    );
    expect(result.pendingReason, isNull);
    expect(writer.lyrics, '[00:01.00]第一句\n');
  });

  test('word-level preference preserves the available standard LRC', () async {
    final result = await service.process(
      fakeTrack(),
      audio.path,
      const DownloadRules(lyricFormat: '逐字歌词', separateLrc: true),
      call,
    );
    expect(result.pendingReason, contains('逐字歌词'));
    expect(writer.lyrics, '[00:01.00]第一句\n');
    expect(await File('${dir.path}/track.lrc').readAsString(), writer.lyrics);
    expect(await audio.exists(), isTrue);
  });

  test('missing data and unsupported format keep verified audio', () async {
    service = FileDownloadMetadataService(
      loadDetails: (_, _) async => throw StateError('offline'),
      loadLyrics: (_, _) async => null,
      loadCover: (_, _) async => null,
      writer: writer,
    );
    final partial = await service.process(
      fakeTrack(),
      audio.path,
      const DownloadRules(lyricFormat: '标准LRC歌词'),
      call,
    );
    expect(partial.pendingReason, contains('专辑'));
    expect(await audio.exists(), isTrue);
    final wav = File('${dir.path}/track.wav');
    await wav.writeAsBytes([
      82,
      73,
      70,
      70,
      ...List.filled(4, 0),
      87,
      65,
      86,
      69,
    ]);
    final unsupported = await service.process(
      fakeTrack(),
      wav.path,
      const DownloadRules(cover: false, lyrics: false, lyricFormat: '标准LRC歌词'),
      call,
    );
    expect(unsupported.pendingReason, contains('此音频格式'));
    expect(await wav.exists(), isTrue);
  });

  test(
    'writer failure and cancellation never replace original audio',
    () async {
      writer.fail = true;
      final before = await audio.readAsBytes();
      await expectLater(
        service.process(fakeTrack(), audio.path, const DownloadRules(), call),
        throwsStateError,
      );
      expect(await audio.readAsBytes(), before);
      expect(
        dir.listSync().where((file) => file.path.contains('.tag-')),
        isEmpty,
      );

      writer.fail = false;
      writer.pending = Completer<void>();
      final operation = service.process(
        fakeTrack(),
        audio.path,
        const DownloadRules(),
        call,
      );
      final assertion = expectLater(operation, throwsA(isA<ServiceFailure>()));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      call.cancel();
      writer.pending!.complete();
      await assertion;
      expect(await audio.readAsBytes(), before);
    },
  );
}
