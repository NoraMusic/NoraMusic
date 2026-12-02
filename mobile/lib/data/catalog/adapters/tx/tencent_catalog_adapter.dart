import 'dart:convert';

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

/// QQ 音乐（tx）目录策略：搜索、推荐/分类歌单、歌单曲目、榜单、歌词、评论与歌曲详情。
final class TencentCatalogAdapter extends CatalogStrategy {
  /// 构造适配器，所有请求走共享的带缓存目录传输。
  TencentCatalogAdapter(this.transport);
  /// 目录传输通道。
  final CatalogTransport transport;
  /// QQ 歌单分类：走 musicu.fcg 聚合网关，取 v_group/v_item 两级结构，
  /// "热门"分组下的分类打 hot 标记。
  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) async {
    List<PlaylistCategory> parse(Object? value) {
      final tags = object(_root(value)['tags']);
      checkCode(tags, 0);
      return [
        for (final rawGroup in array(object(tags['data'])['v_group']))
          for (final raw in array(object(rawGroup)['v_item']))
            PlaylistCategory(
              id: requiredText(object(raw)['id']),
              name: requiredText(object(raw)['name']),
              group: requiredText(object(rawGroup)['group_name']),
              hot: text(object(rawGroup)['group_name']) == '热门',
            ),
      ];
    }

    final response = await transport.get(
      Uri.https('u.y.qq.com', '/cgi-bin/musicu.fcg', {
        'format': 'json',
        'data': jsonEncode({
          'tags': {
            'module': 'playlist.PlaylistAllCategoriesServer',
            'method': 'get_all_categories',
            'param': {'qq': ''},
          },
        }),
      }),
      scope: scope,
      resource: 'playlistCategories',
      validate: parse,
    );
    return parse(response.value);
  }

  /// 允许访问的 QQ 音乐域名。
  static const hosts = {'c.y.qq.com', 'u.y.qq.com'};
  /// 网页接口要求携带的 Referer。
  static const headers = {'referer': 'https://y.qq.com/'};
  /// 本平台平台码：QQ 音乐。
  @override
  SourceCode get code => SourceCode('tx');
  /// 能力声明：曲目搜索、推荐/分类歌单、歌单曲目、歌曲详情、榜单、歌词、评论。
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
  /// QQ 推荐歌单用 sin/ein 偏移区间取数，覆写基类规则标记 usesOffset；
  /// 其余操作沿用基类。
  @override
  PlatformPageRules pageRulesFor(CatalogOperation operation) {
    if (operation == CatalogOperation.recommendedPlaylists) {
      return PlatformPageRules(
        firstPage: 0,
        pageSizeMode: PlatformPageSizeMode.variable,
        maxPageSize: 100,
        usesOffset: true,
        hasMoreRule: PlatformHasMoreRule.total,
      );
    }
    return super.pageRulesFor(operation);
  }

  /// 统一拼 c.y.qq.com 的 JSON 接口 URL（公共 charset/format 参数）。
  Uri _uri(String path, Map<String, String> query) => Uri.https(
    'c.y.qq.com',
    path,
    {'format': 'json', 'inCharset': 'utf8', 'outCharset': 'utf-8', ...query},
  );
  /// 根校验：code=0 为成功；subcode 非 0 表示需要登录或权限受限。
  Map<String, dynamic> _root(Object? value) {
    final root = object(value);
    checkCode(root, 0);
    if (root['subcode'] != null && text(root['subcode']) != '0') {
      throw catalogFailure(ErrorCodes.accessRestricted, 'QQ 限制了此目录请求，可能需要登录');
    }
    return root;
  }

  /// QQ 歌曲行 → Track：detail=true 走 v8/GetDetail 的小写详情字段集，
  /// 否则走搜索接口字段集；封面按专辑 mid 拼 gtimg 图床固定模板，
  /// 音质依据 file 中各 size 字段是否大于 0 推断。
  Track mapTrack(Map<String, dynamic> row, {bool detail = false}) {
    final album = detail ? object(row['album']) : row;
    final albumMid = text(album[detail ? 'mid' : 'albummid']);
    final artists = array(row['singer']).map((v) {
      final a = object(v);
      return ArtistRef(
        name: requiredText(a['name']),
        sourceCode: code,
        remoteId: optionalId(a['mid']),
      );
    }).toList();
    final file = detail ? object(row['file'] ?? <String, dynamic>{}) : row;
    final mediaMid = detail
        ? text(file['media_mid'])
        : text(row['strMediaMid'] ?? row['media_mid']);
    final qualitys = qualityMetadata([
      for (final quality in [
        ('128k', detail ? 'size_128mp3' : 'size128'),
        ('320k', detail ? 'size_320mp3' : 'size320'),
        ('flac', detail ? 'size_flac' : 'sizeflac'),
      ])
        if ((num.tryParse('${file[quality.$2]}') ?? 0) > 0)
          {'type': quality.$1, 'size': file[quality.$2]},
    ]);
    return makeTrack(
      source: code,
      id: requiredText(row[detail ? 'mid' : 'songmid']),
      title: detail ? row['title'] ?? row['name'] : row['songname'],
      artists: artists,
      album: album[detail ? 'name' : 'albumname'],
      albumId: albumMid,
      cover: albumMid.isEmpty
          ? null
          : 'https://y.gtimg.cn/music/photo_new/T002R300x300M000$albumMid.jpg',
      durationMs: num.tryParse('${row['interval']}') == null
          ? null
          : num.parse('${row['interval']}') * 1000,
      meta: {
        'songId': originalId(row[detail ? 'id' : 'songid']),
        'albumMid': albumMid,
        if (mediaMid.isNotEmpty) 'strMediaMid': mediaMid,
      },
      qualitys: qualitys,
      qualities: [
        for (final quality in qualitys)
          switch (quality['type']) {
            '128k' => AudioQuality.standard,
            '320k' => AudioQuality.high,
            _ => AudioQuality.lossless,
          },
      ],
    );
  }

  /// 评论接口需要数字歌曲 ID，QQ 的 songmid 需要通过曲目详情换取该 ID。
  int? _numericSongId(Track track) {
    int? parse(Object? value) {
      final id = int.tryParse(text(value), radix: 10);
      return id != null && id > 0 ? id : null;
    }

    final meta = track.providerPayload?.musicInfo['meta'];
    final payloadId = switch (meta) {
      {'songId': final value} => parse(value),
      _ => null,
    };
    return payloadId ?? parse(track.key.remoteSongId);
  }

  /// 歌词/翻译字段是 base64 文本；坏字节容错解码，非法 base64 视为 schema 变化。
  String _decodeBase64(Object? value) {
    final encoded = text(value);
    if (encoded.isEmpty) return '';
    try {
      return utf8.decode(base64Decode(encoded), allowMalformed: true);
    } on FormatException {
      schema();
    }
  }

  /// 评论时间归一化：秒级或毫秒级时间戳统一转 ISO8601，非数字原样返回。
  String _commentTime(Object? value) {
    final raw = int.tryParse(text(value));
    if (raw == null || raw <= 0) return text(value);
    final millis = raw < 10000000000 ? raw * 1000 : raw;
    return DateTime.fromMillisecondsSinceEpoch(millis).toIso8601String();
  }

  /// 清洗评论内容：去掉 [em] 表情占位符，把字面量 \n 还原为真实换行。
  String _commentText(Object? value) =>
      text(value)
          .replaceAll(RegExp(r'\[em\]e\d+\[/em\]'), '')
          .replaceAll(r'\n', '\n');

  /// 最新评论接口的子回复行 → CommentReply。
  CommentReply _txReply(Map<String, dynamic> row) => CommentReply(
    id: requiredText(row['subcommentid'] ?? row['commentid']),
    userName: text(row['replynick'] ?? row['replyednick']),
    text: _commentText(row['subcommentcontent']),
    time: _commentTime(row['time']),
    likes: int.tryParse(text(row['praisenum'])) ?? 0,
  );

  /// 最新（h5 fcg）评论结构：根 commentlist + middlecommentcontent 两级。
  List<CommentItem> _newComments(Map<String, dynamic> comment) => [
    for (final raw in array(comment['commentlist']))
      () {
        final row = object(raw);
        final replies = [
          for (final reply in array(row['middlecommentcontent'] ?? const []))
            _txReply(object(reply)),
        ];
        return CommentItem(
          id: requiredText(row['commentid'] ?? row['rootcommentid']),
          userName: text(row['rootcommentnick']).replaceFirst('@', ''),
          text: _commentText(row['rootcommentcontent']),
          time: _commentTime(row['time']),
          likes: int.tryParse(text(row['praisenum'])) ?? 0,
          replies: replies,
        );
      }(),
  ];

  /// 热门（musicu 网关）评论结构：大写字段集，id 需拼 SeqNo 与 CmId 保证唯一。
  CommentItem _hotComment(Map<String, dynamic> row) => CommentItem(
    id: '${requiredText(row['SeqNo'])}_${requiredText(row['CmId'])}',
    userName: text(row['Nick']),
    text: _commentText(row['Content']),
    time: _commentTime(row['PubTime']),
    likes: int.tryParse(text(row['PraiseNum'])) ?? 0,
    replies: [
      for (final raw in array(row['SubComments'] ?? const []))
        () {
          final reply = object(raw);
          return CommentReply(
            id: '${text(reply['SeqNo'])}_${text(reply['CmId'])}',
            userName: text(reply['Nick']),
            text: _commentText(reply['Content']),
            time: _commentTime(reply['PubTime']),
            likes: int.tryParse(text(reply['PraiseNum'])) ?? 0,
          );
        }(),
    ],
  );

  /// QQ 歌词：fcg_query_lyric_new 一次返回主歌词与译文的 base64 字段；
  /// g_tk=5381 是匿名（loginUin=0）下的固定校验值。
  @override
  Future<LyricsDocument?> getLyrics(
    Track track, {
    required RequestScope scope,
  }) async {
    requireSource(track.key.sourceCode);
    final response = await transport.get(
      _uri('/lyric/fcgi-bin/fcg_query_lyric_new.fcg', {
        'songmid': track.key.remoteSongId,
        'g_tk': '5381',
        'loginUin': '0',
        'hostUin': '0',
        'inCharset': 'utf8',
        'outCharset': 'utf-8',
        'platform': 'yqq',
      }),
      scope: scope,
      resource: 'lyrics',
      validate: (value) {
        final root = object(value);
        if (text(root['retcode']) != '0' || text(root['code']) != '0') {
          schema();
        }
        text(root['lyric']);
      },
    );
    final root = object(response.value);
    final lyric = _decodeBase64(root['lyric']);
    if (lyric.trim().isEmpty) return null;
    return CatalogLyrics.document(
      track: track,
      source: code,
      fetchedAt: response.fetchedAt,
      primary: lyric,
      translated: _decodeBase64(root['trans']),
    );
  }

  /// QQ 评论双通道：热门走 musicu 网关 JSON POST（GetHotCommentList），
  /// 最新走 h5 fcg 表单 POST；两个接口的字段大小写与嵌套结构完全不同，
  /// 分别用 _hotComment/_newComments 映射。
  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async {
    requireSource(track.key.sourceCode);
    final id =
        _numericSongId(track) ??
        _numericSongId(await getTrack(track.key, scope: scope));
    if (id == null) schema();
    final songId = id.toString();
    late CatalogDocument response;
    if (sort == CommentSort.hot) {
      response = await transport.get(
        Uri.https('u.y.qq.com', '/cgi-bin/musicu.fcg'),
        scope: scope,
        resource: 'comments-hot',
        jsonBody: {
          'comm': {
            'cv': 4747474,
            'ct': 24,
            'format': 'json',
            'inCharset': 'utf-8',
            'outCharset': 'utf-8',
            'notice': 0,
            'platform': 'yqq.json',
            'needNewCode': 1,
            'uin': 0,
          },
          'req': {
            'module': 'music.globalComment.CommentRead',
            'method': 'GetHotCommentList',
            'param': {
              'BizType': 1,
              'BizId': songId,
              'LastCommentSeqNo': '',
              'PageSize': 20,
              'PageNum': 0,
              'HotType': 1,
              'WithAirborne': 0,
              'PicEnable': 1,
            },
          },
        },
        validate: (value) {
          final root = object(value);
          if (text(root['code']) != '0') schema();
          final req = object(root['req']);
          if (text(req['code']) != '0') schema();
          final data = object(req['data']);
          final list = object(data['CommentList']);
          count(list['Total']);
          array(list['Comments']);
        },
      );
    } else {
      response = await transport.get(
        Uri.https('c.y.qq.com', '/base/fcgi-bin/fcg_global_comment_h5.fcg'),
        scope: scope,
        resource: 'comments-newest',
        form: {
          'uin': '0',
          'format': 'json',
          'cid': '205360772',
          'reqtype': '2',
          'biztype': '1',
          'topid': songId,
          'cmd': '8',
          'needmusiccrit': '1',
          'pagenum': '0',
          'pagesize': '20',
        },
        validate: (value) {
          final root = object(value);
          if (text(root['code']) != '0') schema();
          final comment = object(root['comment']);
          count(comment['commenttotal']);
          array(comment['commentlist']);
        },
      );
    }
    final root = object(response.value);
    final items = sort == CommentSort.hot
        ? [
            for (final raw in array(
              object(
                object(object(root['req'])['data'])['CommentList'],
              )['Comments'],
            ))
              _hotComment(object(raw)),
          ]
        : _newComments(object(root['comment']));
    final total = sort == CommentSort.hot
        ? count(
            object(object(object(root['req'])['data'])['CommentList'])['Total'],
          )
        : count(object(root['comment'])['commenttotal']);
    return CatalogComments.document(
      track: track,
      source: code,
      sort: sort,
      fetchedAt: response.fetchedAt,
      items: items,
      total: total,
    );
  }

  /// 推荐位歌单行 → Playlist（dissid/dissname/imgurl 字段集）。
  Playlist _recommendation(Map<String, dynamic> row) => makePlaylist(
    code,
    id: row['dissid'],
    title: row['dissname'],
    cover: row['imgurl'],
    description: row['introduction'],
  );
  /// QQ 搜索：client_search_cp 接口，curpage 必须等于请求页否则判翻页停滞。
  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    requireSearch(request);
    // 校验结构 + 试映射防止坏响应入缓存。
    Map<String, dynamic> parse(Object? value) {
      final data = object(object(_root(value)['data'])['song']);
      count(data['totalnum']);
      if (count(data['curpage']) != request.page) {
        throw catalogFailure(ErrorCodes.paginationStalled, 'QQ 搜索页码未推进');
      }
      mapItems(array(data['list']), mapTrack, (t) => t.key);
      return data;
    }

    final response = await transport.get(
      _uri('/soso/fcgi-bin/client_search_cp', {
        'w': request.query,
        'p': '${request.page}',
        'n': '${request.pageSize}',
      }),
      scope: scope,
      resource: 'search',
      validate: parse,
    );
    final data = parse(response.value);
    final items = mapItems(array(data['list']), mapTrack, (t) => t.key);
    final total = count(data['totalnum']);
    return CatalogSearchPage(
      query: request.query,
      source: code,
      tracks: items.items,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: request.pageSize,
        total: total,
        providerRawCount: items.rawCount,
        providerPageFingerprint: pageFingerprint(array(data['list'])),
        hasMore: request.page * request.pageSize < total,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: items.warnings,
    );
  }

  /// QQ 推荐歌单：fcg_get_diss_by_tag 用 sin/ein 偏移区间翻页（首页请求页 0 起算），
  /// 响应里的 sin 必须等于请求偏移否则判翻页停滞；带分类时走 _categorized 新接口。
  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    requireSource(request.source);
    if (request.category != null) return _categorized(request, scope);
    final page = request.page;
    final start = (page.page - 1) * page.pageSize;
    void parse(Object? value) {
      final data = object(_root(value)['data']);
      count(data['sum']);
      if (count(data['sin']) != start) {
        throw catalogFailure(ErrorCodes.paginationStalled, 'QQ 推荐页码未推进');
      }
      mapItems(array(data['list']), _recommendation, (p) => p.id);
    }

    final response = await transport.get(
      _uri('/splcloud/fcgi-bin/fcg_get_diss_by_tag.fcg', {
        'categoryId': request.category ?? '10000000',
        'sortId': request.sort == CatalogSort.hot ? '5' : '2',
        'sin': '$start',
        'ein': '${start + page.pageSize - 1}',
      }),
      scope: scope,
      resource: 'recommendedPlaylists',
      validate: parse,
    );
    final data = object(_root(response.value)['data']);
    final items = mapItems(array(data['list']), _recommendation, (p) => p.id);
    final total = count(data['sum']);
    return CatalogPage(
      items: items.items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: total,
        providerRawCount: items.rawCount,
        providerPageFingerprint: pageFingerprint(array(data['list'])),
        hasMore: page.page * page.pageSize < total,
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: items.warnings,
    );
  }

  /// 分类歌单：musicu 网关 get_category_content，page 从 0 起；
  /// 歌单 id 取 basic.cover 同级 basic.tid。
  Future<CatalogPage<Playlist>> _categorized(
    CatalogListRequest request,
    RequestScope scope,
  ) async {
    final id = int.tryParse(request.category!);
    if (id == null) schema();
    // playlist 子响应有独立 code，需要二次校验。
    Map<String, dynamic> content(Object? value) {
      final playlist = object(_root(value)['playlist']);
      checkCode(playlist, 0);
      return object(object(playlist['data'])['content']);
    }

    // 新版分类接口的嵌套字段结构。
    Playlist parse(Map<String, dynamic> row) {
      final basic = object(row['basic']);
      final cover = object(basic['cover']);
      return makePlaylist(
        code,
        id: basic['tid'],
        title: basic['title'],
        cover: CatalogCoverParser.first(
          [cover['medium_url'], cover['default_url']],
          source: code,
        ),
        description: basic['desc'],
      );
    }

    final page = request.page;
    final response = await transport.get(
      Uri.https('u.y.qq.com', '/cgi-bin/musicu.fcg', {
        'format': 'json',
        'data': jsonEncode({
          'comm': {'cv': 1602, 'ct': 20},
          'playlist': {
            'module': 'playlist.PlayListCategoryServer',
            'method': 'get_category_content',
            'param': {
              'titleid': id,
              'caller': '0',
              'category_id': id,
              'size': page.pageSize,
              'page': page.page - 1,
              'use_page': 1,
            },
          },
        }),
      }),
      scope: scope,
      resource: 'recommendedPlaylists',
      validate: (value) {
        final data = content(value);
        count(data['total_cnt']);
        mapItems(array(data['v_item']), parse, (p) => p.id);
      },
    );
    final data = content(response.value);
    final rows = array(data['v_item']);
    final mapped = mapItems(rows, parse, (p) => p.id);
    final total = count(data['total_cnt']);
    return CatalogPage(
      items: mapped.items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: total,
        hasMore: page.page * page.pageSize < total,
        providerRawCount: rows.length,
        providerPageFingerprint: pageFingerprint(rows),
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: mapped.warnings,
    );
  }

  /// 歌单曲目行两种字段集并存：含 songmid 用搜索式映射，否则按详情字段集映射。
  Track _mapPlaylistTrack(Map<String, dynamic> row) =>
      mapTrack(row, detail: !row.containsKey('songmid'));

  /// 校验 v8 歌单响应：cdlist 必须恰好一个且 disstid 与请求一致；
  /// 返回曲目数小于 total_song_num 说明被截断（需要登录），按权限受限抛出。
  Map<String, dynamic> _playlistData(Object? value, String id) {
    final root = _root(value);
    final nested = root['data'];
    final lists = array(
      nested is Map<String, dynamic> ? nested['cdlist'] : root['cdlist'],
    );
    if (lists.isEmpty) throw catalogFailure(ErrorCodes.trackNotFound, '未找到该歌单');
    if (lists.length != 1) schema();
    final data = object(lists.single);
    if (text(data['disstid']) != id) schema();
    requiredText(data['dissname']);
    final songs = array(data['songlist']);
    if (songs.length != count(data['total_song_num'])) {
      throw catalogFailure(ErrorCodes.accessRestricted, 'QQ 仅返回部分歌单曲目，可能需要登录');
    }
    mapItems(songs, _mapPlaylistTrack, (t) => t.key);
    return data;
  }

  /// 请求 v8 歌单全量数据（详情与曲目共用，曲目分页在本地切片）。
  Future<CatalogDocument> _playlist(CatalogEntityKey key, RequestScope scope) {
    requirePlaylist(key);
    return transport.get(
      _uri('/v8/fcg-bin/fcg_v8_playlist_cp.fcg', {
        'id': key.remoteId,
        'newsong': '1',
      }),
      scope: scope,
      resource: 'playlist',
      validate: (v) => _playlistData(v, key.remoteId),
    );
  }

  /// QQ 歌单详情：`chart-` 前缀在榜单菜单中按 topid 匹配；普通歌单取 v8 歌单元信息。
  @override
  Future<Playlist> getPlaylist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    requirePlaylist(key);
    if (key.remoteId.startsWith('chart-')) {
      final response = await _chartMenu(scope);
      final matches = _chartRows(response.value)
          .where((v) => 'chart-${text(object(v)['id'])}' == key.remoteId)
          .toList();
      if (matches.isEmpty) {
        throw catalogFailure(ErrorCodes.trackNotFound, '未找到该榜单');
      }
      return _chart(object(matches.first));
    }
    final response = await _playlist(key, scope);
    final row = _playlistData(response.value, key.remoteId);
    return makePlaylist(
      code,
      id: row['disstid'],
      title: row['dissname'],
      cover: row['logo'],
      description: row['desc'],
    );
  }

  /// QQ 歌单曲目：接口一次返回全量 songlist，本地 skip/take 切片；
  /// 榜单 id 路由到 _chartTracks 的服务端分页。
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
    final rows = array(_playlistData(response.value, key.remoteId)['songlist']);
    final selected = rows
        .skip((page.page - 1) * page.pageSize)
        .take(page.pageSize)
        .toList();
    final items = mapItems(selected, _mapPlaylistTrack, (t) => t.key);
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
      warnings: items.warnings,
    );
  }

  /// 榜单菜单行；id=201 是"热门品控"类无效栏目，过滤掉。
  List<dynamic> _chartRows(Object? value) =>
      array(object(_root(value)['data'])['topList'])
          .where((row) => text(object(row)['id']) != '201')
          .toList();

  /// 榜单行 → 歌单：id 编码为 `chart-{topid}`。
  Playlist _chart(Map<String, dynamic> row) => makePlaylist(
    code,
    id: 'chart-${requiredText(row['id'])}',
    title: row['topTitle'],
    cover: row['picUrl'],
  );

  /// 拉取 h5 榜单菜单接口（fcg_myqq_toplist）。
  Future<CatalogDocument> _chartMenu(RequestScope scope) => transport.get(
    _uri('/v8/fcg-bin/fcg_myqq_toplist.fcg', {
      'notice': '0',
      'uin': '0',
      'needNewCode': '1',
      'platform': 'h5',
    }),
    scope: scope,
    resource: 'charts',
    validate: (v) => mapItems(_chartRows(v), _chart, (p) => p.id),
  );

  /// QQ 榜单列表：菜单一次全量返回，共享 sliceCatalog 负责本地分页。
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

  /// 从榜单静态 HTML 中正则扫描 `<i data-tid data-date>` 标签，
  /// 收集 topid→最新期号映射；QQ 榜单取数必须携带期号，无期号即视为失败。
  Object _periods(String html) {
    final periods = <String, dynamic>{};
    for (final tag in RegExp(
      r'<i\b[^>]*>',
      caseSensitive: false,
    ).allMatches(html)) {
      final attributes = <String, String>{};
      for (final attr in RegExp(
        r'''([\w-]+)\s*=\s*["']([^"']*)["']''',
      ).allMatches(tag[0]!)) {
        attributes[attr[1]!] = attr[2]!;
      }
      final id = attributes['data-tid']?.split('/').last;
      final date = attributes['data-date'];
      if (id != null &&
          RegExp(r'^\d+$').hasMatch(id) &&
          date != null &&
          date.isNotEmpty) {
        periods[id] = date;
      }
    }
    if (periods.isEmpty) schema();
    return periods;
  }

  /// 榜单曲目响应：toplist 子块独立 code，songInfoList 为详情字段集曲目。
  List<dynamic> _chartSongs(Object? value) {
    final section = object(_root(value)['toplist']);
    checkCode(section, 0);
    final data = object(section['data']);
    final songs = array(data['songInfoList']);
    count(object(data['data'])['totalNum']);
    return songs;
  }

  /// QQ 榜单曲目两步式：先从静态 top.html 解析当前期号（period），
  /// 再按 topid+period+offset 走 musicu 网关取数；本页条数与总数推算不符
  /// 即判翻页停滞。
  Future<CatalogPage<Track>> _chartTracks(
    CatalogEntityKey key,
    PageRequest page,
    RequestScope scope,
  ) async {
    final id = chartId(key.remoteId);
    final periods = await transport.get(
      Uri.https('c.y.qq.com', '/node/pc/wk_v15/top.html'),
      scope: scope,
      resource: 'chartPeriods',
      decode: _periods,
      validate: (v) => object(v),
    );
    final period = object(periods.value)[id];
    if (text(period).isEmpty) {
      throw catalogFailure(ErrorCodes.catalogUnavailable, 'QQ 尚未提供该榜单周期');
    }
    // 榜单曲目响应均为详情字段集。
    Track convert(Map<String, dynamic> row) => mapTrack(row, detail: true);
    final response = await transport.get(
      Uri.https('u.y.qq.com', '/cgi-bin/musicu.fcg'),
      scope: scope,
      resource: 'chartTracks',
      jsonBody: {
        'toplist': {
          'module': 'musicToplist.ToplistInfoServer',
          'method': 'GetDetail',
          'param': {
            'topid': int.parse(id),
            'num': page.pageSize,
            'offset': (page.page - 1) * page.pageSize,
            'period': period,
          },
        },
        'comm': {'uin': 0, 'format': 'json', 'ct': 20, 'cv': 1859},
      },
      validate: (v) {
        final rows = _chartSongs(v);
        final data = object(object(_root(v)['toplist'])['data']);
        final total = count(object(data['data'])['totalNum']);
        final expected = (total - (page.page - 1) * page.pageSize).clamp(
          0,
          page.pageSize,
        );
        if (rows.length != expected) {
          throw catalogFailure(
            ErrorCodes.paginationStalled,
            'QQ 榜单返回不完整，请重试当前页',
          );
        }
        mapItems(rows, convert, (t) => t.key);
      },
    );
    final rows = _chartSongs(response.value);
    final mapped = mapItems(rows, convert, (t) => t.key);
    final data = object(object(_root(response.value)['toplist'])['data']);
    final total = count(object(data['data'])['totalNum']);
    return CatalogPage(
      items: mapped.items,
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        total: total,
        hasMore: page.page * page.pageSize < total,
        providerRawCount: rows.length,
        providerPageFingerprint: pageFingerprint(rows),
      ),
      fetchedAt: response.fetchedAt,
      stale: response.stale,
      warnings: mapped.warnings,
    );
  }

  /// QQ 歌曲详情：fcg_play_single_song 按 songmid 查询，
  /// 结果必须恰好一条且 key 与请求一致，防串单。
  @override
  Future<Track> getTrack(SongKey key, {required RequestScope scope}) async {
    requireSource(key.sourceCode);
    Track parse(Object? value) {
      final rows = array(_root(value)['data']);
      if (rows.isEmpty) {
        throw catalogFailure(ErrorCodes.trackNotFound, '未找到该歌曲');
      }
      if (rows.length != 1) schema();
      final track = mapTrack(object(rows.single), detail: true);
      if (track.key != key) schema();
      return track;
    }

    final response = await transport.get(
      _uri('/v8/fcg-bin/fcg_play_single_song.fcg', {
        'songmid': key.remoteSongId,
      }),
      scope: scope,
      resource: 'trackDetails',
      validate: parse,
    );
    return parse(response.value);
  }
}
