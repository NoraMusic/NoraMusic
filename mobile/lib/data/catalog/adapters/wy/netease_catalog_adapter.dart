import 'dart:convert';

import 'package:noramusic/data/catalog/adapters/shared/catalog_chart.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_metadata.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_strategy.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';

final class NeteaseCatalogAdapter extends CatalogStrategy {
  NeteaseCatalogAdapter(this.transport);
  final CatalogTransport transport;
  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) async {
    List<PlaylistCategory> parse(Object? value) {
      final root = _root(value);
      final groups = object(root['categories']);
      return [
        for (final raw in array(root['sub']))
          PlaylistCategory(
            id: requiredText(object(raw)['name']),
            name: requiredText(object(raw)['name']),
            group: requiredText(groups[text(object(raw)['category'])]),
            hot: object(raw)['hot'] == true,
          ),
      ];
    }

    final response = await transport.get(
      _uri('playlist/catalogue', {}),
      scope: scope,
      resource: 'playlistCategories',
      validate: parse,
    );
    return parse(response.value);
  }

  static const hosts = {'music.163.com'};
  @override
  SourceCode get code => SourceCode('wy');
  @override
  CatalogCapabilities get capabilities => CatalogCapabilities(
    sourceCode: code,
    searchTypes: {SearchType.track, SearchType.playlist},
    recommendedPlaylists: true,
    playlistTracks: true,
    trackDetails: true,
    charts: true,
    lyrics: true,
    comments: true,
  );
  @override
  PlatformPageRules pageRulesFor(CatalogOperation operation) {
    if (operation == CatalogOperation.charts) {
      return PlatformPageRules(
        firstPage: 1,
        pageSizeMode: PlatformPageSizeMode.variable,
        maxPageSize: 100,
        hasMoreRule: PlatformHasMoreRule.total,
      );
    }
    if (operation != CatalogOperation.search &&
        operation != CatalogOperation.recommendedPlaylists) {
      return super.pageRulesFor(operation);
    }
    return PlatformPageRules(
      firstPage: 0,
      pageSizeMode: PlatformPageSizeMode.variable,
      usesOffset: true,
      maxPageSize: 100,
      hasMoreRule: PlatformHasMoreRule.total,
    );
  }

  Uri _uri(String path, Map<String, String> query) =>
      Uri.https('music.163.com', '/api/$path', query);
  Map<String, dynamic> _root(Object? value) {
    final root = object(value);
    checkCode(root, 200);
    return root;
  }

  Object? _imageValue(Map<String, dynamic> row, Map<String, dynamic> album) {
    return CatalogCoverParser.first([
      album['picUrl'],
      album['pic'],
      album['picUrlStr'],
      album['blurPicUrl'],
      row['picUrl'],
      row['pic'],
      row['coverImgUrl'],
      row['coverUrl'],
    ], source: code);
  }

  Track mapTrack(Map<String, dynamic> row) {
    final album = object(row['album'] ?? row['al']);
    final artists = array(row['artists'] ?? row['ar']).map((item) {
      final a = object(item);
      return ArtistRef(
        name: requiredText(a['name']),
        sourceCode: code,
        remoteId: optionalId(a['id']),
      );
    }).toList();
    return makeTrack(
      source: code,
      id: requiredText(row['id']),
      title: row['name'],
      artists: artists,
      album: album['name'],
      albumId: album['id'],
      cover: _imageValue(row, album),
      durationMs: row['dt'] ?? row['duration'],
      meta: {'songId': originalId(row['id'])},
    );
  }

  String _commentTime(Object? value) {
    final millis = int.tryParse(text(value));
    if (millis == null || millis <= 0) return text(value);
    return DateTime.fromMillisecondsSinceEpoch(millis).toIso8601String();
  }

  CommentItem _comment(Map<String, dynamic> row) => CommentItem(
    id: requiredText(row['commentId']),
    userName: text(object(row['user'])['nickname']),
    text: text(row['content']),
    time: _commentTime(row['time']),
    likes: int.tryParse(text(row['likedCount'])) ?? 0,
    replies: [
      for (final raw in array(row['beReplied'] ?? const []))
        () {
          final reply = object(raw);
          final user = object(reply['user']);
          return CommentReply(
            id: requiredText(reply['beRepliedCommentId']),
            userName: text(user['nickname']),
            text: text(reply['content']),
            time: _commentTime(reply['time']),
            likes: int.tryParse(text(reply['likedCount'])) ?? 0,
          );
        }(),
    ],
  );

  @override
  Future<LyricsDocument?> getLyrics(
    Track track, {
    required RequestScope scope,
  }) async {
    requireSource(track.key.sourceCode);
    final response = await transport.get(
      _uri('song/lyric', {
        'id': track.key.remoteSongId,
        'lv': '1',
        'kv': '1',
        'tv': '-1',
        'rv': '1',
      }),
      scope: scope,
      resource: 'lyrics',
      validate: (value) {
        final root = _root(value);
        final lrc = root['lrc'];
        if (lrc != null && lrc is! Map<String, dynamic>) schema();
        final translated = root['tlyric'];
        if (translated != null && translated is! Map<String, dynamic>) {
          schema();
        }
      },
    );
    final root = _root(response.value);
    final lrc = root['lrc'];
    final primary = lrc is Map<String, dynamic> ? text(lrc['lyric']) : '';
    if (primary.trim().isEmpty) return null;
    final translated = root['tlyric'];
    final romanized = root['romalrc'];
    return CatalogLyrics.document(
      track: track,
      source: code,
      fetchedAt: response.fetchedAt,
      primary: primary,
      translated: translated is Map<String, dynamic>
          ? text(translated['lyric'])
          : null,
      romanized: romanized is Map<String, dynamic>
          ? text(romanized['lyric'])
          : null,
    );
  }

  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async {
    requireSource(track.key.sourceCode);
    final resourceId = 'R_SO_4_${track.key.remoteSongId}';
    final response = await transport.get(
      _uri(
        sort == CommentSort.hot
            ? 'v1/resource/hotcomments/$resourceId'
            : 'v1/resource/comments/$resourceId',
        {'limit': '20', 'offset': '0'},
      ),
      scope: scope,
      resource: 'comments-${sort.name}',
      validate: (value) {
        final root = _root(value);
        final list = sort == CommentSort.hot
            ? root['hotComments']
            : root['comments'];
        array(list ?? const []);
        count(root['total']);
      },
    );
    final root = _root(response.value);
    final rawItems = sort == CommentSort.hot
        ? array(root['hotComments'] ?? const [])
        : array(root['comments'] ?? const []);
    return CatalogComments.document(
      track: track,
      source: code,
      sort: sort,
      fetchedAt: response.fetchedAt,
      items: [for (final raw in rawItems) _comment(object(raw))],
      total: count(root['total']),
    );
  }

  Playlist mapPlaylist(Map<String, dynamic> row) => makePlaylist(
    code,
    id: row['id'],
    title: row['name'],
    cover: _coverCandidate(row),
    description: row['description'],
  );

  Object? _coverCandidate(Map<String, dynamic> row) {
    return CatalogCoverParser.first([
      row['coverImgUrl'],
      row['coverImgUrlRes'],
      row['picUrl'],
      row['coverUrl'],
      row['albumPic'],
      row['backgroundCoverUrl'],
    ], source: code);
  }

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    requireList(request);
    final response = await transport.get(
      _uri('toplist', const {}),
      scope: scope,
      resource: 'charts',
      validate: (v) =>
          mapItems(array(_root(v)['list']), mapPlaylist, (p) => p.id),
    );
    // Netease chart IDs are playlist IDs, including detail and trackIds lookup.
    return sliceCatalog(
      response,
      array(_root(response.value)['list']),
      request.page,
      mapPlaylist,
      (p) => p.id,
    );
  }

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    if (request.type == SearchType.playlist) {
      requireSource(request.source);
      return _searchPlaylists(request, scope);
    }
    requireSearch(request);
    Map<String, dynamic> validate(Object? value) {
      final data = object(_root(value)['result']);
      final total = count(data['songCount']);
      mapItems(
        array(data['songs'] ?? (total == 0 ? [] : null)),
        mapTrack,
        (t) => t.key,
      );
      return data;
    }

    final response = await transport.get(
      _uri('search/get/web', const {}),
      form: {
        's': request.query,
        'type': '1',
        'limit': '${request.pageSize}',
        'offset': '${(request.page - 1) * request.pageSize}',
      },
      scope: scope,
      resource: 'search',
      validate: validate,
    );
    final data = validate(response.value);
    final items = mapItems(array(data['songs'] ?? []), mapTrack, (t) => t.key);
    var tracks = items.items;
    final missingCovers = [
      for (final track in tracks)
        if (track.coverUrl == null) track.key.remoteSongId,
    ];
    if (missingCovers.isNotEmpty) {
      try {
        final details = await _details(missingCovers, scope);
        final detailed = {
          for (final track in mapItems(
            array(_root(details.value)['songs']),
            mapTrack,
            (t) => t.key,
          ).items)
            track.key: track,
        };
        tracks = [
          for (final track in tracks)
            if (track.coverUrl == null && detailed[track.key]?.coverUrl != null)
              detailed[track.key]!
            else
              track,
        ];
      } on CatalogException {
        if (scope.isCancelled) rethrow;
        // Search results remain usable when supplemental artwork fails.
      }
    }
    final total = count(data['songCount']);
    return CatalogSearchPage(
      query: request.query,
      source: code,
      tracks: tracks,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: request.pageSize,
        total: total,
        providerRawCount: items.rawCount,
        providerPageFingerprint: pageFingerprint(array(data['songs'] ?? [])),
        hasMore: request.page * request.pageSize < total,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: items.warnings,
    );
  }

  Future<CatalogSearchPage> _searchPlaylists(
    SearchRequest request,
    RequestScope scope,
  ) async {
    Map<String, dynamic> parse(Object? value) {
      final data = object(_root(value)['result']);
      final total = count(data['playlistCount']);
      mapItems(
        array(data['playlists'] ?? (total == 0 ? [] : null)),
        mapPlaylist,
        (playlist) => playlist.id,
      );
      return data;
    }

    final response = await transport.get(
      _uri('search/get/web', const {}),
      form: {
        's': request.query,
        'type': '1000',
        'limit': '${request.pageSize}',
        'offset': '${(request.page - 1) * request.pageSize}',
      },
      scope: scope,
      resource: 'playlistSearch',
      validate: parse,
    );
    final data = parse(response.value);
    final rows = array(data['playlists'] ?? const []);
    final items = mapItems(rows, mapPlaylist, (playlist) => playlist.id);
    final total = count(data['playlistCount']);
    return CatalogSearchPage(
      query: request.query,
      source: code,
      playlists: items.items,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: request.pageSize,
        total: total,
        providerRawCount: items.rawCount,
        providerPageFingerprint: pageFingerprint(rows),
        hasMore: request.page * request.pageSize < total,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: items.warnings,
    );
  }

  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    requireSource(request.source);
    void validate(Object? value) {
      final root = _root(value);
      count(root['total']);
      mapItems(array(root['playlists']), mapPlaylist, (p) => p.id);
    }

    final page = request.page;
    final response = await transport.get(
      _uri('playlist/list', {
        'cat': request.category ?? '全部',
        'order': request.sort == CatalogSort.hot ? 'hot' : 'new',
        'offset': '${(page.page - 1) * page.pageSize}',
        'limit': '${page.pageSize}',
      }),
      scope: scope,
      resource: 'recommendedPlaylists',
      validate: validate,
    );
    final root = _root(response.value);
    final items = mapItems(array(root['playlists']), mapPlaylist, (p) => p.id);
    final total = count(root['total']);
    return CatalogPage(
      items: items.items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: total,
        providerRawCount: items.rawCount,
        providerPageFingerprint: pageFingerprint(array(root['playlists'])),
        hasMore: page.page * page.pageSize < total,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: items.warnings,
    );
  }

  Future<CatalogDocument> _playlist(CatalogEntityKey key, RequestScope scope) {
    requirePlaylist(key);
    return transport.get(
      _uri('v6/playlist/detail', {'id': key.remoteId, 'n': '100000', 's': '0'}),
      scope: scope,
      resource: 'playlist',
      validate: (value) {
        final list = object(_root(value)['playlist']);
        if (text(list['id']) != key.remoteId) schema();
        mapPlaylist(list);
        final ids = array(list['trackIds']);
        // Do not report a restricted, truncated response as the full playlist.
        if (ids.length != count(list['trackCount'])) {
          throw catalogFailure(
            ErrorCodes.accessRestricted,
            '网易仅返回部分歌单曲目，可能需要登录',
          );
        }
        for (final id in ids) {
          requiredText(object(id)['id']);
        }
      },
    );
  }

  @override
  Future<Playlist> getPlaylist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async => mapPlaylist(
    object(_root((await _playlist(key, scope)).value)['playlist']),
  );

  Future<CatalogDocument> _details(List<String> ids, RequestScope scope) =>
      transport.get(
        _uri('song/detail', {'ids': jsonEncode(ids)}),
        scope: scope,
        resource: 'trackDetails',
        validate: (value) {
          final songs = array(_root(value)['songs']);
          final mapped = mapItems(songs, mapTrack, (t) => t.key);
          if (mapped.items.any((t) => !ids.contains(t.key.remoteSongId))) {
            schema();
          }
        },
      );
  @override
  Future<CatalogPage<Track>> getPlaylistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    final listing = await _playlist(key, scope);
    final ids = array(object(_root(listing.value)['playlist'])['trackIds'])
        .map((v) => requiredText(object(v)['id']))
        .toList();
    final selected = ids
        .skip((page.page - 1) * page.pageSize)
        .take(page.pageSize)
        .toList();
    var tracks = <Track>[];
    var warnings = <AppError>[];
    var date = listing.fetchedAt;
    var stale = listing.stale;
    if (selected.isNotEmpty) {
      final details = await _details(selected, scope);
      final mapped = mapItems(
        array(_root(details.value)['songs']),
        mapTrack,
        (t) => t.key,
      );
      final byId = {for (final t in mapped.items) t.key.remoteSongId: t};
      tracks = [
        for (final id in selected)
          if (byId[id] != null) byId[id]!,
      ];
      warnings = [...mapped.warnings];
      if (tracks.length != selected.length) {
        if (tracks.isEmpty) {
          throw catalogFailure(ErrorCodes.accessRestricted, '此页歌曲详情不可访问');
        }
        warnings.add(
          catalogFailure(ErrorCodes.accessRestricted, '部分歌曲详情不可访问').error,
        );
      }
      if (details.fetchedAt.isBefore(date)) date = details.fetchedAt;
      stale |= details.stale;
    }
    return CatalogPage(
      items: tracks,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: ids.length,
        providerRawCount: selected.length,
        providerPageFingerprint: pageFingerprint(selected),
        hasMore: page.page * page.pageSize < ids.length,
      ),
      fetchedAt: date,
      stale: stale,
      warnings: warnings,
    );
  }

  @override
  Future<Track> getTrack(SongKey key, {required RequestScope scope}) async {
    requireSource(key.sourceCode);
    final details = await _details([key.remoteSongId], scope);
    final rows = array(_root(details.value)['songs']);
    if (rows.isEmpty) throw catalogFailure(ErrorCodes.trackNotFound, '未找到该歌曲');
    if (rows.length != 1) schema();
    return mapTrack(object(rows.single));
  }
}
