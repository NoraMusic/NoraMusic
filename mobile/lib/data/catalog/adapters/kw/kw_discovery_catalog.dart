import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_mapper.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/playlist_category.dart';

/// 酷我发现类目录（分类、榜单、专题、封面）：这些端点不进页面组件，
/// 统一复用目录缓存与请求预算。
final class KwDiscoveryCatalog {
  /// 绑定共享传输与酷我映射器构造。
  KwDiscoveryCatalog(this.transport, this.mapper);
  /// 带缓存的目录传输通道。
  final CatalogTransport transport;
  /// 复用主目录 mapper 保持歌单/曲目映射一致。
  final KwCatalogJsonMapper mapper;

  /// 榜单接口不可用时的静态兜底榜单清单（id 与线上稳定栏目对应）。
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

  /// 解包酷我 wapi 响应：success=false 视为风控拒绝，校验 code=200 后返回 data。
  Object? _data(Object? value) {
    final root = object(value);
    if (root['success'] == false) {
      throw catalogFailure(ErrorCodes.accessRestricted, '酷我限制了此目录请求');
    }
    checkCode(root, 200);
    return root['data'];
  }

  /// 把分类响应展平为 PlaylistCategory 列表；id 编成 `{tagId}-{digest}`，
  /// 以便 recommended 按 digest 路由到不同列表协议。
  List<PlaylistCategory> _categories(Object? value, {bool hot = false}) {
    final result = <PlaylistCategory>[];
    for (final rawGroup in array(_data(value))) {
      final group = object(rawGroup);
      for (final raw in array(group['data'])) {
        final row = object(raw);
        final type = requiredText(row['digest']);
        // 只暴露列表协议已实现的分类类型，其余 digest 无对应取数接口。
        if (type != '10000' && type != '43') continue;
        result.add(
          PlaylistCategory(
            id: '${requiredText(row['id'])}-$type',
            name: requiredText(row['name']),
            group: hot ? '' : text(group['name']),
            hot: hot,
          ),
        );
      }
    }
    return result;
  }

  /// 歌单分类树：并发拉取普通分类与热门分类两个接口，
  /// 以普通列表为基准打 hot 标记，再追加只存在于热门侧的新分类。
  Future<List<PlaylistCategory>> categories(RequestScope scope) async {
    final results = await Future.wait([
      for (final hot in [false, true])
        transport.get(
          Uri.https(
            'wapi.kuwo.cn',
            '/api/pc/classify/playlist/${hot ? 'getRcmTagList' : 'getTagList'}',
            {
              'cmd': 'rcm_keyword_playlist',
              'user': '0',
              'prod': 'kwplayer_pc_9.0.5.0',
              'vipver': '9.0.5.0',
              'source': 'kwplayer_pc_9.0.5.0',
              'loginUid': '0',
              'loginSid': '0',
            },
          ),
          scope: scope,
          resource: 'playlistCategories',
          validate: (value) => _categories(value, hot: hot),
        ),
    ]);
    final all = _categories(results[0].value);
    final hot = _categories(results[1].value, hot: true);
    final hotIds = hot.map((tag) => tag.id).toSet();
    return [
      for (final tag in all)
        PlaylistCategory(
          id: tag.id,
          name: tag.name,
          group: tag.group,
          hot: hotIds.contains(tag.id),
        ),
      ...hot.where((tag) => !all.any((other) => tag.id == other.id)),
    ];
  }

