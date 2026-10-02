import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_chart.dart';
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
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/domain/models/playlist_category.dart';

final class MiguCatalogAdapter extends CatalogStrategy {
  MiguCatalogAdapter(this.transport);
  final CatalogTransport transport;
  static const _playlistPageSizeLimit = 50;
  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) async {
    List<PlaylistCategory> parse(Object? value) {
      final groups = array(_data(value));
      List<dynamic> texts(Object? raw) {
        final values = array(object(raw)['texts']);
        if (values.length < 2) schema();
        return values;
      }

      return [
        for (var index = 0; index < groups.length; index++)
          for (final raw in array(object(groups[index])['content']))
            PlaylistCategory(
              id: requiredText(texts(raw)[1]),
              name: requiredText(texts(raw)[0]),
              group: index == 0
                  ? ''
                  : requiredText(
                      object(object(groups[index])['header'])['title'],
                    ),
              hot: index == 0,
            ),
      ];
    }

    final response = await transport.get(
      Uri.https(
        'app.c.nf.migu.cn',
        '/pc/v1.0/template/musiclistplaza-taglist/release',
      ),
      scope: scope,
      resource: 'playlistCategories',
      validate: parse,
    );
    return parse(response.value);
  }

  static const hosts = {
    'app.c.nf.migu.cn',
    'app.u.nf.migu.cn',
    'c.musicapp.migu.cn',
    'd.musicapp.migu.cn',
  };
  @override
  SourceCode get code => SourceCode('mg');
  @override
  CatalogCapabilities get capabilities => CatalogCapabilities(
    sourceCode: code,
    searchTypes: {SearchType.track},
    recommendedPlaylists: true,
    playlistTracks: true,
    trackDetails: true,
    charts: true,
    lyrics: true,
    comments: true,
  );
  @override
  PlatformPageRules pageRulesFor(CatalogOperation operation) {
    if (operation == CatalogOperation.search) {
      return PlatformPageRules(
        firstPage: 1,
        pageSizeMode: PlatformPageSizeMode.fixed,
        fixedPageSize: 20,
        maxPageSize: 20,
        hasMoreRule: PlatformHasMoreRule.total,
      );
    }
    return super.pageRulesFor(operation);
  }

  Uri _uri(String path, [Map<String, String> query = const {}]) =>
      Uri.https('app.u.nf.migu.cn', path, query);

  Uri _playlistInfoUri(String playlistId) => Uri.https(
    'c.musicapp.migu.cn',
    '/MIGUM3.0/resource/playlist/v2.0',
    {'playlistId': playlistId},
  );

  Uri _playlistTracksUri(String playlistId, PageRequest page) {
    final pageSize = page.pageSize > _playlistPageSizeLimit
        ? _playlistPageSizeLimit
        : page.pageSize;
    return Uri.https(
      'app.c.nf.migu.cn',
      '/MIGUM3.0/resource/playlist/song/v2.0',
      {
        'playlistId': playlistId,
        'pageNo': '${page.page}',
        'pageSize': '$pageSize',
      },
    );
  }

  Object? _data(Object? value) {
    final root = object(value);
    checkCode(root, '000000');
    return root['data'];
  }

  Track mapTrack(Map<String, dynamic> row) {
    final artists = array(row['singerList']).map((item) {
      final a = object(item);
      return ArtistRef(
        name: requiredText(a['name']),
        sourceCode: code,
        remoteId: optionalId(a['id']),
      );
    }).toList();
    final formats = array(row['audioFormats'] ?? [])
        .map((v) => text(object(v)['formatType']))
        .toSet();
    final qualitys = qualityMetadata([
      for (final value in array(row['audioFormats'] ?? []))
        {
          'type': switch (text(object(value)['formatType'])) {
            'PQ' => '128k',
            'HQ' => '320k',
            'SQ' => 'flac',
            'ZQ' || 'ZQ24' => 'flac24bit',
            _ => '',
          },
          'size': object(value)['size'],
        },
    ]);
    return makeTrack(
      source: code,
      id: requiredText(row['songId']),
      title: row['songName'],
      artists: artists,
      album: row['album'],
      albumId: row['albumId'],
      cover: CatalogCoverParser.first(
        [row['img1'], row['img'], row['imageUrl']],
        source: code,
      ),
      durationMs: num.tryParse('${row['duration']}') == null
          ? null
          : num.parse('${row['duration']}') * 1000,
      meta: {
        'songId': originalId(row['songId']),
        'copyrightId': requiredText(row['copyrightId']),
        for (final key in ['lrcUrl', 'mrcUrl', 'trcUrl'])
          if (_lyricsReference(row[key]) case final String url) key: url,
      },
      qualitys: qualitys,
      qualities: [
        if (formats.contains('PQ')) AudioQuality.standard,
        if (formats.contains('HQ')) AudioQuality.high,
        if (formats.contains('SQ')) AudioQuality.lossless,
        if (formats.contains('ZQ') || formats.contains('ZQ24'))
          AudioQuality.hires,
      ],
    );
  }

  String? _lyricsReference(Object? value) {
    final uri = imageUri(value);
    return uri?.scheme == 'https' && uri!.host.endsWith('.migu.cn')
        ? uri.toString()
        : null;
  }

  String? _metaUrl(Track track, String key) {
    final meta = track.providerPayload?.musicInfo['meta'];
    final value = meta is Map<String, dynamic> ? meta[key] : null;
    return text(value).isEmpty ? null : text(value);
  }

  @override
  Future<LyricsDocument?> getLyrics(
    Track track, {
    required RequestScope scope,
  }) async {
    requireSource(track.key.sourceCode);
    final url = _metaUrl(track, 'lrcUrl') ?? _metaUrl(track, 'mrcUrl');
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) {
      throw catalogFailure(ErrorCodes.accessRestricted, '咪咕歌词地址不受信任');
    }
    final response = await transport.get(
      uri,
      scope: scope,
      resource: 'lyrics',
      decode: (body) => {'lyrics': body},
      validate: (value) => requiredText(object(value)['lyrics']),
    );
    final root = object(response.value);
    final primary = requiredText(root['lyrics']);
    return CatalogLyrics.document(
      track: track,
      source: code,
      fetchedAt: response.fetchedAt,
      primary: primary,
      translated: _metaUrl(track, 'trcUrl') == null
          ? null
          : await _loadLyricText(_metaUrl(track, 'trcUrl')!, scope),
    );
  }

  Future<String> _loadLyricText(String url, RequestScope scope) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme)) {
      throw catalogFailure(ErrorCodes.accessRestricted, '咪咕歌词地址不受信任');
    }
    final response = await transport.get(
      uri,
      scope: scope,
      resource: 'translatedLyrics',
      decode: (body) => {'lyrics': body},
      validate: (value) => requiredText(object(value)['lyrics']),
    );
    return requiredText(object(response.value)['lyrics']);
  }

  String _commentTime(Object? value) => text(value);

  CommentItem _comment(Map<String, dynamic> row) {
    final user = object(row['user']);
    final likes = int.tryParse(text(object(row['opNumItem'])['thumbNum'])) ?? 0;
    return CommentItem(
      id: requiredText(row['commentId']),
      userName: text(user['nickName']),
      text: text(row['commentInfo']),
      time: _commentTime(row['commentTime']),
      likes: likes,
      replies: [
        for (final raw in array(row['replyComments'] ?? const []))
          () {
            final reply = object(raw);
            final replyUser = object(reply['user']);
            return CommentReply(
              id: requiredText(reply['replyId']),
              userName: text(replyUser['nickName']),
              text: text(reply['replyInfo']),
              time: _commentTime(reply['replyTime']),
              likes:
                  int.tryParse(text(object(reply['opNumItem'])['thumbNum'])) ??
                  0,
            );
          }(),
      ],
    );
  }

  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async {
    requireSource(track.key.sourceCode);
    final response = await transport.get(
      _uri('/MIGUM3.0/user/comment/stack/v1.0', {
        'pageSize': '20',
        'queryType': sort == CommentSort.hot ? '2' : '1',
        'resourceId': track.key.remoteSongId,
        'resourceType': '2',
        if (sort == CommentSort.hot)
          'hotCommentStart': '0'
        else
          'commentId': '',
      }),
      scope: scope,
      resource: 'comments-${sort.name}',
      validate: (value) {
        final root = object(value);
        checkCode(root, '000000');
        final data = object(root['data']);
        final rows = sort == CommentSort.hot
            ? data['hotComments']
            : data['comments'];
        array(rows ?? const []);
      },
    );
    final root = object(response.value);
    final data = object(root['data']);
    final rows = sort == CommentSort.hot
        ? array(data['hotComments'] ?? const [])
        : array(data['comments'] ?? const []);
    final total =
        int.tryParse(
          text(
            sort == CommentSort.hot ? data['cfgHotCount'] : data['commentNums'],
          ),
        ) ??
        0;
    return CatalogComments.document(
      track: track,
      source: code,
      sort: sort,
      fetchedAt: response.fetchedAt,
      items: [for (final raw in rows) _comment(object(raw))],
      total: total,
    );
  }

  // MIGUM2 search and MIGUM3 detail use distinct DTO shapes and time units.
  Track _searchTrack(Map<String, dynamic> row) {
    final albums = array(row['albums'] ?? []);
    final images = array(row['imgItems'] ?? []);
    final album = albums.isEmpty ? <String, dynamic>{} : object(albums.first);
    return mapTrack({
      'songId': row['id'],
      'copyrightId': row['copyrightId'],
      'songName': row['name'],
      'singerList': row['singers'],
      'album': album['name'],
      'albumId': album['id'],
      'img1': CatalogCoverParser.first(
        [for (final image in images) object(image)['img']],
        source: code,
      ),
      'audioFormats': row['newRateFormats'] ?? row['rateFormats'] ?? [],
      'lrcUrl': row['lyricUrl'],
      'mrcUrl': row['mrcurl'],
      'trcUrl': row['trcUrl'],
    });
  }

  Map<String, dynamic> _searchData(Object? value) {
    final root = object(value);
    checkCode(root, '000000');
    final data = object(root['songResultData']);
    count(data['totalCount']);
    return data;
  }

  List<dynamic> _searchRows(Map<String, dynamic> data) {
    final rows = array(data['resultList'] ?? data['result']);
    return [
      for (final row in rows)
        if (row is List) ...row else row,
    ];
  }

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    requireSearch(request);
    // The current MIGUM2 endpoint returns 20 rows even for a smaller pageSize.
    final response = await transport.get(
      Uri.https('app.c.nf.migu.cn', '/MIGUM2.0/v1.0/content/search_all.do', {
        'text': request.query,
        'pageNo': '${request.page}',
        'pageSize': '20',
        'searchSwitch': '{"song":1}',
      }),
      scope: scope,
      resource: 'search',
      validate: (value) =>
          mapItems(_searchRows(_searchData(value)), _searchTrack, (t) => t.key),
    );
    final data = _searchData(response.value);
    final items = mapItems(_searchRows(data), _searchTrack, (t) => t.key);
    final total = count(data['totalCount']);
    return CatalogSearchPage(
      query: request.query,
      source: code,
      tracks: items.items,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: 20,
        total: total,
        providerRawCount: items.rawCount,
        providerPageFingerprint: pageFingerprint(_searchRows(data)),
        hasMore: request.page * 20 < total,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: items.warnings,
    );
  }

  List<dynamic> _recommended(Object? value) {
    final sections = array(object(_data(value))['contents']);
    return [
      for (final section in sections)
        for (final item in array(object(section)['contents'] ?? []))
          if (object(item)['view'] == 'ZJ-SongList-Item') item,
    ];
  }

  Playlist _recommendation(Map<String, dynamic> row) => makePlaylist(
    code,
    id: row['resId'],
    title: row['txt'],
    cover: row['img'],
  );
  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    if (request.category != null) return _categorized(request, scope);
    requireList(request);
    final response = await transport.get(
      _uri('/pc/bmw/page-data/music-index-show/v2.0', {'templateVersion': '1'}),
      scope: scope,
      resource: 'recommendedPlaylists',
      validate: (value) =>
          mapItems(_recommended(value), _recommendation, (p) => p.id),
    );
    final items = mapItems(
      _recommended(response.value),
      _recommendation,
      (p) => p.id,
    );
    final page = request.page;
    return CatalogPage(
      items: items.items
          .skip((page.page - 1) * page.pageSize)
          .take(page.pageSize)
          .toList(),
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: items.items.length,
        hasMore: page.page * page.pageSize < items.items.length,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: items.warnings,
    );
  }

  Future<CatalogPage<Playlist>> _categorized(
    CatalogListRequest request,
    RequestScope scope,
  ) async {
    requireSource(request.source);
    List<Map<String, dynamic>> rows(Object? value) {
      final data = object(_data(value));
      final result = <Map<String, dynamic>>[];
      void collect(List<dynamic> children) {
        for (final raw in children) {
          final row = object(raw);
          if (row['contents'] is List) {
            collect(array(row['contents']));
          } else if (text(row['resType']) == '2021') {
            result.add(row);
          }
        }
      }

      if (data['contents'] is List) {
        collect(array(data['contents']));
      } else {
        final sections = array(data['contentItemList']);
        if (sections.length < 2) schema();
        for (final raw in array(object(sections[1])['itemList'])) {
          final row = object(raw);
          result.add({
            'resId': object(row['logEvent'])['contentId'],
            'txt': row['title'],
            'img': row['imageUrl'],
          });
        }
      }
      return result;
    }

    final response = await transport.get(
      Uri.https(
        'app.c.nf.migu.cn',
        '/pc/v1.0/template/musiclistplaza-listbytag/release',
        {
          'pageNumber': '${request.page.page}',
          'templateVersion': '2',
          'tagId': request.category!,
        },
      ),
      scope: scope,
      resource: 'recommendedPlaylists',
      validate: (value) => mapItems(rows(value), _recommendation, (p) => p.id),
    );
    final raw = rows(response.value);
    final mapped = mapItems(raw, _recommendation, (p) => p.id);
    return CatalogPage(
      items: mapped.items,
      pageInfo: PageInfo(
        page: request.page.page,
        pageSize: request.page.pageSize,
        hasMore:
            raw.isNotEmpty &&
            text(object(_data(response.value))['nextPageUrl']).isNotEmpty,
        providerRawCount: raw.length,
        providerPageFingerprint: pageFingerprint(raw),
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: mapped.warnings,
    );
  }

  Playlist _playlist(Object? value) {
    final row = object(_data(value));
    return makePlaylist(
      code,
      id: row['musicListId'],
      title: row['title'],
      description: row['summary'],
      cover: object(row['imgItem'] ?? <String, dynamic>{})['img'],
    );
  }

  @override
  Future<Playlist> getPlaylist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    requirePlaylist(key);
    if (key.remoteId.startsWith('chart-')) {
      final response = await _chartMenu(scope);
      final rows = _chartRows(response.value);
      final matches = rows
          .where((v) => 'chart-${text(object(v)['rankId'])}' == key.remoteId)
          .toList();
      if (matches.isEmpty) {
        throw catalogFailure(ErrorCodes.trackNotFound, '未找到该榜单');
      }
      return _chart(object(matches.first));
    }
    final response = await transport.get(
      _playlistInfoUri(key.remoteId),
      scope: scope,
      resource: 'playlist',
      validate: (v) {
        if (_playlist(v).id != key.remoteId) schema();
      },
    );
    return _playlist(response.value);
  }

  @override
  Future<CatalogPage<Track>> getPlaylistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    requirePlaylist(key);
    if (key.remoteId.startsWith('chart-')) {
      return _chartTracks(key, page, scope);
    }
    final response = await transport.get(
      _playlistTracksUri(key.remoteId, page),
      scope: scope,
      resource: 'playlistTracks',
      validate: (v) {
        final data = object(_data(v));
        count(data['totalCount']);
        mapItems(array(data['songList']), mapTrack, (t) => t.key);
      },
    );
    final data = object(_data(response.value));
    final items = mapItems(array(data['songList']), mapTrack, (t) => t.key);
    final total = count(data['totalCount']);
    final pageSize = page.pageSize > _playlistPageSizeLimit
        ? _playlistPageSizeLimit
        : page.pageSize;
    return CatalogPage(
      items: items.items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: pageSize,
        total: total,
        providerRawCount: items.rawCount,
        providerPageFingerprint: pageFingerprint(array(data['songList'])),
        hasMore: page.page * pageSize < total,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: items.warnings,
    );
  }

  List<dynamic> _chartRows(Object? value) {
    final result = <String, Map<String, dynamic>>{};
    void walk(Object? node) {
      if (node is List) {
        for (final child in node) {
          walk(child);
        }
      } else if (node is Map<String, dynamic>) {
        if (text(node['rankId']).isNotEmpty &&
            text(node['rankName']).isNotEmpty) {
          result[text(node['rankId'])] = node;
        }
        for (final child in node.values) {
          if (child is List || child is Map<String, dynamic>) walk(child);
        }
      }
    }

    walk(_data(value));
    if (result.isEmpty) schema();
    return result.values.toList();
  }

  Playlist _chart(Map<String, dynamic> row) => makePlaylist(
    code,
    id: 'chart-${requiredText(row['rankId'])}',
    title: row['rankName'],
    cover: CatalogCoverParser.first([row['img'], row['imageUrl']], source: code),
  );

  Future<CatalogDocument> _chartMenu(RequestScope scope) => transport.get(
    Uri.https('app.c.nf.migu.cn', '/pc/bmw/rank/rank-index/v1.0'),
    scope: scope,
    resource: 'charts',
    validate: (v) => mapItems(_chartRows(v), _chart, (p) => p.id),
  );

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    requireList(request);
    final response = await _chartMenu(scope);
    return sliceCatalog(
      response,
      _chartRows(response.value),
      request.page,
      _chart,
      (p) => p.id,
    );
  }

  List<dynamic> _chartSongs(Object? value) {
    final root = object(value);
    checkCode(root, '000000');
    final info = object(root['columnInfo']);
    final rows = array(info['contents']);
    if (info['contentsCount'] != null &&
        rows.length != count(info['contentsCount'])) {
      throw catalogFailure(
        ErrorCodes.paginationStalled, '咪咕榜单返回不完整，请重试');
    }
    return rows;
  }

  Track _chartTrack(Map<String, dynamic> entry) {
    final row = object(entry['objectInfo']);
    final images = array(row['albumImgs'] ?? []);
    final duration = RegExp(r'^(\d+):([0-5]\d)$')
        .firstMatch(text(row['length']));
    return mapTrack({
      'songId': row['songId'],
      'copyrightId': row['copyrightId'],
      'songName': row['songName'],
      'album': row['album'],
      'albumId': row['albumId'],
      'singerList': row['artists'],
      'audioFormats': [
        for (final q in array(row['newRateFormats'] ?? []))
          {
            'formatType': object(q)['formatType'],
            'size': object(q)['size'] ?? object(q)['androidSize'],
          },
      ],
      'duration': duration == null
          ? null
          : int.parse(duration[1]!) * 60 + int.parse(duration[2]!),
      'img1': images.isEmpty ? null : object(images.first)['img'],
      for (final key in ['lrcUrl', 'mrcUrl', 'trcUrl']) key: row[key],
    });
  }

  Future<CatalogPage<Track>> _chartTracks(
    CatalogEntityKey key,
    PageRequest page,
    RequestScope scope,
  ) async {
    final response = await transport.get(
      Uri.https(
        'app.c.nf.migu.cn',
        '/MIGUM2.0/v1.0/content/querycontentbyId.do',
        {'columnId': chartId(key.remoteId), 'needAll': '1'},
      ),
      scope: scope,
      resource: 'chartTracks',
      validate: (v) => mapItems(_chartSongs(v), _chartTrack, (t) => t.key),
    );
    return sliceCatalog(
      response,
      _chartSongs(response.value),
      page,
      _chartTrack,
      (t) => t.key,
    );
  }

  @override
  Future<Track> getTrack(SongKey key, {required RequestScope scope}) async {
    requireSource(key.sourceCode);
    Track parse(Object? value) {
      final rows = array(_data(value));
      if (rows.isEmpty) {
        throw catalogFailure(ErrorCodes.trackNotFound, '未找到该歌曲');
      }
      if (rows.length != 1) schema();
      final track = mapTrack(object(rows.single));
      if (track.key != key) schema();
      return track;
    }

    final response = await transport.get(
      _uri('/MIGUM3.0/resource/song/by-songids/v2.0', {
        'songId': key.remoteSongId,
      }),
      scope: scope,
      resource: 'trackDetails',
      validate: parse,
    );
    return parse(response.value);
  }
}
