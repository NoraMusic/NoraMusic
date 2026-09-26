import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_chart.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_strategy.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

final class KugouCatalogAdapter extends CatalogStrategy {
  KugouCatalogAdapter(this.transport);
  final CatalogTransport transport;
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
    'songsearch.kugou.com',
    'm.kugou.com',
    'www.kugou.com',
    'mobilecdnbj.kugou.com',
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
      cover: playlist
          ? object(row['trans_param'] ?? <String, dynamic>{})['union_cover']
          : row['Image'] ??
                row['imgurl'] ??
                row['image'] ??
                object(
                  row['trans_param'] ?? <String, dynamic>{},
                )['union_cover'],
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

  Object? _decodePlaylist(String html) => {
    'info': assignedJson(html, 'specialInfo'),
    'songs': assignedJson(html, 'data'),
  };
  Playlist _playlistInfo(Object? value) {
    final row = object(object(value)['info']);
    return makePlaylist(
      code,
      id: row['id'],
      title: row['name'],
      cover: row['image'],
      description: row['intro'],
    );
  }

  Future<CatalogDocument> _playlist(CatalogEntityKey key, RequestScope scope) {
    requirePlaylist(key);
    if (!RegExp(r'^\d+$').hasMatch(key.remoteId)) {
      throw const FormatException('Invalid playlist ID');
    }
    return transport.get(
      Uri.https('www.kugou.com', '/yy/special/single/${key.remoteId}.html'),
      scope: scope,
      resource: 'public-playlist-html',
      decode: _decodePlaylist,
      validate: (value) {
        if (_playlistInfo(value).id != key.remoteId) schema();
        mapItems(
          array(object(value)['songs']),
          (r) => mapTrack(r, playlist: true),
          (t) => t.key,
        );
      },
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
    return _playlistInfo((await _playlist(key, scope)).value);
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
    final response = await _playlist(key, scope);
    final rows = array(object(response.value)['songs']);
    final selected = rows
        .skip((page.page - 1) * page.pageSize)
        .take(page.pageSize)
        .toList();
    final items = mapItems(
      selected,
      (r) => mapTrack(r, playlist: true),
      (t) => t.key,
    );
    // The website exposes a public subset, not necessarily every track.
    return CatalogPage(
      items: items.items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: rows.length,
        providerRawCount: selected.length,
        providerPageFingerprint: pageFingerprint(selected),
        hasMore: page.page * page.pageSize < rows.length,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: [
        ...items.warnings,
        catalogFailure(
          ErrorCodes.accessRestricted,
          '酷狗仅展示公开网页提供的曲目，可能不是完整歌单',
        ).error,
      ],
    );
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
    cover: row['imgurl'] ?? row['image'] ?? row['pic'],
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

  Track _rankTrack(Map<String, dynamic> row) => mapTrack({
    'FileHash': row['hash'],
    'SongName': row['songname'],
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
      for (final a in array(row['authors']))
        {'name': object(a)['author_name'], 'id': object(a)['author_id']},
    ],
  });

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
