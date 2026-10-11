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

/// 网易云音乐（wy）目录策略：搜索（曲目/歌单）、分类推荐、榜单、
/// 歌单详情与曲目、歌词、评论、歌曲详情。
final class NeteaseCatalogAdapter extends CatalogStrategy {
  /// 构造适配器，所有请求走共享的带缓存目录传输。
  NeteaseCatalogAdapter(this.transport);
  /// 目录传输通道。
  final CatalogTransport transport;
  /// 网易歌单分类：categories 是 id→组名字典，sub 子分类经 category 字段回指组名。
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

  /// 允许访问的网易域名（仅 music.163.com 公开 webapi）。
  static const hosts = {'music.163.com'};
  /// 本平台平台码：网易云音乐。
  @override
  SourceCode get code => SourceCode('wy');
  /// 能力声明：曲目+歌单搜索、推荐歌单、歌单曲目、歌曲详情、榜单、歌词、评论。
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
  /// 网易搜索与推荐接口 offset 从 0 起算（usesOffset），榜单等其余操作沿用基类规则。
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

  /// 拼 music.163.com 公开 webapi 地址。
  Uri _uri(String path, Map<String, String> query) =>
      Uri.https('music.163.com', '/api/$path', query);
  /// 根校验：网易 webapi 用 code=200 表示成功。
  Map<String, dynamic> _root(Object? value) {
    final root = object(value);
    checkCode(root, 200);
    return root;
  }

  /// 歌曲封面候选：优先专辑图，退化到行级封面字段。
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

  /// 网易歌曲行 → Track：兼容详情全集（artists/album/duration）
  /// 与简化集（ar/al/dt）两套字段名；payload 仅带 songId 供音源解析。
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

  /// 评论时间：毫秒时间戳转 ISO8601，非法值原样透传。
  String _commentTime(Object? value) {
    final millis = int.tryParse(text(value));
    if (millis == null || millis <= 0) return text(value);
    return DateTime.fromMillisecondsSinceEpoch(millis).toIso8601String();
  }

  /// 网易评论行 → CommentItem，被回复列表（beReplied）映射为回复。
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

  /// 网易歌词：song/lyric 一次返回主歌/译文/音译三个块，均为 LRC 原文；
  /// 主歌词为空即返回 null。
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

  /// 网易评论：资源 id 形如 `R_SO_4_<songId>`；热门与最新是两个不同路径，
  /// 列表字段也分别为 hotComments/comments。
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

  /// 网易歌单行 → Playlist（id/name/coverImgUrl/description 字段集）。
  Playlist mapPlaylist(Map<String, dynamic> row) => makePlaylist(
    code,
    id: row['id'],
    title: row['name'],
    cover: _coverCandidate(row),
    description: row['description'],
  );

  /// 歌单封面候选：不同接口的封面字段名不一，按优先级取第一个可用值。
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

  /// 网易榜单：toplist 一次返回全部官方榜，本地切片分页。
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
    // 网易榜单 id 就是歌单 id，详情与曲目查询可直接复用歌单链路。
    return sliceCatalog(
      response,
      array(_root(response.value)['list']),
      request.page,
      mapPlaylist,
      (p) => p.id,
    );
  }

  /// 网易曲目搜索：search/get/web 表单 POST（type=1，offset 分页）；
  /// 结果缺封面的歌曲再补查一次 song/detail，补齐失败不影响搜索结果返回。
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
        // 补充封面失败时搜索结果依然可用，静默放弃补齐。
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

  /// 网易歌单搜索：同一 search 接口 type=1000，结果映射为 Playlist。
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

  /// 网易推荐歌单：playlist/list 按中文分类名 cat 过滤、order 取热/新，
  /// offset 从 0 起分页。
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

  /// 歌单详情（v6）：一次带回全量 trackIds；校验回包 id 与请求一致。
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
        // trackIds 短于 trackCount 说明是被权限截断的响应，不能当作完整歌单上报。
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

  /// 网易歌单详情：直接映射 v6 detail 的 playlist 对象。
  @override
  Future<Playlist> getPlaylist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async => mapPlaylist(
    object(_root((await _playlist(key, scope)).value)['playlist']),
  );

  /// song/detail 批量查歌曲；返回混入请求外 id 即视为 schema 变化。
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
  /// 网易歌单曲目两步式：detail 拿全量 trackIds 本地切片，再按本页 id
  /// 批量查 song/detail；整页不可访问抛权限错误，部分缺失降为警告。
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

  /// 网易歌曲详情：复用 _details 单 id 查询，结果必须恰好一条。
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
