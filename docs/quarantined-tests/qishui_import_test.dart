import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/services/track_matching_service.dart';
import 'package:noramusic/features/library/application/playlist_reference.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';

import '../../mobile/test/library/playlist_import_test.dart' show scope, Repository;
import '../../mobile/test/library/library_persistence_test.dart' show FailingStore;

import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/features/library/application/qishui_import.dart';
import 'package:noramusic/features/library/application/playlist_import.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final Future<ResponseBody> Function(RequestOptions) respond;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) => respond(options);
  @override
  void close({bool force = false}) {}
}

class _Scheduler implements PlatformRequestScheduler {
  final calls = <Uri>[];
  @override
  Future<RequestTicket> acquire({
    required String platform,
    required Uri uri,
    required RequestScope scope,
    RequestPriority priority = RequestPriority.user,
    RequestBudgetLane lane = RequestBudgetLane.music,
  }) async {
    calls.add(uri);
    return _Ticket();
  }

  @override
  Future<void> coolDown({
    required String platform,
    required Uri uri,
    required Duration duration,
  }) async {}
}

class _Ticket implements RequestTicket {
  @override
  Future<void> release() async {}
}

const link = 'https://music.douyin.com/qishui/share/playlist?playlist_id=123';
String page(
  List<String> ids, {
  int total = 2,
  String cursor = 'next',
  String id = '123',
}) => jsonEncode({
  'status_info': {},
  'playlist': {'id': id, 'title': '汽水测试歌单', 'count_tracks': total},
  'next_cursor': cursor,
  'media_resources': [
    {'type': 'video'},
    for (final id in ids)
      {
        'type': 'track',
        'entity': {
          'track_wrapper': {
            'track': {
              'id': id,
              'name': '歌曲$id',
              'artists': [
                {'name': '歌手'},
              ],
              'duration': 200000,
            },
          },
        },
      },
  ],
});
Track candidate({
  String title = '歌曲1',
  String artist = '歌手',
  int? duration = 200000,
  String id = '9',
}) {
  final key = SongKey(sourceCode: SourceCode.kw, remoteSongId: id);
  final now = DateTime.now().toUtc();
  return Track(
    key: key,
    title: title,
    artists: [ArtistRef(name: artist)],
    duration: duration == null ? null : Duration(milliseconds: duration),
    sourceLabel: '酷我',
    createdAt: now,
    updatedAt: now,
    providerPayload: ProviderPayload(
      key: key,
      fetchedAt: now,
      completeness: PayloadCompleteness.complete,
      musicInfo: {
        'source': 'kw',
        'songmid': id,
        'name': title,
        'singer': artist,
        'meta': <String, dynamic>{},
      },
    ),
  );
}

class _Catalog extends Repository {
  Future<CatalogSearchPage> Function(SearchRequest)? searchResult;
  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async => searchResult == null
      ? CatalogSearchPage(
          query: request.query,
          source: request.source,
          tracks: request.source.value == 'kw' ? [candidate()] : [],
          pageInfo: const PageInfo(page: 1, pageSize: 8, hasMore: false),
          fetchedAt: DateTime.now().toUtc(),
        )
      : await searchResult!(request);
}

class _QueuePlayer extends PlayerNotifier {
  List<Track> queued = [];
  Track? start;
  @override
  PlayerState build() => const PlayerState();
  @override
  Future<void> playCatalogQueue(List<Track> tracks, {Track? startTrack}) async {
    queued = tracks;
    start = startTrack;
  }
}

