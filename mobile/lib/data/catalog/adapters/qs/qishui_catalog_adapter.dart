import 'dart:convert';
import 'dart:typed_data';

import 'package:noramusic/data/catalog/adapters/shared/catalog_chart.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_metadata.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_strategy.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/domain/services/qishui_track_metadata.dart';

const _catalogHost = 'api.qishui.com';
const _searchHost = 'api-vehicle.volcengine.com';
const _h5Host = 'beta-luna.douyin.com';
const _webParams = {
  'aid': '386088',
  'device_platform': 'web',
  'channel': 'pc_web',
};

// PC 榜单接口需要指定榜单 ID。榜名、封面及排名从榜单响应读取。
const _chartIds = [
  '7036274230471712007', // 热歌榜
  '7060812597884869927', // 新歌榜
  '7061475546400005410', // 欧美榜
  '7415959718721494311', // 音乐人歌曲榜
];

// 分类 ID 是发现接口的 sub_channel_id；0 留给「全部」推荐。
const _categories = [
  PlaylistCategory(id: '14', name: '流行', group: '曲风', hot: true),
  PlaylistCategory(id: '8', name: '华语', group: '曲风', hot: true),
  PlaylistCategory(id: '9', name: '欧美', group: '曲风', hot: true),
  PlaylistCategory(id: '20', name: '国风', group: '曲风', hot: true),
  PlaylistCategory(id: '18', name: '民谣', group: '曲风'),
  PlaylistCategory(id: '15', name: '摇滚', group: '曲风'),
  PlaylistCategory(id: '38', name: '说唱', group: '曲风'),
  PlaylistCategory(id: '16', name: '电子', group: '曲风'),
  PlaylistCategory(id: '19', name: 'R&B', group: '曲风'),
  PlaylistCategory(id: '69', name: '治愈', group: '场景'),
  PlaylistCategory(id: '45', name: '睡前', group: '场景'),
  PlaylistCategory(id: '40', name: '学习', group: '场景'),
];

/// 汽水公开目录。搜索来自车载曲库，发现和歌单来自 PC，歌词和评论来自网页端。
final class QishuiCatalogAdapter extends CatalogStrategy {
  QishuiCatalogAdapter(this.transport);

  final CatalogTransport transport;
  static const hosts = {_catalogHost, _searchHost, _h5Host};

  @override
  SourceCode get code => SourceCode.qs;

  @override
  CatalogCapabilities get capabilities => const CatalogCapabilities(
    sourceCode: SourceCode.qs,
    searchTypes: {SearchType.track},
    recommendedPlaylists: true,
    playlistTracks: true,
    charts: true,
    lyrics: true,
    comments: true,
  );

  @override
  PlatformPageRules pageRulesFor(CatalogOperation operation) {
    if (operation == CatalogOperation.search ||
        operation == CatalogOperation.playlistTracks) {
      return PlatformPageRules(
        firstPage: 1,
        pageSizeMode: PlatformPageSizeMode.variable,
        maxPageSize: 100,
        hasMoreRule: PlatformHasMoreRule.providerFlag,
        cursorSupported: true,
      );
    }
    return super.pageRulesFor(operation);
  }

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    requireSearch(request);
    final cursor = request.cursor;
    if (request.page > 1 && cursor == null) _stalled('汽水搜索');
    final offset = cursor == null ? 0 : _searchOffset(cursor, request.query);
    ({List<dynamic> rows, String? nextCursor}) readPage(Object? value) {
      final root = object(value);
      if (text(root['errno']) != '0') {
        throw catalogFailure(ErrorCodes.catalogUnavailable, '汽水搜索暂不可用，请重试');
      }
      final data = object(root['data']);
      final rows = switch (data['list']) {
        final List<dynamic> list => list,
        null when data['has_more'] == false => const <dynamic>[],
        _ => schema(),
      };
      final hasMore = data['has_more'];
      if (hasMore is! bool) schema();
      final next = hasMore
          ? switch (data['search_params']) {
              final String value when value.isNotEmpty => value,
              _ => _stalled('汽水搜索'),
            }
          : null;
      if (next != null &&
          (rows.isEmpty || _searchOffset(next, request.query) <= offset)) {
        _stalled('汽水搜索');
      }
      return (rows: rows, nextCursor: next);
    }

