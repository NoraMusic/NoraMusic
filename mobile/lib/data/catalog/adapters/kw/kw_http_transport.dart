import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_mapper.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_json.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_lyric_decoder.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';

/// 酷我（kw）目录 HTTP 传输实现：端点路由、域名白名单、缓存身份构造，
/// 并在写缓存前用 mapper 预校验，回源失败时降级读过期缓存。
final class KwHttpTransport implements KwCatalogTransport {
  /// 注入共享 HTTP 客户端、缓存仓库与映射器构造传输层。
  KwHttpTransport({
    required this.http,
    required this.cache,
    required this.mapper,
  });

  /// 受调度与白名单约束的目录 HTTP 客户端。
  final CatalogHttpClient http;
  /// 平台目录缓存仓库。
  final PlatformCacheRepository cache;
  /// 用于写缓存前结构校验的酷我映射器。
  final KwCatalogJsonMapper mapper;
  /// 缓存版本，与适配器的解析逻辑版本保持一致。
  static const adapterVersion = '2';
  /// 允许访问的酷我域名集合，越界请求会被 HTTP 客户端拒绝。
  static const hosts = {
    'search.kuwo.cn',
    'wapi.kuwo.cn',
    'mobileinterfaces.kuwo.cn',
    'nplserver.kuwo.cn',
    'www.kuwo.cn',
    'qukudata.kuwo.cn',
    'kbangserver.kuwo.cn',
    'artistpicserver.kuwo.cn',
    'm.kuwo.cn',
    'mlyric.kuwo.cn',
    'ncomment.kuwo.cn',
  };
  /// 所有酷我目录请求的公共请求头。
  static const headers = {
    'user-agent': 'NoraMusic/0.1',
    'accept': 'application/json',
  };

  /// 端点到 URL 的路由表：各接口宿主不同；推荐歌单接口需附带匿名登录参数，
  /// 歌单详情/曲目共用 _playlistUri 的协议拼接。
  Uri uriFor(KwCatalogRequest request) {
    final query = request.queryParameters;
    return switch (request.endpoint) {
      KwCatalogEndpoint.search => Uri.https('search.kuwo.cn', '/r.s', query),
      KwCatalogEndpoint.recommendedPlaylists => Uri.https(
        'wapi.kuwo.cn',
        '/api/pc/classify/playlist/getRcmPlayList',
        {'loginUid': '0', 'loginSid': '0', ...query},
      ),
      KwCatalogEndpoint.playlistDetail ||
      KwCatalogEndpoint.playlistTracks => _playlistUri(request),
      KwCatalogEndpoint.trackDetails => Uri.https(
        'www.kuwo.cn',
        '/api/www/music/musicInfo',
        query,
      ),
      KwCatalogEndpoint.lyrics => Uri.https('mlyric.kuwo.cn', '/mobi.s', query),
      KwCatalogEndpoint.comments || KwCatalogEndpoint.hotComments => Uri.https(
        'ncomment.kuwo.cn',
        '/com.s',
        query,
      ),
    };
  }

  /// 歌单详情/曲目统一走 pl.svc：digest 非 8（普通歌单）的目录类型未接入则拒绝；
  /// 参数为酷我 PC 客户端公开歌单协议的固定拼接。
  Uri _playlistUri(KwCatalogRequest request) {
    final params = request.queryParameters;
    if (params['digest'] != null && params['digest'] != '8') {
      throw const CatalogException(
        AppError(
          code: ErrorCodes.catalogUnsupported,
          message: '此类酷我目录暂未接入',
          kind: AppErrorKind.unsupported,
          retryable: false,
        ),
      );
    }
    // 歌单公开接口仅提供 HTTP。保持酷我文档化客户端请求使用的协议；
    // Android 网络安全配置已显式放行该域名的明文目录请求。
    return Uri.http('nplserver.kuwo.cn', '/pl.svc', {
      'op': 'getlistinfo',
      'pid': params['id']!,
      'pn': params['pn'] ?? '0',
      'rn': params['rn'] ?? '1',
      'encode': 'utf8',
      'keyset': 'pl2012',
      'identity': 'kuwo',
      'pcmp4': '1',
      'vipver': 'MUSIC_9.0.5.0_W1',
      'newver': '1',
    });
  }

