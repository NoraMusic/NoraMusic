import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_mapper.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

/// Discovery-only endpoints stay outside page widgets and share catalog budgets.
final class KwDiscoveryCatalog {
  KwDiscoveryCatalog(this.transport, this.mapper);
  final CatalogTransport transport;
  final KwCatalogJsonMapper mapper;

  static const _chartDefinitions = [
    {'id': '93', 'name': '飙升榜'},
    {'id': '16', 'name': '热歌榜'},
    {'id': '145', 'name': '会员榜'},
    {'id': '158', 'name': '抖音榜'},
    {'id': '187', 'name': '趋势榜'},
    {'id': '26', 'name': '怀旧榜'},
    {'id': '104', 'name': '华语榜'},
    {'id': '182', 'name': '粤语榜'},
    {'id': '22', 'name': '欧美榜'},
    {'id': '184', 'name': '韩语榜'},
    {'id': '183', 'name': '日语榜'},
  ];

  Object? _data(Object? value) {
    final root = object(value);
    if (root['success'] == false) {
      throw catalogFailure(ErrorCodes.accessRestricted, '酷我限制了此目录请求');
    }
    checkCode(root, 200);
    return root['data'];
  }

  List<Map<String, dynamic>> _tags(Object? value) {
    if (value is List) {
      return [for (final item in value) ..._tags(item)];
    }
    final row = object(value);
    return [
      if (text(row['id']).isNotEmpty && text(row['name']).isNotEmpty) row,
      for (final key in ['data', 'list', 'child'])
        if (row[key] is List || row[key] is Map<String, dynamic>)
          ..._tags(row[key]),
    ];
  }

