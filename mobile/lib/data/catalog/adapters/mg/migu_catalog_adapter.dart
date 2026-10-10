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

/// 咪咕（mg）目录策略：搜索、推荐/分类歌单、歌单曲目、榜单、歌词、评论、歌曲详情。
final class MiguCatalogAdapter extends CatalogStrategy {
  /// 构造适配器，所有请求走共享的带缓存目录传输。
  MiguCatalogAdapter(this.transport);
  /// 目录传输通道。
  final CatalogTransport transport;
  /// 咪咕歌单曲目接口单页上限，超出即钳制。
  static const _playlistPageSizeLimit = 50;
  /// 咪咕歌单分类：音乐广场标签模板首组为热门（无组名），其余组取 header.title。
  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) async {
    List<PlaylistCategory> parse(Object? value) {
      final groups = array(_data(value));
      // texts 数组约定 [分类名, tagId]，长度不足视为模板变化。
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

  /// 允许访问的咪咕域名。
  static const hosts = {
    'app.c.nf.migu.cn',
    'app.u.nf.migu.cn',
    'c.musicapp.migu.cn',
    'd.musicapp.migu.cn',
  };
  /// 本平台平台码：咪咕。
  @override
  SourceCode get code => SourceCode('mg');
  /// 能力声明：曲目搜索、推荐歌单、歌单曲目、歌曲详情、榜单、歌词、评论。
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
  /// 咪咕搜索接口固定 20 条/页（见 search），覆写基类为固定页规则。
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

  /// 咪咕 app.u 域内容接口的 URL 前缀。
  Uri _uri(String path, [Map<String, String> query = const {}]) =>
      Uri.https('app.u.nf.migu.cn', path, query);

  /// 歌单元信息接口（MIGUM3 resource/playlist/v2.0）。
  Uri _playlistInfoUri(String playlistId) => Uri.https(
    'c.musicapp.migu.cn',
    '/MIGUM3.0/resource/playlist/v2.0',
    {'playlistId': playlistId},
  );

  /// 歌单曲目接口 URL：页大小超过咪咕上限时按 50 钳制，与 pageInfo 上报一致。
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

  /// 咪咕内容接口统一用字符串业务码 '000000' 表示成功。
  Object? _data(Object? value) {
    final root = object(value);
    checkCode(root, '000000');
    return root['data'];
  }

  /// 咪咕歌曲行（MIGUM3 字段集）→ Track：音质由 audioFormats 的
  /// formatType（PQ/HQ/SQ/ZQ/ZQ24）映射；歌词以受信任 URL 形式存进 meta，
  /// 取词时再单独下载；duration 为秒。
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

  /// 歌词引用只接受 https 且域名属于 migu.cn，防止把外部地址带进后续请求。
  String? _lyricsReference(Object? value) {
    final uri = imageUri(value);
    return uri?.scheme == 'https' && uri!.host.endsWith('.migu.cn')
        ? uri.toString()
        : null;
  }

  /// 从 Track payload 的 meta 中取指定歌词 URL 字段。
  String? _metaUrl(Track track, String key) {
    final meta = track.providerPayload?.musicInfo['meta'];
    final value = meta is Map<String, dynamic> ? meta[key] : null;
    return text(value).isEmpty ? null : text(value);
  }

  /// 咪咕歌词：接口不返回歌词本体，而是下载 payload 中缓存的 lrc/mrc URL 纯文本；
  /// 两个都没有即返回 null，译文另走 trcUrl。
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

  /// 下载单个歌词文本文件并做可信域名检查。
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

  /// 咪咕评论接口直接给格式化时间文本，无需换算。
  String _commentTime(Object? value) => text(value);

  /// 咪咕评论行 → CommentItem，回复在 replyComments 子数组。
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

  /// 咪咕评论：stack 接口按 queryType 1/2 切换最新/热门，列表字段也随排序变化；
  /// 热门起始参数是 hotCommentStart，最新侧传空 commentId。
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

  // MIGUM2 搜索 DTO 与 MIGUM3 详情 DTO 的字段形状和时间单位不同：
  // 这里把搜索结果行重组成 mapTrack 期望的详情字段集。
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

  /// 搜索响应解包：结果在 songResultData 内，先校验总数。
  Map<String, dynamic> _searchData(Object? value) {
    final root = object(value);
    checkCode(root, '000000');
    final data = object(root['songResultData']);
    count(data['totalCount']);
    return data;
  }

  /// 搜索结果可能嵌套一层分组数组，展平后再映射。
  List<dynamic> _searchRows(Map<String, dynamic> data) {
    final rows = array(data['resultList'] ?? data['result']);
    return [
      for (final row in rows)
        if (row is List) ...row else row,
    ];
  }

  /// 咪咕搜索：search_all.do 固定 20 条/页，one-based pageNo；
  /// 分页信息也按 20 上报，与请求里的 pageSize 无关。
  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    requireSearch(request);
    // MIGUM2 搜索接口即使请求更小 pageSize 也固定返回 20 条。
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

  /// 从音乐广场首页模板中挑出歌单卡片（view=ZJ-SongList-Item）。
  List<dynamic> _recommended(Object? value) {
    final sections = array(object(_data(value))['contents']);
    return [
      for (final section in sections)
        for (final item in array(object(section)['contents'] ?? []))
          if (object(item)['view'] == 'ZJ-SongList-Item') item,
    ];
  }

  /// 首页推荐位歌单行 → Playlist（resId/txt/img 字段集）。
  Playlist _recommendation(Map<String, dynamic> row) => makePlaylist(
    code,
    id: row['resId'],
    title: row['txt'],
    cover: row['img'],
  );
  /// 咪咕推荐歌单：首页模板一次带回全部推荐位，本地切片分页；
  /// 带分类时走 _categorized 的标签页接口。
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

  /// 分类歌单：listbytag 按 tagId 分页；响应有两种模板形态——
  /// 嵌套 contents 树（递归收 resType=2021 的歌单卡片）或
  /// contentItemList 第二区块的 itemList（需从 logEvent.contentId 取真实歌单 id）。
  Future<CatalogPage<Playlist>> _categorized(
    CatalogListRequest request,
    RequestScope scope,
  ) async {
    requireSource(request.source);
    List<Map<String, dynamic>> rows(Object? value) {
      final data = object(_data(value));
      final result = <Map<String, dynamic>>[];
      // 模板容器多级嵌套，只有叶子卡片携带 resType。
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
        // 接口不返回总数，是否还有下一页取决于模板是否给出 nextPageUrl。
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

  /// 歌单元信息响应 → Playlist（musicListId/title/summary/imgItem 字段集）。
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

  /// 咪咕歌单详情：`chart-` 前缀在榜单菜单里按 rankId 匹配；
  /// 普通歌单取 playlist/v2.0 元信息并校验回包 id 一致。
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

  /// 咪咕歌单曲目：song/v2.0 服务端分页（单页上限 50），上报 pageSize 为钳制后值；
  /// 榜单 id 路由到 _chartTracks。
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

  /// 榜单菜单响应是任意深度的模板 JSON：递归遍历所有节点，
  /// 凡是同时带 rankId+rankName 的对象都视为榜单条目并按 rankId 去重。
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

  /// 榜单行 → 歌单：id 编码为 `chart-{rankId}`。
  Playlist _chart(Map<String, dynamic> row) => makePlaylist(
    code,
    id: 'chart-${requiredText(row['rankId'])}',
    title: row['rankName'],
    cover: CatalogCoverParser.first([row['img'], row['imageUrl']], source: code),
  );

  /// 拉取咪咕榜单首页菜单。
  Future<CatalogDocument> _chartMenu(RequestScope scope) => transport.get(
    Uri.https('app.c.nf.migu.cn', '/pc/bmw/rank/rank-index/v1.0'),
    scope: scope,
    resource: 'charts',
    validate: (v) => mapItems(_chartRows(v), _chart, (p) => p.id),
  );

  /// 咪咕榜单列表：菜单一次全量返回，共享 sliceCatalog 本地分页。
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

  /// 榜单曲目列（querycontentbyId）：contentsCount 存在时必须与实际行数一致，
  /// 否则判翻页停滞。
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

  /// 榜单卡片行嵌套在 objectInfo 下且字段名不同：
  /// 时长是 mm:ss 文本需换算成秒，音质 size 兼容 androidSize，重组成详情字段集。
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

  /// 咪咕榜单曲目：接口一次返回整榜 contents，共享 sliceCatalog 本地分页。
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

  /// 咪咕歌曲详情：by-songids 按单个 songId 查询，结果必须恰好一条且 key 一致。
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
