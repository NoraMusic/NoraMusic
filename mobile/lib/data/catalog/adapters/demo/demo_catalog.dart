import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_metadata.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_strategy.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_entities.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:path/path.dart' as p;

const _artist = ArtistRef(
  name: 'NoraMusic',
  sourceCode: SourceCode.demo,
  remoteId: 'noramusic',
);
const _album = AlbumRef(
  title: 'NoraMusic 试听样例',
  sourceCode: SourceCode.demo,
  remoteId: 'sampler',
);
const _duration = Duration(seconds: 24);
final _epoch = DateTime.utc(2026, 1, 1);
const _tracks = {
  'morning': ('晨光', [262.0, 330.0, 392.0, 523.0]),
  'rain': ('雨后', [294.0, 349.0, 440.0, 587.0]),
  'evening': ('暮色', [220.0, 262.0, 330.0, 440.0]),
};
const _playlists = {
  'demo-sampler': ('NoraMusic 试听歌单', ['morning', 'rain', 'evening']),
  'demo-evening': ('晚间试听', ['evening', 'rain']),
};
const _charts = {
  'demo-chart': ('NoraMusic 试听榜', ['morning', 'rain', 'evening']),
};

const iosLxTestScriptAsset = 'assets/lx/nora-lx-test.js';
const _lxTestUrl = 'https://noramusic.invalid/lx-test/morning.wav';
final iosLxTestTrack = Track(
  key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'nora-lx-test'),
  title: '洛雪测试曲',
  artists: const [ArtistRef(name: 'NoraMusic')],
  duration: _duration,
  sourceLabel: '洛雪测试',
  qualityHints: const [AudioQuality.standard],
  providerPayload: ProviderPayload(
    key: SongKey(sourceCode: SourceCode.kw, remoteSongId: 'nora-lx-test'),
    fetchedAt: _epoch,
    completeness: PayloadCompleteness.complete,
    musicInfo: const {
      'source': 'kw',
      'songmid': 'nora-lx-test',
      'name': '洛雪测试曲',
      'singer': 'NoraMusic',
      'meta': {'songId': 'nora-lx-test'},
    },
  ),
  createdAt: _epoch,
  updatedAt: _epoch,
);

/// Keeps the original Mock catalog independent of script activation.
final class IosPlaybackResolver implements PlaybackUrlResolver {
  const IosPlaybackResolver({required this.demo, required this.lx});

  final DemoPlaybackResolver demo;
  final TrackResolver lx;

  @override
  bool get requiresProviderPayload => true;

  @override
  Future<ResolvedTrackUrl> resolve(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  }) async {
    if (track.key.sourceCode == SourceCode.demo) {
      return demo.resolve(
        track,
        preferred: preferred,
        cancellation: cancellation,
      );
    }
    final resolved = await lx.resolve(
      track,
      preferred: preferred,
      cancellation: cancellation,
    );
    if (demo.enabled &&
        track.key == iosLxTestTrack.key &&
        resolved.url == _lxTestUrl) {
      // The reserved URL must come from the script through the normal resolver.
      // Reuse the original generated WAV so this test needs no remote service.
      final sample = await demo.resolve(
        DemoCatalog()._track('morning'),
        cancellation: cancellation,
      );
      return ResolvedTrackUrl(
        key: resolved.key,
        url: sample.url,
        quality: resolved.quality,
        platform: resolved.platform,
        fromCache: resolved.fromCache,
        runtimeGeneration: resolved.runtimeGeneration,
      );
    }
    return resolved;
  }
}

/// An original, deterministic catalog for exercising the production UI.
final class DemoCatalog extends CatalogStrategy {
  @override
  SourceCode get code => SourceCode.demo;

  @override
  CatalogCapabilities get capabilities => const CatalogCapabilities(
    sourceCode: SourceCode.demo,
    searchTypes: {
      SearchType.track,
      SearchType.artist,
      SearchType.album,
      SearchType.playlist,
    },
    recommendedPlaylists: true,
    playlistTracks: true,
    trackDetails: true,
    artistDetails: true,
    artistTracks: true,
    albumDetails: true,
    albumTracks: true,
    charts: true,
    lyrics: true,
    comments: true,
  );

  Track _track(String id) {
    final record = _tracks[id];
    if (record == null) {
      throw catalogFailure(ErrorCodes.trackNotFound, '演示音源中没有这首歌');
    }
    return Track(
      key: SongKey(sourceCode: code, remoteSongId: id),
      title: record.$1,
      artists: const [_artist],
      album: _album,
      duration: _duration,
      sourceLabel: '演示',
      qualityHints: const [AudioQuality.standard],
      createdAt: _epoch,
      updatedAt: _epoch,
    );
  }

