import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:noramusic/data/catalog/adapters/kg/kugou_playlist_catalog.dart';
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

final class KugouCatalogAdapter extends CatalogStrategy {
  KugouCatalogAdapter(this.transport, {CatalogTransport? playlistTransport})
      : _playlistTransport = playlistTransport ?? transport;
  final CatalogTransport transport;
  final CatalogTransport _playlistTransport;
  late final _playlists = KugouPlaylistCatalog(_playlistTransport, _rankTrack);
  static const playlistHeaders = KugouPlaylistCatalog.headers;
  Map<String, dynamic> _categoryRoot(Object? value) {
    final root = object(value);
    checkCode({'code': root['status']}, 1);
    return root;
  }

  Uri _categoryUri(Map<String, String> query) =>
      Uri.http('www2.kugou.kugou.com', '/yueku/v9/special/getSpecial', query);

  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) async {
    List<PlaylistCategory> parse(Object? value) {
      final data = object(_categoryRoot(value)['data']);
      final groups = object(data['tagids']);
      final rawHot = data['hotTag'];
      final hot =
          rawHot is Map<String, dynamic> && text(rawHot['status']) == '1'
          ? object(rawHot['data']).values
                .map((raw) => requiredText(object(raw)['special_id']))
                .toSet()
          : <String>{};
      return [
        for (final group in groups.entries)
          for (final raw in array(object(group.value)['data']))
            PlaylistCategory(
              id: requiredText(object(raw)['id']),
              name: requiredText(object(raw)['name']),
              group: group.key,
              hot: hot.contains(text(object(raw)['id'])),
            ),
      ];
    }

    final response = await transport.get(
      _categoryUri({'is_smarty': '1'}),
      scope: scope,
      resource: 'playlistCategories',
      validate: parse,
    );
    return parse(response.value);
  }

  static const _chartDefinitions = [
    {'id': '8888', 'name': 'TOP500'},
    {'id': '23784', 'name': '网络榜'},
    {'id': '6666', 'name': '飙升榜'},
    {'id': '21101', 'name': '分享榜'},
    {'id': '33164', 'name': '纯音乐榜'},
    {'id': '33161', 'name': '古风榜'},
    {'id': '33165', 'name': '粤语榜'},
    {'id': '33166', 'name': '欧美榜'},
    {'id': '33160', 'name': '电音榜'},
    {'id': '24971', 'name': 'DJ热歌榜'},
    {'id': '31308', 'name': '华语新歌榜'},
  ];
  static const hosts = {
    'lyrics.kugou.com',
    'm.comment.service.kugou.com',
    'songsearch.kugou.com',
    'm.kugou.com',
    'www.kugou.com',
    'www2.kugou.kugou.com',
    'mobilecdnbj.kugou.com',
    'mobiles.kugou.com',
    't.kugou.com',
  };
  @override
  SourceCode get code => SourceCode('kg');
  @override
  CatalogCapabilities get capabilities => CatalogCapabilities(
    sourceCode: code,
    searchTypes: {SearchType.track},
    recommendedPlaylists: true,
    playlistTracks: true,
    charts: true,
    lyrics: true,
    comments: true,
  );
  @override
  PlatformPageRules pageRulesFor(CatalogOperation operation) {
    if (operation == CatalogOperation.recommendedPlaylists) {
      return PlatformPageRules(
        firstPage: 1,
        pageSizeMode: PlatformPageSizeMode.fixed,
        fixedPageSize: 30,
        maxPageSize: 30,
        hasMoreRule: PlatformHasMoreRule.total,
      );
    }
    return super.pageRulesFor(operation);
  }

  String _hash(Object? value) {
    final hash = requiredText(value).toUpperCase();
    if (!RegExp(r'^[A-F0-9]{32}$').hasMatch(hash)) schema();
    return hash;
  }

  Track mapTrack(Map<String, dynamic> row, {bool playlist = false}) {
    final id = _hash(row[playlist ? 'hash' : 'FileHash']);
    final singers = playlist ? array(row['authors']) : array(row['Singers']);
    final artists = singers.map((v) {
      final a = object(v);
      return ArtistRef(
        name: requiredText(a[playlist ? 'author_name' : 'name']),
        sourceCode: code,
        remoteId: optionalId(a[playlist ? 'author_id' : 'id']),
      );
    }).toList();
    final duration = num.tryParse('${row[playlist ? 'duration' : 'Duration']}');
    return makeTrack(
      source: code,
      id: id,
      title: row[playlist ? 'songname' : 'SongName'],
      artists: artists,
      album: row[playlist ? 'album_name' : 'AlbumName'],
      albumId: row[playlist ? 'album_id' : 'AlbumID'],
      cover: CatalogCoverParser.first([
        if (playlist)
          object(row['trans_param'] ?? <String, dynamic>{})['union_cover'],
        row['Image'],
        row['imgurl'],
        row['image'],
        if (!playlist)
          object(row['trans_param'] ?? <String, dynamic>{})['union_cover'],
      ], source: code),
      durationMs: duration == null ? null : duration * (playlist ? 1 : 1000),
      meta: {'hash': id},
      qualitys: qualityMetadata([
        {
          'type': '128k',
          'hash': id,
          'size': row[playlist ? 'filesize' : 'FileSize'],
        },
        if (text(row[playlist ? 'hash_320' : 'HQFileHash']).isNotEmpty)
          {
            'type': '320k',
            'hash': _hash(row[playlist ? 'hash_320' : 'HQFileHash']),
            'size': row[playlist ? 'filesize_320' : 'HQFileSize'],
          },
        if (text(row[playlist ? 'hash_flac' : 'SQFileHash']).isNotEmpty)
          {
            'type': 'flac',
            'hash': _hash(row[playlist ? 'hash_flac' : 'SQFileHash']),
            'size': row[playlist ? 'filesize_flac' : 'SQFileSize'],
          },
      ]),
      qualities: [
        AudioQuality.standard,
        if (text(row[playlist ? 'hash_320' : 'HQFileHash']).isNotEmpty)
          AudioQuality.high,
        if (text(row[playlist ? 'hash_flac' : 'SQFileHash']).isNotEmpty)
          AudioQuality.lossless,
      ],
    );
  }

  List<dynamic> _searchRows(Map<String, dynamic> data) => [
    for (final row in array(data['lists'])) ...[
      row,
      ...array(object(row)['Grp'] ?? []),
    ],
  ];

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    requireSearch(request);
    Map<String, dynamic> parse(Object? value) {
      final root = object(value);
      if (root['status'] != 1) {
        throw catalogFailure(ErrorCodes.accessRestricted, '酷狗拒绝了此搜索请求');
      }
      if (count(root['error_code']) != 0) schema();
      final data = object(root['data']);
      count(data['total']);
      if (count(data['page']) != request.page) {
        throw catalogFailure(ErrorCodes.paginationStalled, '酷狗搜索页码未推进');
      }
      mapItems(_searchRows(data), mapTrack, (t) => t.key);
      return data;
    }

    final response = await transport.get(
      Uri.https('songsearch.kugou.com', '/song_search_v2', {
        'keyword': request.query,
        'page': '${request.page}',
        'pagesize': '${request.pageSize}',
        'platform': 'WebFilter',
        'format': 'json',
      }),
      scope: scope,
      resource: 'search',
      validate: parse,
    );
    final data = parse(response.value);
    final items = mapItems(_searchRows(data), mapTrack, (t) => t.key);
    final total = count(data['total']);
    return CatalogSearchPage(
      query: request.query,
      source: code,
      tracks: items.items,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: request.pageSize,
        total: total,
        providerRawCount: array(data['lists']).length,
        providerPageFingerprint: pageFingerprint(array(data['lists'])),
        hasMore: request.page * request.pageSize < total,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: items.warnings,
    );
  }

  Playlist _recommendation(Map<String, dynamic> row) => makePlaylist(
    code,
    id: row['specialid'],
    title: row['specialname'],
    cover: row['imgurl'],
  );
  Map<String, dynamic> _recommendations(Object? value) =>
      object(object(object(value)['plist'])['list']);
  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    if (request.category != null) return _categorized(request, scope);
    requireList(request);
    final response = await transport.get(
      Uri.https('m.kugou.com', '/plist/index&json=true', {
        'page': '${request.page.page}',
      }),
      scope: scope,
      resource: 'recommendedPlaylists',
      validate: (v) {
        final data = _recommendations(v);
        count(data['total']);
        mapItems(array(data['info']), _recommendation, (p) => p.id);
      },
    );
    final data = _recommendations(response.value);
    final items = mapItems(array(data['info']), _recommendation, (p) => p.id);
    final total = count(data['total']);
    return CatalogPage(
      items: items.items,
      pageInfo: PageInfo(
        page: request.page.page,
        pageSize: 30,
        total: total,
        providerRawCount: items.rawCount,
        providerPageFingerprint: pageFingerprint(array(data['info'])),
        hasMore: request.page.page * 30 < total,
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
    final page = request.page;
    final category = request.category!;
    final info = await transport.get(
      _categoryUri({'is_smarty': '1', 'cdn': 'cdn', 't': '5', 'c': category}),
      scope: scope,
      resource: 'playlistCategoryInfo',
      validate: (value) {
        final params = object(object(_categoryRoot(value)['data'])['params']);
        count(params['total']);
        if (count(params['pagesize']) < 1) schema();
      },
    );
    final params = object(object(_categoryRoot(info.value)['data'])['params']);
    final pageSize = count(params['pagesize']);
    final total = count(params['total']);
    List<dynamic> rows(Object? value) =>
        array(_categoryRoot(value)['special_db']);
    Playlist parse(Map<String, dynamic> row) => makePlaylist(
      code,
      id: row['specialid'],
      title: row['specialname'],
      cover: CatalogCoverParser.first([row['img'], row['imgurl']], source: code),
      description: row['intro'],
    );
    final response = await transport.get(
      _categoryUri({
        'is_ajax': '1',
        'cdn': 'cdn',
        't': '5',
        'c': category,
        'p': '${page.page}',
      }),
      scope: scope,
      resource: 'recommendedPlaylists',
      validate: (value) => mapItems(rows(value), parse, (p) => p.id),
    );
    final mapped = mapItems(rows(response.value), parse, (p) => p.id);
    return CatalogPage(
      items: mapped.items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: pageSize,
        total: total,
        hasMore: page.page * pageSize < total,
        providerRawCount: mapped.rawCount,
        providerPageFingerprint: pageFingerprint(rows(response.value)),
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: mapped.warnings,
    );
  }

  @override
  Future<Playlist> getPlaylist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    requirePlaylist(key);
    if (key.remoteId.startsWith('chart-')) {
      List<Map<String, dynamic>> rows;
      try {
        final response = await _chartMenu(scope);
        rows = [for (final row in _chartRows(response.value)) object(row)];
      } on CatalogException catch (error) {
        if (error.error.code == 'Cancelled') rethrow;
        rows = _staticChartRows();
      }
      final matches = rows
          .where((v) => 'chart-${v['rankid']}' == key.remoteId)
          .toList();
      if (matches.isEmpty) {
        throw catalogFailure(ErrorCodes.trackNotFound, '未找到该榜单');
      }
      return _chart(object(matches.first));
    }
    return _playlists.playlist(key.remoteId, scope);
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
    return _playlists.tracks(key.remoteId, page, scope);
  }

  Map<String, dynamic> _rankData(Object? value) {
    final root = object(value);
    if (text(root['errcode']) != '0') {
      throw catalogFailure(ErrorCodes.catalogUnavailable, '酷狗榜单暂不可用');
    }
    return object(root['data']);
  }

  Playlist _chart(Map<String, dynamic> row) => makePlaylist(
    code,
    id: 'chart-${requiredText(row['rankid'])}',
    title: row['rankname'],
    cover: CatalogCoverParser.first(
      [row['imgurl'], row['image'], row['pic']],
      source: code,
    ),
    description: row['intro'],
  );

  List<Map<String, dynamic>> _staticChartRows() => [
    for (final item in _chartDefinitions)
      <String, dynamic>{'rankid': item['id'], 'rankname': item['name']},
  ];

  List<dynamic> _chartRows(Object? value) =>
      array(_rankData(value)['info'])
          .where((v) => text(object(v)['isvol']) == '1')
          .toList();

  Future<CatalogDocument> _chartMenu(RequestScope scope) => transport.get(
    Uri.http('mobilecdnbj.kugou.com', '/api/v5/rank/list', {
      'version': '9108',
      'plat': '0',
      'showtype': '2',
      'parentid': '0',
      'apiver': '6',
      'area_code': '1',
      'withsong': '1',
    }),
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
    List<Map<String, dynamic>> rows;
    DateTime fetchedAt;
    var stale = false;
    try {
      final response = await _chartMenu(scope);
      rows = [for (final row in _chartRows(response.value)) object(row)];
      fetchedAt = response.fetchedAt;
      stale = response.stale;
    } on CatalogException catch (error) {
      if (error.error.code == 'Cancelled') rethrow;
      rows = _staticChartRows();
      fetchedAt = DateTime.now().toUtc();
    }
    final mapped = mapItems(rows, _chart, (p) => p.id);
    final page = request.page;
    return CatalogPage(
      items: mapped.items
          .skip((page.page - 1) * page.pageSize)
          .take(page.pageSize)
          .toList(),
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: mapped.items.length,
        hasMore: page.page * page.pageSize < mapped.items.length,
      ),
      fetchedAt: fetchedAt,
      stale: stale,
      warnings: mapped.warnings,
    );
  }

  Track _rankTrack(Map<String, dynamic> row) {
    final filename = text(row['filename']);
    final separator = filename.indexOf(' - ');
    final authors = array(row['authors'] ?? []);
    final title = text(row['songname']).isNotEmpty
        ? row['songname']
        : separator < 0 ? filename : filename.substring(separator + 3);
    final singer = text(row['singername']).isNotEmpty
        ? text(row['singername'])
        : separator < 0 ? '' : filename.substring(0, separator);
    return mapTrack({
    'FileHash': row['hash'],
    'SongName': title,
    'Duration': row['duration'],
    'AlbumID': row['album_id'],
    'AlbumName': row['remark'],
    'FileSize': row['filesize'],
    'HQFileHash': row['320hash'],
    'HQFileSize': row['320filesize'],
    'SQFileHash': row['sqhash'],
    'SQFileSize': row['sqfilesize'],
    'Image': row['imgurl'] ?? row['image'] ?? row['pic'],
    'trans_param': row['trans_param'],
    'Singers': [
      for (final a in authors)
        {'name': object(a)['author_name'], 'id': object(a)['author_id']},
      if (authors.isEmpty && singer.isNotEmpty) {'name': singer},
    ],
  });
  }

  String _hashFrom(Track track) {
    final payload = track.providerPayload?.musicInfo['meta'];
    final value = payload is Map<String, dynamic> ? payload['hash'] : null;
    final hash = text(value).isEmpty ? track.key.remoteSongId : text(value);
    final normalized = hash.toUpperCase();
    if (!RegExp(r'^[A-F0-9]{32}$').hasMatch(normalized)) schema();
    return normalized;
  }

  @override
  Future<LyricsDocument?> getLyrics(
    Track track, {
    required RequestScope scope,
  }) async {
    requireSource(track.key.sourceCode);
    final hash = _hashFrom(track);
    final search = await transport.get(
      Uri.https('lyrics.kugou.com', '/search', {
        'ver': '1',
        'man': 'yes',
        'client': 'pc',
        'keyword':
            '${track.title} ${track.artists.map((a) => a.name).join(' ')}',
        'hash': hash,
        'timelength': '${track.duration?.inMilliseconds ?? 0}',
        'lrctxt': '1',
      }),
      scope: scope,
      resource: 'lyricsSearch',
      validate: (value) {
        final root = object(value);
        if (text(root['errcode']) != '200') schema();
        array(root['candidates']);
      },
    );
    final candidates = array(object(search.value)['candidates']);
    if (candidates.isEmpty) return null;
    final candidate = object(candidates.first);
    final id = requiredText(candidate['id']);
    final accessKey = requiredText(candidate['accesskey']);
    final download = await transport.get(
      Uri.https('lyrics.kugou.com', '/download', {
        'ver': '1',
        'client': 'pc',
        'id': id,
        'accesskey': accessKey,
        // LRC is plain base64 text and avoids requiring a native KRC decoder.
        'fmt': 'lrc',
        'charset': 'utf8',
      }),
      scope: scope,
      resource: 'lyrics',
      validate: (value) {
        final root = object(value);
        if (text(root['error_code']) != '0') schema();
        requiredText(root['content']);
      },
    );
    final encoded = requiredText(object(download.value)['content']);
    final lyric = utf8.decode(base64Decode(encoded), allowMalformed: true);
    return CatalogLyrics.document(
      track: track,
      source: code,
      fetchedAt: download.fetchedAt,
      primary: lyric,
    );
  }

  String _commentSignature(Map<String, String> params) {
    final raw = params.entries.map((e) => '${e.key}=${e.value}').join('&');
    final sorted = raw.split('&')..sort();
    final value =
        'OIlwieks28dk2k092lksi2UIkp${sorted.join()}OIlwieks28dk2k092lksi2UIkp';
    return md5.convert(utf8.encode(value)).toString();
  }

  List<CommentItem> _comments(Object? value) {
    final rows = array(object(value)['list']);
    return [
      for (final raw in rows)
        () {
          final row = object(raw);
          final nested = text(row['pcontent']);
          final reply = nested.isEmpty
              ? const <CommentReply>[]
              : [
                  CommentReply(
                    id: requiredText(row['id']),
                    userName: text(row['user_name']),
                    text: nested,
                    time: text(row['addtime']),
                    likes: count(object(row['like'])['likenum']),
                  ),
                ];
          return CommentItem(
            id: requiredText(row['id']),
            userName: nested.isEmpty
                ? text(row['user_name'])
                : text(row['puser']),
            text: nested.isEmpty ? text(row['content']) : nested,
            time: text(row['addtime']),
            likes: count(object(row['like'])['likenum']),
            replies: reply,
          );
        }(),
    ];
  }

  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async {
    requireSource(track.key.sourceCode);
    final hash = _hashFrom(track);
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final params = <String, String>{
      'dfid': '0',
      'mid': '16249512204336365674023395779019',
      'clienttime': timestamp,
      'uuid': '0',
      'extdata': hash,
      'appid': '1005',
      'code': 'fc4be23b4e972707f36b8a828a93ba8a',
      'schash': hash,
      'clientver': '11409',
      'p': '1',
      'clienttoken': '',
      'pagesize': '20',
      'ver': '10',
      'kugouid': '0',
    };
    final endpoint = sort == CommentSort.hot ? 'topliked' : 'newest';
    final response = await transport.get(
      Uri.http('m.comment.service.kugou.com', '/r/v1/rank/$endpoint', {
        ...params,
        'signature': _commentSignature(params),
      }),
      scope: scope,
      resource: 'comments-${sort.name}',
      validate: (value) {
        final root = object(value);
        if (text(root['err_code']) != '0') schema();
        count(root['count']);
        array(root['list']);
      },
    );
    final root = object(response.value);
    final items = _comments(root);
    return CatalogComments.document(
      track: track,
      source: code,
      sort: sort,
      fetchedAt: response.fetchedAt,
      items: items,
      total: count(root['count']),
    );
  }

  Future<CatalogPage<Track>> _chartTracks(
    CatalogEntityKey key,
    PageRequest page,
    RequestScope scope,
  ) async {
    final response = await transport.get(
      Uri.http('mobilecdnbj.kugou.com', '/api/v3/rank/song', {
        'version': '9108',
        'ranktype': '1',
        'plat': '0',
        'area_code': '1',
        'page': '${page.page}',
        'pagesize': '${page.pageSize}',
        'rankid': chartId(key.remoteId),
        'with_res_tag': '0',
        'show_portrait_mv': '1',
      }),
      scope: scope,
      resource: 'chartTracks',
      validate: (v) {
        final data = _rankData(v);
        count(data['total']);
        mapItems(array(data['info']), _rankTrack, (t) => t.key);
      },
    );
    final data = _rankData(response.value);
    final rows = array(data['info']);
    final mapped = mapItems(rows, _rankTrack, (t) => t.key);
    return CatalogPage(
      items: mapped.items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: count(data['total']),
        hasMore: page.page * page.pageSize < count(data['total']),
        providerRawCount: rows.length,
        providerPageFingerprint: pageFingerprint(rows),
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: mapped.warnings,
    );
  }

  @override
  Future<Track> getTrack(SongKey key, {required RequestScope scope}) async {
    requireSource(key.sourceCode);
    return unsupported();
  }
}
