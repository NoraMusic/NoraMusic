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

final class TencentCatalogAdapter extends CatalogStrategy {
  TencentCatalogAdapter(this.transport);
  final CatalogTransport transport;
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

  static const hosts = {'c.y.qq.com', 'u.y.qq.com'};
  static const headers = {'referer': 'https://y.qq.com/'};
  @override
  SourceCode get code => SourceCode('tx');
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

  Uri _uri(String path, Map<String, String> query) => Uri.https(
    'c.y.qq.com',
    path,
    {'format': 'json', 'inCharset': 'utf8', 'outCharset': 'utf-8', ...query},
  );
  Map<String, dynamic> _root(Object? value) {
    final root = object(value);
    checkCode(root, 0);
    if (root['subcode'] != null && text(root['subcode']) != '0') {
      throw catalogFailure(ErrorCodes.accessRestricted, 'QQ 限制了此目录请求，可能需要登录');
    }
    return root;
  }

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

  String _songId(Track track) {
    final meta = track.providerPayload?.musicInfo['meta'];
    final value = meta is Map<String, dynamic> ? meta['songId'] : null;
    return requiredText(value ?? track.key.remoteSongId);
  }

  String _decodeBase64(Object? value) {
    final encoded = text(value);
    if (encoded.isEmpty) return '';
    try {
      return utf8.decode(base64Decode(encoded), allowMalformed: true);
    } on FormatException {
      schema();
    }
  }

  String _commentTime(Object? value) {
    final raw = int.tryParse(text(value));
    if (raw == null || raw <= 0) return text(value);
    final millis = raw < 10000000000 ? raw * 1000 : raw;
    return DateTime.fromMillisecondsSinceEpoch(millis).toIso8601String();
  }

  String _commentText(Object? value) =>
      text(value)
          .replaceAll(RegExp(r'\[em\]e\d+\[/em\]'), '')
          .replaceAll(r'\n', '\n');

  CommentReply _txReply(Map<String, dynamic> row) => CommentReply(
    id: requiredText(row['subcommentid'] ?? row['commentid']),
    userName: text(row['replynick'] ?? row['replyednick']),
    text: _commentText(row['subcommentcontent']),
    time: _commentTime(row['time']),
    likes: int.tryParse(text(row['praisenum'])) ?? 0,
  );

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

  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async {
    requireSource(track.key.sourceCode);
    final songId = _songId(track);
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

  Playlist _recommendation(Map<String, dynamic> row) => makePlaylist(
    code,
    id: row['dissid'],
    title: row['dissname'],
    cover: row['imgurl'],
    description: row['introduction'],
  );
  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    requireSearch(request);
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

  Future<CatalogPage<Playlist>> _categorized(
    CatalogListRequest request,
    RequestScope scope,
  ) async {
    final id = int.tryParse(request.category!);
    if (id == null) schema();
    Map<String, dynamic> content(Object? value) {
      final playlist = object(_root(value)['playlist']);
      checkCode(playlist, 0);
      return object(object(playlist['data'])['content']);
    }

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

  Track _mapPlaylistTrack(Map<String, dynamic> row) =>
      mapTrack(row, detail: !row.containsKey('songmid'));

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

  List<dynamic> _chartRows(Object? value) =>
      array(object(_root(value)['data'])['topList'])
          .where((row) => text(object(row)['id']) != '201')
          .toList();

  Playlist _chart(Map<String, dynamic> row) => makePlaylist(
    code,
    id: 'chart-${requiredText(row['id'])}',
    title: row['topTitle'],
    cover: row['picUrl'],
  );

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

  List<dynamic> _chartSongs(Object? value) {
    final section = object(_root(value)['toplist']);
    checkCode(section, 0);
    final data = object(section['data']);
    final songs = array(data['songInfoList']);
    count(object(data['data'])['totalNum']);
    return songs;
  }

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