  Playlist _playlist(String id) {
    final record = _playlists[id] ?? _charts[id];
    if (record == null) {
      throw catalogFailure(ErrorCodes.trackNotFound, '演示音源中没有这个歌单');
    }
    return Playlist(
      id: id,
      title: record.$1,
      description: '用于试听、歌词同步和播放队列测试的原创样例。',
      sourceCode: code,
      kind: PlaylistKind.publicRecommendation,
      createdAt: _epoch,
      updatedAt: _epoch,
    );
  }

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    requireList(request);
    RequestLifetime(scope).check();
    return _page(
      _charts.keys.map(_playlist).toList(),
      request.page.page,
      request.page.pageSize,
    );
  }

  CatalogPage<T> _page<T>(List<T> items, int page, int size) {
    final start = math.min((page - 1) * size, items.length);
    final end = math.min(start + size, items.length);
    return CatalogPage(
      items: items.sublist(start, end),
      pageInfo: PageInfo(
        page: page,
        pageSize: size,
        total: items.length,
        hasMore: end < items.length,
      ),
      fetchedAt: _epoch,
    );
  }

  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) async {
    RequestLifetime(scope).check();
    return const [];
  }

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    requireSource(request.source);
    RequestLifetime(scope).check();
    final query = request.query.toLowerCase();
    bool matches(String value) => value.toLowerCase().contains(query);
    final items = switch (request.type) {
      SearchType.track =>
        _tracks.keys
            .map(_track)
            .where((track) => matches(track.title) || matches(_artist.name)),
      SearchType.artist => [_artist].where((artist) => matches(artist.name)),
      SearchType.playlist =>
        _playlists.keys
            .map(_playlist)
            .where((playlist) => matches(playlist.title)),
      SearchType.album => [_album].where((album) => matches(album.title)),
    };
    final result = _page(items.toList(), request.page, request.pageSize);
    return CatalogSearchPage(
      query: request.query,
      source: code,
      pageInfo: result.pageInfo,
      tracks: result.items.whereType<Track>().toList(),
      artists: result.items.whereType<ArtistRef>().toList(),
      albums: result.items.whereType<AlbumRef>().toList(),
      playlists: result.items.whereType<Playlist>().toList(),
      fetchedAt: result.fetchedAt,
    );
  }

  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    requireList(request, newItems: true);
    RequestLifetime(scope).check();
    return _page(
      _playlists.keys.map(_playlist).toList(),
      request.page.page,
      request.page.pageSize,
    );
  }

  @override
  Future<Playlist> getPlaylist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    requirePlaylist(key);
    RequestLifetime(scope).check();
    return _playlist(key.remoteId);
  }

  @override
  Future<CatalogPage<Track>> getPlaylistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    await getPlaylist(key, scope: scope);
    return _page(
      (_playlists[key.remoteId] ?? _charts[key.remoteId])!.$2
          .map(_track)
          .toList(),
      page.page,
      page.pageSize,
    );
  }

  @override
  Future<Track> getTrack(SongKey key, {required RequestScope scope}) async {
    requireSource(key.sourceCode);
    RequestLifetime(scope).check();
    return _track(key.remoteSongId);
  }

  @override
  PlatformPageRules pageRulesFor(CatalogOperation operation) =>
      switch (operation) {
        CatalogOperation.artistTracks || CatalogOperation.albumTracks =>
          super.pageRulesFor(CatalogOperation.playlistTracks),
        _ => super.pageRulesFor(operation),
      };

  @override
  Future<Artist> getArtist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    requireSource(key.source);
    RequestLifetime(scope).check();
    if (key.kind != CatalogEntityKind.artist ||
        key.remoteId != _artist.remoteId) {
      throw catalogFailure(ErrorCodes.trackNotFound, '演示音源中没有这个歌手');
    }
    return Artist(
      id: key.remoteId,
      remoteId: key.remoteId,
      sourceCode: code,
      name: _artist.name,
    );
  }

  @override
  Future<CatalogPage<Track>> getArtistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    await getArtist(key, scope: scope);
    return _page(_tracks.keys.map(_track).toList(), page.page, page.pageSize);
  }

  @override
  Future<Album> getAlbum(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    requireSource(key.source);
    RequestLifetime(scope).check();
    if (key.kind != CatalogEntityKind.album ||
        key.remoteId != _album.remoteId) {
      throw catalogFailure(ErrorCodes.trackNotFound, '演示音源中没有这张专辑');
    }
    return Album(
      id: key.remoteId,
      remoteId: key.remoteId,
      sourceCode: code,
      title: _album.title,
      artists: const [_artist],
      trackCount: _tracks.length,
      releaseDate: _epoch,
    );
  }

  @override
  Future<CatalogPage<Track>> getAlbumTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    await getAlbum(key, scope: scope);
    return _page(_tracks.keys.map(_track).toList(), page.page, page.pageSize);
  }

  @override
  Future<LyricsDocument?> getLyrics(
    Track track, {
    required RequestScope scope,
  }) async {
    final song = await getTrack(track.key, scope: scope);
    return CatalogLyrics.document(
      track: song,
      source: code,
      fetchedAt: _epoch,
      primary:
          '[00:00.000]${song.title}\n'
          '[00:06.000]第一段旋律\n'
          '[00:12.000]第二段旋律\n'
          '[00:18.000]尾声',
      translated:
          '[00:06.000]First phrase\n'
          '[00:12.000]Second phrase\n'
          '[00:18.000]Outro',
    );
  }

  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async {
    await getTrack(track.key, scope: scope);
    const items = [
      CommentItem(
        id: 'demo-lyrics',
        userName: 'NoraMusic 演示',
        text: '试听曲目的歌词会在第 6、12 和 18 秒切换。',
        time: '2026-01-01',
        likes: 2,
      ),
      CommentItem(
        id: 'demo-playback',
        userName: 'NoraMusic 演示',
        text: '开启自动缓存后，可在离线随身听中找到试听过的样例。',
        time: '2026-01-02',
      ),
    ];
    return CommentsDocument(
      trackKey: track.key,
      items: sort == CommentSort.hot ? items : items.reversed.toList(),
      total: items.length,
      sort: sort,
      fetchedAt: _epoch,
    );
  }
}