    final response = await transport.get(
      Uri.https(_searchHost, '/v2/search/type', {
        'keyword': request.query,
        'search_type': 'music',
        'search_source': 'qishui',
        'limit': '${request.pageSize}',
        'search_params': ?cursor,
      }),
      scope: scope,
      resource: 'search',
      validate: readPage,
    );
    final (:rows, :nextCursor) = readPage(response.value);
    final tracks = mapItems(rows, _searchTrack, (Track track) => track.key);
    return CatalogSearchPage(
      query: request.query,
      source: code,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: request.pageSize,
        hasMore: nextCursor != null,
        nextCursor: nextCursor,
        providerPageFingerprint: pageFingerprint(
          tracks.items.map((track) => track.key.remoteSongId).toList(),
        ),
        providerRawCount: tracks.rawCount,
      ),
      tracks: tracks.items,
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: tracks.warnings,
    );
  }

  // 车载接口要求把上一页返回的 search_params 原样传回；独立 offset 参数不会翻页。
  static int _searchOffset(String cursor, String query) {
    if (cursor.length > 8192) _stalled('汽水搜索');
    final Object? decoded;
    try {
      decoded = jsonDecode(cursor);
    } on FormatException {
      _stalled('汽水搜索');
    }
    if (decoded
        case {
          'keyword': final String keyword,
          'search_source': 'qishui',
          'search_type': 'music',
          'offset': final int offset,
        }
        when keyword == query && offset >= 0) {
      return offset;
    }
    _stalled('汽水搜索');
  }

  static Track _searchTrack(Map<String, dynamic> row) {
    if (row['source'] != 'qishui' || row['media_type'] != 'music') schema();
    final artist = row['author_info'];
    final artistName = artist is Map ? text(artist['name']) : '';
    final seconds = int.tryParse(text(row['duration']));
    return _track(
      id: _id(row['item_id']),
      title: requiredText(row['title']),
      artists: [
        artistName.isEmpty
            ? ArtistRef.unknown
            : ArtistRef(name: artistName, sourceCode: SourceCode.qs),
      ],
      durationMs: seconds == null ? null : seconds * 1000,
      cover: CatalogCoverParser.parse(row['cover_url']),
    );
  }

  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) async => _categories;

  @override
  Future<Track> getTrack(SongKey key, {required RequestScope scope}) async =>
      unsupported();

  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    requireSource(request.source);
    final category = request.category;
    if (request.sort != CatalogSort.hot ||
        (category != null && !_categories.any((item) => item.id == category))) {
      unsupported();
    }

    List<dynamic> rows(Object? value) {
      final root = _publicResponse(value);
      return [
        for (final block in array(root['inner_block']))
          for (final resource in array(object(block)['resources']))
            if (object(resource)['type'] == 'playlist')
              object(object(resource)['entity'])['playlist'],
      ];
    }

    final response = await transport.get(
      Uri.https(_catalogHost, '/luna/pc/discover/mix', _webParams),
      scope: scope,
      resource: 'qishuiRecommendations',
      jsonBody: {
        'block_type': 'discover_playlist_mix',
        'feed_discover_extra': const <String, Object?>{},
        'sub_channel_id': category == null ? 0 : int.parse(category),
      },
      validate: (value) =>
          mapItems(rows(value), _playlist, (Playlist p) => p.id),
    );
    // 响应没有续页游标，按已缓存的这一批歌单分页。
    return sliceCatalog(
      response,
      rows(response.value),
      request.page,
      _playlist,
      (Playlist p) => p.id,
    );
  }

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    requireList(request);
    final page = request.page;
    final ids = _chartIds
        .skip((page.page - 1) * page.pageSize)
        .take(page.pageSize);
    final responses = await Future.wait([
      for (final id in ids) _chartDocument(id, scope),
    ]);
    return CatalogPage(
      items: [for (final response in responses) _chart(response)],
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: _chartIds.length,
        hasMore: page.page * page.pageSize < _chartIds.length,
        providerRawCount: responses.length,
      ),
      fetchedAt: responses.firstOrNull?.fetchedAt ?? DateTime.now().toUtc(),
      stale: responses.any((response) => response.stale),
    );
  }

  Future<CatalogDocument> _chartDocument(String id, RequestScope scope) =>
      transport.get(
        Uri.https(_catalogHost, '/luna/pc/charts/$id', _webParams),
        scope: scope,
        resource: 'chartTracks',
        validate: (value) {
          final chart = object(_publicResponse(value)['chart']);
          if (_id(chart['id']) != id) schema();
          requiredText(chart['title']);
          array(chart['track_ranks']);
        },
      );

  static Playlist _chart(CatalogDocument response) {
    final chart = object(object(response.value)['chart']);
    final style = chart['style'];
    final description = style is Map ? text(style['desc']) : '';
    return Playlist(
      id: 'chart-${_id(chart['id'])}',
      kind: PlaylistKind.publicRecommendation,
      title: requiredText(chart['title']),
      description: description.isEmpty ? null : description,
      coverUrl: style is Map ? _cover(style['bg_url']) : null,
      sourceCode: SourceCode.qs,
      createdAt: response.fetchedAt,
      updatedAt: response.fetchedAt,
    );
  }

  @override
  Future<Playlist> getPlaylist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    requirePlaylist(key);
    if (key.remoteId.startsWith('chart-')) {
      return _chart(await _chartDocument(chartId(key.remoteId), scope));
    }
    final response = await _playlistPage(key.remoteId, PageRequest(), scope);
    return _playlist(object(object(response.value)['playlist']));
  }

  @override
  Future<CatalogPage<Track>> getPlaylistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    requirePlaylist(key);
    if (key.remoteId.startsWith('chart-')) {
      final response = await _chartDocument(chartId(key.remoteId), scope);
      final chart = object(object(response.value)['chart']);
      return sliceCatalog(
        response,
        array(chart['track_ranks']),
        page,
        (row) => _playlistTrack(object(row['track'])),
        (track) => track.key,
      );
    }
    final response = await _playlistPage(key.remoteId, page, scope);
    final root = object(response.value);
    final total = count(object(root['playlist'])['count_tracks']);
    final rows = _playlistRows(root);
    final tracks = [for (final row in rows) _playlistTrack(object(row))];
    final hasMore = root['has_more'] == true;
    final next = hasMore ? int.tryParse(text(root['next_cursor'])) : null;
    final offset = int.parse(page.cursor ?? '0');
    if (hasMore && (rows.isEmpty || next == null || next <= offset)) {
      _stalled('汽水歌单');
    }
    return CatalogPage(
      items: List.unmodifiable(tracks),
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: total,
        hasMore: hasMore,
        nextCursor: next?.toString(),
        providerRawCount: rows.length,
        providerPageFingerprint: pageFingerprint(
          tracks.map((track) => track.key.remoteSongId).toList(),
        ),
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
    );
  }

  Future<CatalogDocument> _playlistPage(
    String remoteId,
    PageRequest page,
    RequestScope scope,
  ) {
    final id = _id(remoteId);
    final cursor = page.cursor ?? '0';
    final offset = int.tryParse(cursor);
    if (offset == null ||
        offset < 0 ||
        (page.page > 1 && page.cursor == null)) {
      _stalled('汽水歌单');
    }
    return transport.get(
      Uri.https(_catalogHost, '/luna/pc/playlist/detail', {
        ..._webParams,
        'playlist_id': id,
        'cursor': cursor,
        'count': '${page.pageSize}',
      }),
      scope: scope,
      resource: 'playlistTracks',
      validate: (value) {
        final root = _publicResponse(value);
        final playlist = object(root['playlist']);
        if (_id(playlist['id']) != id) schema();
        count(playlist['count_tracks']);
        if (root['has_more'] != null && root['has_more'] is! bool) schema();
        for (final row in _playlistRows(root)) {
          _playlistTrack(object(row));
        }
      },
    );
  }

  @override
  Future<LyricsDocument?> getLyrics(
    Track track, {
    required RequestScope scope,
  }) async {
    final id = _trackId(track);

    String readContent(Object? value) {
      final root = object(value);
      if (_statusCode(root) == '1000091') return ''; // 单曲页没有该曲目。
      _publicResponse(root);
      final seoTrack = object(object(root['seo_track'])['track']);
      if (_id(seoTrack['id']) != id) schema();
      final lyric = root['lyric'];
      if (lyric == null) return '';
      return switch (object(lyric)['content']) {
        null => '',
        final String content => content,
        _ => schema(),
      };
    }

    final response = await transport.get(
      Uri.https(_h5Host, '/luna/h5/seo_track', {
        'device_platform': 'web',
        'track_id': id,
      }),
      scope: scope,
      resource: 'lyrics',
      validate: readContent,
    );
    final raw = readContent(response.value);
    final lines = _parseLyrics(raw);
    if (lines.isEmpty) return null;
    return LyricsDocument(
      trackKey: track.key,
      lines: lines,
      sourceCode: code,
      fetchedAt: response.fetchedAt.toUtc(),
    );
  }

  static final _lyricTiming = RegExp(r'^\s*\[(\d{1,9}),(\d{1,9})\]');
  static final _wordTiming = RegExp(r'<-?\d+,-?\d+(?:,-?\d+)?>');

  // 汽水 KRC 使用 [行起始毫秒,持续毫秒]，行内还带有逐字时间标签。
  static List<LyricLine> _parseLyrics(String raw) {
    final lines = <LyricLine>[];
    for (final row in const LineSplitter().convert(raw)) {
      final timing = _lyricTiming.firstMatch(row);
      if (timing == null) continue;
      final lyric = row
          .substring(timing.end)
          .replaceAll(_wordTiming, '')
          .trim();
      if (lyric.isEmpty) continue;
      final start = Duration(milliseconds: int.parse(timing[1]!));
      lines.add(
        LyricLine(
          start: start,
          end: start + Duration(milliseconds: int.parse(timing[2]!)),
          text: lyric,
        ),
      );
    }
    if (lines.isEmpty) return CatalogLyrics.parse(raw);
    return lines..sort((a, b) => a.start.compareTo(b.start));
  }

  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async {
    final id = _trackId(track);
    ({List<CommentItem> items, int total}) readComments(Object? value) {
      final root = _publicResponse(value);
      final mapped = mapItems(
        array(root['comments'] ?? const []),
        _comment,
        (comment) => comment.id,
      );
      return (items: mapped.items, total: count(root['count']));
    }

    final response = await transport.get(
      Uri.https(_h5Host, '/luna/h5/comments', {
        'device_platform': 'web',
        'group_id': id,
        'count': '20',
        'cursor': '0',
        // 默认顺序是平台热评，time 返回按时间倒序的最新评论。
        if (sort == CommentSort.newest) 'sort_type': 'time',
      }),
      scope: scope,
      resource: 'comments',
      validate: readComments,
    );
    final (:items, :total) = readComments(response.value);
    return CatalogComments.document(
      track: track,
      source: code,
      sort: sort,
      fetchedAt: response.fetchedAt,
      items: items,
      total: total,
    );
  }

  static CommentItem _comment(Map<String, dynamic> row) {
    final user = row['user'];
    final nickname = user is Map ? text(user['nickname']) : '';
    final seconds = int.tryParse(text(row['time_created'])) ?? 0;
    return CommentItem(
      id: requiredText(row['id']),
      userName: nickname.isEmpty ? '汽水用户' : nickname,
      text: requiredText(row['content']),
      time: seconds > 0
          ? DateTime.fromMillisecondsSinceEpoch(
              seconds * 1000,
              isUtc: true,
            ).toIso8601String()
          : '',
      likes: int.tryParse(text(row['count_digged'])) ?? 0,
    );
  }

  static String _trackId(Track track) {
    final key = qishuiPlaybackKey(track.key);
    if (key == null) throw const FormatException('Wrong platform');
    return _id(key.remoteSongId);
  }

  static Iterable<dynamic> _playlistRows(Map<String, dynamic> root) sync* {
    for (final raw in array(root['media_resources'] ?? const [])) {
      final item = object(raw);
      if (item['type'] == 'track') {
        yield object(object(item['entity'])['track_wrapper'])['track'];
      }
    }
  }

  static Track _playlistTrack(Map<String, dynamic> row) {
    final artists = [
      for (final item in array(row['artists']))
        ArtistRef(
          name: requiredText(object(item)['name']),
          sourceCode: SourceCode.qs,
          remoteId: optionalId(object(item)['id']),
        ),
    ];
    if (artists.isEmpty) schema();
    final album = row['album'];
    final albumName = album is Map ? text(album['name']) : '';
    return _track(
      id: _id(row['id']),
      title: requiredText(row['name']),
      artists: artists,
      album: albumName.isEmpty
          ? null
          : AlbumRef(
              title: albumName,
              sourceCode: SourceCode.qs,
              remoteId: optionalId((album as Map)['id']),
            ),
      durationMs: int.tryParse(text(row['duration'])),
      cover:
          _cover(row['url_cover']) ??
          (album is Map ? _cover(album['url_cover']) : null),
    );
  }

  static Track _track({
    required String id,
    required String title,
    required List<ArtistRef> artists,
    AlbumRef? album,
    int? durationMs,
    Uri? cover,
  }) {
    final now = DateTime.now().toUtc();
    return withQishuiPlaybackMetadata(
      Track(
        key: SongKey(sourceCode: SourceCode.qs, remoteSongId: id),
        title: title,
        artists: artists,
        album: album,
        duration: durationMs != null && durationMs > 0
            ? Duration(milliseconds: durationMs)
            : null,
        coverUrl: cover,
        sourceLabel: '汽水',
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  static Playlist _playlist(Map<String, dynamic> row) {
    final now = DateTime.now().toUtc();
    final id = _id(row['id']);
    final title = text(row['title']);
    final description = text(row['desc']);
    return Playlist(
      id: id,
      kind: PlaylistKind.publicRecommendation,
      title: title.isEmpty ? '汽水歌单 $id' : title,
      description: description.isEmpty ? null : description,
      coverUrl: _cover(row['url_cover']),
      sourceCode: SourceCode.qs,
      createdAt: now,
      updatedAt: now,
    );
  }

  static Uri? _cover(Object? value) {
    if (value case {'urls': final List urls}) {
      for (final raw in urls) {
        var cover = CatalogCoverParser.parse(raw);
        if (cover == null) continue;
        if (cover.path.isEmpty || cover.path.endsWith('/')) {
          final id = text(value['uri']);
          if (id.isEmpty) continue;
          cover = CatalogCoverParser.parse(
            cover.resolve(
              id.contains('~')
                  ? id
                  : '$id~tplv-b829550vbb-crop-center:720:720.jpg',
            ),
          );
        }
        if (cover != null) return cover;
      }
    }
    return null;
  }

  static final _idPattern = RegExp(r'^\d+$');

  static String _id(Object? value) {
    final id = text(originalId(value));
    if (!_idPattern.hasMatch(id)) schema();
    return id;
  }

  static Map<String, dynamic> _publicResponse(Object? value) {
    final root = object(value);
    final status = _statusCode(root);
    if (status.isNotEmpty && status != '0') {
      throw catalogFailure(ErrorCodes.catalogUnavailable, '汽水目录暂不可用，请重试');
    }
    return root;
  }

  static String _statusCode(Map<String, dynamic> root) {
    final status = text(root['status_code']);
    return status.isNotEmpty
        ? status
        : text(object(root['status_info'])['status_code']);
  }

  static Never _stalled(String resource) => throw catalogFailure(
    ErrorCodes.paginationStalled,
    '$resource未能加载下一页，请重试',
  );

  /// 响应可能附带试听地址和平台上下文。缓存仅保留目录映射所需字段。
  static String decodeMetadata(Uint8List bytes) {
    const fields = {
      'errno',
      'data',
      'list',
      'has_more',
      'search_params',
      'source',
      'media_type',
      'item_id',
      'title',
      'author_info',
      'name',
      'duration',
      'cover_url',
      'inner_block',
      'resources',
      'type',
      'entity',
      'playlist',
      'status_info',
      'status_code',
      'next_cursor',
      'media_resources',
      'count_tracks',
      'id',
      'desc',
      'url_cover',
      'uri',
      'urls',
      'track_wrapper',
      'track',
      'artists',
      'album',
      'chart',
      'track_ranks',
      'style',
      'bg_url',
      'seo_track',
      'lyric',
      'time_created',
      'count_digged',
      'user',
      'nickname',
    };
    try {
      return jsonEncode(
        jsonDecode(
          utf8.decode(bytes),
          reviver: (key, value) {
            if (value is! Map<String, dynamic>) return value;
            final keepCommentList =
                key == null && !value.containsKey('seo_track');
            final keepContent =
                key == 'lyric' ||
                (key is int && value.containsKey('time_created'));
            return {
              for (final entry in value.entries)
                if (fields.contains(entry.key) ||
                    (keepCommentList &&
                        const {'comments', 'count'}.contains(entry.key)) ||
                    (keepContent && entry.key == 'content'))
                  entry.key: entry.value,
            };
          },
        ),
      );
    } on FormatException {
      throw catalogFailure(ErrorCodes.catalogUnavailable, '汽水目录暂未返回有效数据，请重试');
    }
  }
}