  Future<CatalogPage<Playlist>> recommended(
    CatalogListRequest request,
    RequestScope scope,
  ) async {
    final tags = await transport.get(
      Uri.https('wapi.kuwo.cn', '/api/pc/classify/playlist/getTagList'),
      scope: scope,
      resource: 'playlistCategories',
      validate: (v) => _tags(_data(v)),
    );
    final matches = _tags(_data(tags.value))
        .where((tag) => text(tag['name']) == request.category)
        .toList();
    if (matches.isEmpty) {
      throw catalogFailure(ErrorCodes.catalogUnsupported, '酷我暂无此歌单分类');
    }
    final tag = matches.first;
    KwPageMapping<Playlist> parse(Object? v) => mapper.mapRecommendedPlaylists(
      KwCatalogResponse(statusCode: 200, body: v),
    );
    final response = await transport.get(
      Uri.https('wapi.kuwo.cn', '/api/pc/classify/playlist/getTagPlayList', {
        'id': requiredText(tag['id']),
        'pn': '${request.page.page}',
        'rn': '${request.page.pageSize}',
        'order': request.sort == CatalogSort.newItems ? 'new' : 'hot',
      }),
      scope: scope,
      resource: 'recommendedPlaylists',
      validate: parse,
    );
    final mapped = parse(response.value);
    final total = mapped.total!;
    return CatalogPage(
      items: mapped.items,
      pageInfo: PageInfo(
        page: request.page.page,
        pageSize: request.page.pageSize,
        total: total,
        hasMore: request.page.page * request.page.pageSize < total,
        providerRawCount: mapped.providerRawCount,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: mapped.warnings,
    );
  }

  Playlist _chart(Map<String, dynamic> row) => makePlaylist(
    SourceCode.kw,
    id: 'chart-${requiredText(row['sourceid'])}',
    title: row['name'],
    cover: row['pic'] ?? row['pic70'] ?? row['img'] ?? row['image'],
    description: row['intro'] ?? row['desc'],
  );

  List<Map<String, dynamic>> _staticChartRows() => [
    for (final item in _chartDefinitions)
      <String, dynamic>{'sourceid': item['id'], 'name': item['name']},
  ];

  List<dynamic> _chartRows(Object? value) {
    final root = object(value);
    if (root['success'] == false) {
      throw catalogFailure(ErrorCodes.accessRestricted, '酷我限制了榜单请求');
    }
    final rows = <dynamic>[];
    void collect(List<dynamic> children) {
      for (final item in children) {
        final row = object(item);
        final descendants = row['child'];
        if (descendants is List && descendants.isNotEmpty) {
          collect(descendants);
        } else if (text(row['source']) == '1' || text(row['source']) == '2') {
          requiredText(row['sourceid']);
          rows.add(row);
        }
      }
    }

    collect(array(root['child']));
    if (rows.isEmpty) schema();
    return rows;
  }

  Future<CatalogDocument> _menu(RequestScope scope) => transport.get(
    Uri.http('qukudata.kuwo.cn', '/q.k', {
      'op': 'query',
      'cont': 'tree',
      'node': '2',
      'pn': '0',
      'rn': '1000',
      'fmt': 'json',
      'level': '2',
    }),
    scope: scope,
    resource: 'charts',
    decode: decodeKwObject,
    validate: (v) => mapItems(_chartRows(v), _chart, (p) => p.id),
  );

  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request,
    RequestScope scope,
  ) async {
    List<Map<String, dynamic>> rows;
    DateTime fetchedAt;
    var stale = false;
    try {
      final response = await _menu(scope);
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

  Future<Playlist> chart(String id, RequestScope scope) async {
    List<Map<String, dynamic>> rows;
    try {
      final response = await _menu(scope);
      rows = [for (final row in _chartRows(response.value)) object(row)];
    } on CatalogException catch (error) {
      if (error.error.code == 'Cancelled') rethrow;
      rows = _staticChartRows();
    }
    final mapped = mapItems(rows, _chart, (p) => p.id);
    for (final playlist in mapped.items) {
      if (playlist.id == id) return playlist;
    }
    throw catalogFailure(ErrorCodes.trackNotFound, '未找到该榜单');
  }

  Future<CatalogPage<Track>> chartTracks(
    String id,
    PageRequest page,
    RequestScope scope,
  ) async {
    final rawId = id.substring('chart-'.length);
    if (!RegExp(r'^\d+$').hasMatch(rawId)) schema();
    KwPageMapping<Track> parse(Object? value) {
      final data = object(value);
      if (data['success'] == false) {
        throw catalogFailure(ErrorCodes.accessRestricted, '酷我限制了榜单曲目请求');
      }
      final payload = data['data'] is Map<String, dynamic>
          ? object(data['data'])
          : <String, dynamic>{};
      final rows =
          data['musiclist'] ??
          data['musicList'] ??
          payload['musiclist'] ??
          payload['musicList'];
      return mapper.mapPlaylistTracks(
        KwCatalogResponse(
          statusCode: 200,
          body: {
            'result': 'ok',
            'total':
                data['num'] ??
                data['total'] ??
                payload['num'] ??
                payload['total'],
            'musiclist': rows,
          },
        ),
      );
    }

    final response = await transport.get(
      Uri.http('kbangserver.kuwo.cn', '/ksong.s', {
        'id': rawId,
        'from': 'pc',
        'fmt': 'json',
        'type': 'bang',
        'data': 'content',
        'show_copyright_off': '0',
        'pcmp4': '1',
        'isbang': '1',
        'pn': '${page.page - 1}',
        'rn': '${page.pageSize}',
      }),
      scope: scope,
      resource: 'chartTracks',
      decode: decodeKwObject,
      validate: parse,
    );
    final mapped = parse(response.value);
    return CatalogPage(
      items: mapped.items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: mapped.total,
        hasMore: page.page * page.pageSize < mapped.total!,
        providerRawCount: mapped.providerRawCount,
        providerPageFingerprint: pageFingerprint(
          array(
            object(response.value)['musiclist'] ??
                object(response.value)['musicList'] ??
                (object(response.value)['data'] is Map<String, dynamic>
                    ? object(object(response.value)['data'])['musiclist'] ??
                          object(object(response.value)['data'])['musicList']
                    : null),
          ),
        ),
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: mapped.warnings,
    );
  }

  Future<CoverResource> songCover(String id, RequestScope scope) async {
    if (!RegExp(r'^\d+$').hasMatch(id)) schema();
    final response = await transport.get(
      Uri.http('artistpicserver.kuwo.cn', '/pic.web', {
        'corp': 'kuwo',
        'type': 'rid_pic',
        'pictype': '500',
        'size': '500',
        'rid': id,
      }),
      scope: scope,
      resource: 'trackCover',
      decode: (body) => body.trim(),
      validate: (value) {
        if (imageUri(value) == null) schema();
      },
    );
    final expiresAt = response.expiresAt;
    final cacheKey = response.cacheKey;
    if (expiresAt == null || cacheKey == null) schema();
    return CoverResource(
      sourceCode: SourceCode.kw,
      remoteId: id,
      uri: imageUri(response.value)!,
      fetchedAt: response.fetchedAt,
      expiresAt: expiresAt,
      etag: response.etag,
      cacheKey: cacheKey,
    );
  }
}