  /// 写缓存前的预校验：按端点选择对应 mapper 方法试解析，
  /// 结构不符即在入库前抛异常，避免坏数据污染缓存。
  void _validate(KwCatalogRequest request, String body) {
    final response = KwCatalogResponse(
      statusCode: 200,
      body: decodeKwObject(body),
    );
    switch (request.endpoint) {
      case KwCatalogEndpoint.search:
        if (request.queryParameters['ft'] == 'playlist') {
          mapper.mapPlaylistSearch(response);
        } else {
          mapper.mapSearch(response);
        }
      case KwCatalogEndpoint.recommendedPlaylists:
        mapper.mapRecommendedPlaylists(response);
      case KwCatalogEndpoint.playlistDetail:
        mapper.mapPlaylist(response);
      case KwCatalogEndpoint.playlistTracks:
        mapper.mapPlaylistTracks(response);
      case KwCatalogEndpoint.trackDetails:
        mapper.mapTrack(response);
      case KwCatalogEndpoint.lyrics:
        mapper.mapLyrics(response);
      case KwCatalogEndpoint.comments || KwCatalogEndpoint.hotComments:
        mapper.mapComments(
          response,
          sort: request.endpoint == KwCatalogEndpoint.hotComments
              ? CommentSort.hot
              : CommentSort.newest,
        );
    }
  }

  /// 发送请求：以完整 URL 作为缓存身份；歌词端点是 zlib 分帧二进制，
  /// 需专用 decodeBody 先还原为 JSON 文本；网络失败时降级读过期缓存，
  /// 取消/风控/schema/限流/翻页停滞这类错误直接上抛。
  @override
  Future<KwCatalogResponse> send(
    KwCatalogRequest request, {
    required RequestScope scope,
  }) async {
    final uri = uriFor(request);
    final identity = CacheIdentity(
      platform: 'kw',
      adapterVersion: adapterVersion,
      resourceType: request.endpoint.name,
      parameters: {'uri': uri.toString()},
      varyFingerprint: 'public-noramusic-0.1-json',
    );
    final attempts = HttpAttemptBudget();
    try {
      final snapshot = await cache.get(
        identity,
        scope: scope,
        forceRefresh: scope.forceRefresh,
        validate: (body) => _validate(request, body),
        load: (conditional, sharedScope) => http.get(
          uri,
          platform: 'kw',
          scope: sharedScope,
          attempts: attempts,
          headers: {...headers, ...conditional},
          decodeBody: request.endpoint == KwCatalogEndpoint.lyrics
              ? decodeKwLyricBody
              : null,
        ),
      );
      return _response(snapshot);
    } on FormatException {
      throw KwCatalogJsonMapper.schema();
    } on CatalogException catch (error) {
      if ({
        'Cancelled',
        'AccessRestricted',
        'CatalogSchemaChanged',
        'RateLimited',
        'PaginationStalled',
      }.contains(error.error.code)) {
        rethrow;
      }
      final snapshot = await RequestLifetime(scope)
          .wait(cache.watchCacheState(cache.keyFor(identity)).first);
      if (snapshot.entry == null) rethrow;
      _validate(request, snapshot.entry!.body);
      return _response(snapshot, stale: true);
    }
  }

  /// 把缓存快照转成类型化响应；stale 标记本次内容来自过期缓存降级。
  KwCatalogResponse _response(CacheSnapshot snapshot, {bool stale = false}) {
    final entry = snapshot.entry;
    if (entry == null) throw requestFailure('CatalogUnavailable');
    return KwCatalogResponse(
      statusCode: 200,
      body: decodeKwObject(entry.body),
      fetchedAt: entry.fetchedAt,
      stale: stale,
    );
  }
}