/// Test builds can point AVPlayer at the same WAV samples over HTTPS.
/// Without an override the samples are synthesized on the device.
final class DemoPlaybackResolver implements PlaybackUrlResolver {
  DemoPlaybackResolver({
    required this.cacheDirectory,
    required this.enabled,
    this.mediaBase = const String.fromEnvironment('NORA_IOS_MOCK_MEDIA_BASE'),
  });

  final Future<Directory> Function() cacheDirectory;
  final bool enabled;
  final String mediaBase;
  final _writes = <String, Future<Uri>>{};

  @override
  bool get requiresProviderPayload => false;

  @override
  Future<ResolvedTrackUrl> resolve(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  }) async {
    final id = track.key.remoteSongId;
    final notes = _tracks[id]?.$2;
    if (!enabled || track.key.sourceCode != SourceCode.demo || notes == null) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.resourceUnavailable,
          message: '当前音源无法播放这首歌',
          kind: AppErrorKind.unsupported,
          retryable: false,
        ),
      );
    }
    if (cancellation?.isCancelled == true) throw requestFailure('Cancelled');
    final uri = mediaBase.isEmpty
        ? await _writes.putIfAbsent(id, () async {
            try {
              return await _writeSample(id, notes);
            } finally {
              _writes.remove(id);
            }
          })
        : _httpsSample(id);
    if (cancellation?.isCancelled == true) throw requestFailure('Cancelled');
    return ResolvedTrackUrl(
      key: track.key,
      url: uri.toString(),
      quality: '128k',
      platform: track.key.sourceCode,
      fromCache: false,
      runtimeGeneration: 0,
    );
  }

  Uri _httpsSample(String id) {
    final uri = Uri.tryParse(mediaBase);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !uri.path.endsWith('/')) {
      throw const FormatException('Mock media base must be an HTTPS directory');
    }
    return uri.resolve('$id.wav');
  }

  Future<Uri> _writeSample(String id, List<double> notes) async {
    final root = await cacheDirectory();
    final folder = await Directory(p.join(root.path, 'nora-demo-v1'))
        .create(recursive: true);
    final file = File(p.join(folder.path, '$id.wav'));
    if (await file.exists()) return file.uri;
    final partial = File(p.join(folder.path, '$id.tmp'));
    try {
      await partial.writeAsBytes(_wave(notes), flush: true);
      return (await partial.rename(file.path)).uri;
    } finally {
      if (await partial.exists()) await partial.delete();
    }
  }

  Uint8List _wave(List<double> notes) {
    const rate = 22050;
    const bytesPerSample = 2;
    final length = rate * _duration.inSeconds * bytesPerSample;
    final data = ByteData(44 + length);
    void textAt(int offset, String value) {
      for (final (index, byte) in value.codeUnits.indexed) {
        data.setUint8(offset + index, byte);
      }
    }

    void int16(int offset, int value) =>
        data.setInt16(offset, value, Endian.little);
    void int32(int offset, int value) =>
        data.setInt32(offset, value, Endian.little);

    textAt(0, 'RIFF');
    int32(4, length + 36);
    textAt(8, 'WAVEfmt ');
    int32(16, 16);
    int16(20, 1);
    int16(22, 1);
    int32(24, rate);
    int32(28, rate * bytesPerSample);
    int16(32, bytesPerSample);
    int16(34, 16);
    textAt(36, 'data');
    int32(40, length);
    for (var i = 0; i < length ~/ bytesPerSample; i++) {
      final beat = i ~/ rate;
      final t = (i % rate) / rate;
      final phase = 2 * math.pi * notes[beat % notes.length] * t;
      final envelope = math.min(t * 35, 1) * (1 - t) * (1 - t);
      final sample =
          4000 * envelope * (math.sin(phase) + .2 * math.sin(2 * phase));
      int16(44 + bytesPerSample * i, sample.round());
    }
    return data.buffer.asUint8List();
  }
}