  /// 按分类取推荐歌单：解析 `{id}-{digest}` 分类 id，
  /// digest=43 走专题合集接口，其余走 getTagPlayList 分页接口。
  Future<CatalogPage<Playlist>> recommended(
    CatalogListRequest request,
    RequestScope scope,
  ) async {
    final match = RegExp(r'^(\d+)-(10000|43)$')
        .firstMatch(request.category ?? '');
    if (match == null) schema();
    final id = match.group(1)!;
    if (match.group(2) == '43') return _collection(id, request, scope);
    // 借用主 mapper 的推荐歌单映射：把专题响应伪装成其期望的 code=200 结构。
    KwPageMapping<Playlist> parse(Object? v) => mapper.mapRecommendedPlaylists(
      KwCatalogResponse(statusCode: 200, body: v),
    );
    final response = await transport.get(
      Uri.https('wapi.kuwo.cn', '/api/pc/classify/playlist/getTagPlayList', {
        'id': id,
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

  /// 专题合集（digest=43）推荐歌单：er.s 接口一次返回全部区块，
  /// 客户端展平 songlist/list/album 条目后本地切片分页。
  Future<CatalogPage<Playlist>> _collection(
    String id,
    CatalogListRequest request,
    RequestScope scope,
  ) async {
    // 合集响应按区块嵌套，仅保留确属歌单/专辑类的条目。
    List<dynamic> rows(Object? value) => [
      for (final section in array(value))
        for (final item in array(object(section)['list']))
          if ({'songlist', 'list', 'album'}.contains(object(item)['type']))
            item,
    ];
    // 歌单 id 需携带 digest，保证后续 getPlaylist 能路由回正确协议。
    Playlist parse(Map<String, dynamic> row) => makePlaylist(
      SourceCode.kw,
      id: 'digest-${requiredText(row['digest'])}__${requiredText(row['id'])}',
      title: row['name'],
      cover: CatalogCoverParser.first(
        [row['pic'], row['img']],
        source: SourceCode.kw,
      ),
      description: row['desc'],
      upgradeHttp: false,
    );
    final response = await transport.get(
      Uri.https('mobileinterfaces.kuwo.cn', '/er.s', {
        'type': 'get_pc_qz_data',
        'f': 'web',
        'id': id,
        'prod': 'pc',
      }),
      scope: scope,
      resource: 'recommendedPlaylists',
      validate: (value) => mapItems(rows(value), parse, (p) => p.id),
    );
    final mapped = mapItems(rows(response.value), parse, (p) => p.id);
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
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: mapped.warnings,
    );
  }

  /// 榜单行 → 歌单：id 编码为 `chart-{sourceid}`，供 getPlaylist 侧路由。
  Playlist _chart(Map<String, dynamic> row) => makePlaylist(
    SourceCode.kw,
    id: 'chart-${requiredText(row['sourceid'])}',
    title: row['name'],
    cover: CatalogCoverParser.first(
      [row['pic'], row['pic70'], row['img'], row['image']],
      source: SourceCode.kw,
    ),
    description: row['intro'] ?? row['desc'],
    upgradeHttp: false,
  );

  /// 把静态兜底清单转换成 _chart 期望的行结构。
  List<Map<String, dynamic>> _staticChartRows() => [
    for (final item in _chartDefinitions)
      <String, dynamic>{'sourceid': item['id'], 'name': item['name']},
  ];

  /// 展平榜单菜单树：递归收集 child 叶子中 source 为 1/2 的真实榜单行。
  List<dynamic> _chartRows(Object? value) {
    final root = object(value);
    if (root['success'] == false) {
      throw catalogFailure(ErrorCodes.accessRestricted, '酷我限制了榜单请求');
    }
    final rows = <dynamic>[];
    // 榜单栏目分多级，有子节点就继续下钻，叶子节点才判定是否为可用榜单。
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

  /// 拉取榜单菜单树原始响应；该接口同样返回单引号 JSON，需专用解码器。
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

  /// 酷我榜单列表：优先用线上菜单树，失败（非取消）时退回静态兜底清单，
  /// 全量取回后本地切片分页。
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
      // 用户取消必须上抛；其余失败才允许用静态榜单降级。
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

  /// 单个榜单详情：同样走菜单树（含静态兜底），按 `chart-{id}` 匹配对应歌单。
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

  /// 酷我榜单曲目：ksong.s 内容接口，pn 为 zero-based；
  /// 响应字段位置多变（顶层或 data 内、大小写混用），先归一化成
  /// 主 mapper 期望的 result/total/musiclist 结构再复用曲目映射。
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

  /// 酷我歌曲封面：pic.web 直接返回纯文本图片 URL（非 JSON），
  /// 因此用 trim 解码并以"能否解析出 Uri"作为校验。
  Future<CoverResource> songCover(String id, RequestScope scope) async {
    if (!RegExp(r'^\d+$').hasMatch(id)) schema();
    final response = await transport.get(
      Uri.http('artistpicserver.kuwo.cn', '/pic.web', {
        'corp': 'kuwo',
        'type': 'rid_pic',
        'pictype': '1000',
        'size': '1000',
        'rid': id,
      }),
      scope: scope,
      resource: 'trackCover',
      decode: (body) => body.trim(),
      validate: (value) {
        if (imageUri(value, upgradeHttp: false) == null) schema();
      },
    );
    final expiresAt = response.expiresAt;
    final cacheKey = response.cacheKey;
    if (expiresAt == null || cacheKey == null) schema();
    return CoverResource(
      sourceCode: SourceCode.kw,
      remoteId: id,
      // 与 LX 一致：图床服务返回的 scheme 本身是资源标识的一部分，不做 https 升级。
      uri: imageUri(response.value, upgradeHttp: false)!,
      fetchedAt: response.fetchedAt,
      expiresAt: expiresAt,
      etag: response.etag,
      cacheKey: cacheKey,
    );
  }
}
