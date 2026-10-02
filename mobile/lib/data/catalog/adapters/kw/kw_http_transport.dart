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

final class KwHttpTransport implements KwCatalogTransport {
  KwHttpTransport({
    required this.http,
    required this.cache,
    required this.mapper,
  });

  final CatalogHttpClient http;
  final PlatformCacheRepository cache;
  final KwCatalogJsonMapper mapper;
  static const adapterVersion = '2';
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
  static const headers = {
    'user-agent': 'NoraMusic/0.1',
    'accept': 'application/json',
  };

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
    // The public playlist endpoint is HTTP-only. Keep this endpoint on the
    // scheme used by Kuwo's documented client request; the Android network
    // security config explicitly permits this host's cleartext catalog call.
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