void main() {
  late CatalogHttpClient client;
  late QishuiImportService service;
  late _Catalog catalog;
  late Future<ResponseBody> Function(RequestOptions) respond;
  setUp(() {
    client = CatalogHttpClient(
      scheduler: _Scheduler(),
      allowedHosts: {'api.qishui.com', 'qishui.douyin.com', 'music.douyin.com'},
      dio: Dio()..httpClientAdapter = _Adapter((o) => respond(o)),
    );
    catalog = _Catalog();
    service = QishuiImportService(
      client: client,
      references: PlaylistReferenceResolver((_) => client),
    );
    respond = (o) async => ResponseBody.fromString(
      page(o.uri.queryParameters['cursor'] == '0' ? ['1'] : ['2']),
      200,
    );
  });
  tearDown(() => client.close());

  test('playlist and individual album artwork stay separate', () {
    final raw = jsonDecode(page(['1', '2'])) as Map<String, dynamic>;
    raw['playlist']['url_cover'] = {
      'urls': ['https://images.example.org/'],
      'uri': 'playlist-cover',
    };
    for (final entry in raw['media_resources'] as List) {
      if (entry['type'] != 'track') continue;
      final track = entry['entity']['track_wrapper']['track'] as Map;
      track['album'] = {
        'name': 'Album ${track['id']}',
        'url_cover': {
          'urls': ['https://images.example.org/'],
          'uri': 'album-${track['id']}',
        },
      };
    }
    final parsed = parseQishuiPage(jsonEncode(raw), '123');
    expect(parsed.playlist.coverUrl!.path, startsWith('/playlist-cover~'));
    expect(parsed.tracks.map((track) => track.coverUrl!.path), [
      '/album-1~tplv-b829550vbb-crop-center:720:720.jpg',
      '/album-2~tplv-b829550vbb-crop-center:720:720.jpg',
    ]);
    expect(parsed.tracks.map((track) => track.album!.title), [
      'Album 1',
      'Album 2',
    ]);
    expect(
      parsed.tracks.every((track) => track.providerPayload == null),
      isTrue,
    );
  });

  test('full song cover URL is preserved and preferred over album artwork', () {
    final raw = jsonDecode(page(['1'], total: 1)) as Map<String, dynamic>;
    final track =
        raw['media_resources'][1]['entity']['track_wrapper']['track'] as Map;
    track['url_cover'] = {
      'uri': 'must-not-be-appended',
      'urls': ['https://images.example.org/song.jpg?size=720'],
    };
    track['album'] = {
      'name': 'Album',
      'url_cover': {
        'urls': ['https://images.example.org/album.jpg'],
      },
    };
    expect(
      parseQishuiPage(jsonEncode(raw), '123').tracks.single.coverUrl.toString(),
      'https://images.example.org/song.jpg?size=720',
    );
  });

  test('missing or invalid song artwork never inherits the playlist image', () {
    final raw = jsonDecode(page(['1', '2'])) as Map<String, dynamic>;
    raw['playlist']['url_cover'] = {
      'urls': ['https://images.example.org/playlist.jpg'],
    };
    final first =
        raw['media_resources'][1]['entity']['track_wrapper']['track'] as Map;
    first['url_cover'] = {
      'urls': [
        'file:///private/cover.jpg',
        'https://images.example.org/cover.jpg?token=test',
      ],
    };
    first['album'] = {
      'name': 'Album',
      'url_cover': {
        'urls': ['https://images.example.org/'],
      },
    };
    final parsed = parseQishuiPage(jsonEncode(raw), '123');
    expect(parsed.playlist.coverUrl, isNotNull);
    expect(parsed.tracks.every((track) => track.coverUrl == null), isTrue);
  });

  test('invalid first CDN candidate falls through to valid album artwork', () {
    final raw = jsonDecode(page(['1'], total: 1)) as Map<String, dynamic>;
    final track =
        raw['media_resources'][1]['entity']['track_wrapper']['track'] as Map;
    track['url_cover'] = {
      'urls': ['broken'],
    };
    track['album'] = {
      'url_cover': {
        'uri': 'album~original.jpg',
        'urls': [
          null,
          'https://user:password@images.example.org/',
          'https://images.example.org/',
        ],
      },
    };
    expect(
      parseQishuiPage(jsonEncode(raw), '123').tracks.single.coverUrl.toString(),
      'https://images.example.org/album~original.jpg',
    );
  });

  test(
    'reads metadata pages without searching or verifying playback',
    () async {
      final stages = <String>[];
      final result = await service.preview(link, scope(), onStage: stages.add);
      expect(result.key.remoteId, '123');
      expect(result.playlist.title, '汽水测试歌单');
      expect(result.tracks.map((t) => t.key.sourceCode.value), ['qs', 'qs']);
      expect(result.tracks.last.title, '歌曲2');
      expect(result.tracks.every((t) => t.requiresSourceMatching), isTrue);
      expect(result.tracks.every((t) => t.providerPayload == null), isTrue);
      expect(stages.last, '已读取 2 / 2 首');
    },
  );

  test('official short link redirects to playlist and rejects non-playlist targets', () async {
    respond = (o) async => o.uri.host == 'qishui.douyin.com'
        ? ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': [link],
            },
          )
        : ResponseBody.fromString(page(['1'], total: 1), 200);
    expect(
      (await service.preview(
        '分享 https://qishui.douyin.com/s/abc/。',
        scope(),
      )).tracks.length,
      1,
    );
    respond = (_) async => ResponseBody.fromString(
      '',
      302,
      headers: {
        'location': [
          'https://music.douyin.com/qishui/share/track?playlist_id=123',
        ],
      },
    );
    await expectLater(
      service.preview('https://qishui.douyin.com/s/abc/', scope()),
      throwsException,
    );
    for (final input in [
      'http://music.douyin.com/qishui/share/playlist?playlist_id=123',
      'https://evil.music.douyin.com/qishui/share/playlist?playlist_id=123',
    ]) {
      expect(() => parsePlaylistReference(input, 'qs'), throwsFormatException);
    }
    expect(detectPlaylistSource(link), 'qs');
  });

  test(
    'rejects missing songs, repeated cursors and wrong playlist identity',
    () async {
      for (final body in [
        page(['1'], id: 'wrong'),
        page([], total: 2),
        page(['1'], total: 3, cursor: '0'),
      ]) {
        respond = (_) async => ResponseBody.fromString(body, 200);
        await expectLater(
          service.preview(link, scope()),
          throwsFormatException,
        );
      }
      final malformed =
          jsonDecode(page(['1'], total: 1)) as Map<String, dynamic>;
      malformed['media_resources'] = [
        {'type': 'track', 'entity': {}},
      ];
      expect(
        () => parseQishuiPage(jsonEncode(malformed), '123'),
        throwsFormatException,
      );
    },
  );

  test('matching rejects cover, remix, distant recordings and ambiguous missing duration', () {
    final original = parseQishuiPage(
      page(['1'], total: 1),
      '123',
    ).tracks.single;
    expect(
      rankTrackMatches(original, [
        candidate(title: '歌曲1 DJ Remix'),
        candidate(artist: '其他人'),
        candidate(duration: 230000),
      ]),
      isEmpty,
    );
    expect(rankTrackMatches(original, [candidate(duration: 205000)]).length, 1);
    expect(
      rankTrackMatches(original, [
        candidate(duration: null),
        candidate(duration: null, id: '10'),
      ]),
      isEmpty,
    );
    expect(
      rankTrackMatches(original, [candidate(), candidate(id: '10')]),
      isEmpty,
    );
  });

  test(
    'import remains available when cross-platform search is unavailable',
    () async {
      catalog.searchResult = (_) => throw StateError('Search must not run');
      final result = await PlaylistImportService(
        catalog,
        qishui: service,
      ).preview(link, 'qs', scope());
      expect(result.tracks.every((t) => t.requiresSourceMatching), isTrue);
      expect(result.tracks.any(isUnavailableImport), isFalse);
    },
  );

  test('cancellation during page loading rejects late results', () async {
    final pending = Completer<ResponseBody>();
    respond = (_) => pending.future;
    final cancel = CancellationSignal();
    final work = service.preview(link, scope(cancel));
    final assertion = expectLater(work, throwsException);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    cancel.cancel();
    await assertion;
    pending.complete(ResponseBody.fromString(page(['1', '2']), 200));
  });

  test(
    'original identities survive storage and reimport without duplicates',
    () async {
      final store = FailingStore()..fail = false;
      final persistence = LibraryPersistence(store);
      final container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      try {
        final result = await service.preview(link, scope());
        final library = container.read(libraryProvider.notifier);
        await library.importPlaylist(
          ImportedPlaylist(result.key, result.playlist, result.tracks),
        );
        final restored = LibraryPersistence(store);
        await restored.initialize();
        expect(restored.load().playlists.single.platform, 'qs');
        expect(
          restored.load().playlists.single.tracks.first.providerPayload,
          isNull,
        );
        expect(
          restored.load().playlists.single.tracks.last.requiresSourceMatching,
          isTrue,
        );
        restored.dispose();
        await library.importPlaylist(
          ImportedPlaylist(result.key, result.playlist, [
            result.tracks.first,
            result.tracks.last,
          ]),
        );
        expect(library.playlists.length, 1);
        expect(library.playlists.single.tracks.length, 2);
        expect(
          library.playlists.single.tracks.every(
            (t) => t.requiresSourceMatching,
          ),
          isTrue,
        );
      } finally {
        container.dispose();
        persistence.dispose();
        await store.close();
      }
    },
  );

  test('legacy Qishui playlists keep keys and restore forced matching', () {
    final legacyKey = SongKey(
      sourceCode: SourceCode('import_unavailable'),
      remoteSongId: 'qs:old',
    );
    final now = DateTime.now().toUtc();
    final unavailable = Track(
      key: legacyKey,
      title: 'Legacy Song',
      artists: const [ArtistRef(name: 'Artist')],
      sourceLabel: '汽水',
      createdAt: now,
      updatedAt: now,
    );
    final matched = candidate();
    final restored = StoredPlaylist.fromJson({
      'id': 'catalog-playlist:qs:123',
      'title': 'Legacy',
      'tracks': [storeLibraryTrack(unavailable), storeLibraryTrack(matched)],
    });
    expect(restored.tracks.map((t) => t.key), [legacyKey, matched.key]);
    expect(restored.tracks.every((t) => t.requiresSourceMatching), isTrue);
    expect(restored.tracks.any(isUnavailableImport), isFalse);
    final roundTrip = StoredPlaylist.fromJson(restored.toJson());
    expect(
      roundTrip.tracks.every((t) => t.importSource?.value == 'qs'),
      isTrue,
    );
  });

  testWidgets(
    'Qishui preview saves only on confirmation and pending rows can play',
    (tester) async {
      final player = _QueuePlayer();
      final container = ProviderContainer(
        overrides: [
          playerProvider.overrideWith(() => player),
          playlistImportServiceProvider.overrideWithValue(
            PlaylistImportService(catalog, qishui: service),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NoraTheme.dark,
            home: const PlaylistImportPage(),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), link);
      await tester.ensureVisible(find.text('解析歌单'));
      await tester.tap(find.text('解析歌单'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('已读取 2 首歌曲'), findsOneWidget);
      expect(container.read(libraryProvider.notifier).playlists, isEmpty);
      await tester.scrollUntilVisible(
        find.text('确认导入'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('确认导入'));
      await tester.pump();
      expect(find.text('已保存到音乐库'), findsOneWidget);
      final playlist = container
          .read(libraryProvider.notifier)
          .playlists
          .single;
      final document = LibraryDocument.fromJson(
        container.read(libraryPersistenceProvider).read(LibraryPersistence.id)!,
      );
      expect(document.playlists.single.tracks.last.key.sourceCode.value, 'qs');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NoraTheme.dark,
            home: LibraryPlaylistDetailPage(playlistId: playlist.id),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('未匹配，暂不可播放'), findsNothing);
      final row = tester.widget<TrackRow>(
        find.byWidgetPredicate((w) => w is TrackRow && w.title == '歌曲2'),
      );
      expect(row.onTap, isNotNull);
      row.onTap!();
      expect(player.queued.map((track) => track.title), ['歌曲1', '歌曲2']);
      expect(player.start!.title, '歌曲2');
      tester
          .widget<NoraPrimaryButton>(
            find.widgetWithText(NoraPrimaryButton, '播放全部'),
          )
          .onPressed!();
      expect(player.queued, hasLength(2));
      expect(player.start, isNull);
    },
  );
}
