import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';

/// kw 目录端点。宿主、scheme 和明文流量安全评审由传输实现（P1-04）决定，
/// 适配器不写死域名。
enum KwCatalogEndpoint {
  search,
  recommendedPlaylists,
  playlistDetail,
  playlistTracks,
  trackDetails,
  lyrics,
  comments,
  hotComments,
}

/// 适配器产出的语义请求：动作、平台线协议页和该动作已文档化的查询参数。
final class KwCatalogRequest {
  KwCatalogRequest({
    required this.endpoint,
    required this.operation,
    required this.requestedPage,
    required this.providerPage,
    required this.requestedSize,
    required Map<String, String> queryParameters,
  }) : queryParameters = Map.unmodifiable(queryParameters) {
    if (requestedPage < 1 || requestedSize < 1) {
      throw FormatException('Invalid kw pagination request');
    }
  }

  final KwCatalogEndpoint endpoint;
  final CatalogOperation operation;

  /// 领域页码，从 1 开始。
  final int requestedPage;

  /// 平台线协议页码：kw 搜索 zero-based，推荐 one-based。
  final int providerPage;
  final int requestedSize;
  final Map<String, String> queryParameters;

  @override
  String toString() =>
      'KwCatalogRequest(${endpoint.name}, page=$requestedPage, '
      'providerPage=$providerPage, size=$requestedSize)';
}

/// 平台原始响应。schema 校验和字段映射在 mapper 中完成；HTTP 200 但 body
/// 是 HTML、缺字段或结构变化都必须映射成 `CatalogSchemaChanged`，不能空成功。
final class KwCatalogResponse {
  const KwCatalogResponse({
    required this.statusCode,
    this.body,
    this.headers = const {},
    this.fetchedAt,
    this.stale = false,
  });

  final int statusCode;
  final Object? body;
  final Map<String, String> headers;
  final DateTime? fetchedAt;
  final bool stale;
}

/// kw HTTP 传输。真实 Dio 实现、`KwRequestProfile` 客户端参数和明文流量
/// 安全评审在 P1-04 交付；本层只提供类型化边界，测试使用受控替身。
abstract interface class KwCatalogTransport {
  Future<KwCatalogResponse> send(
    KwCatalogRequest request, {
    required RequestScope scope,
  });
}

/// 一页平台响应的映射结果。保留原始条数、总数、平台结束标记和告警，
/// 使分页游标能解释“返回多少、保留多少、为什么还有下一页”。
final class KwPageMapping<T> {
  const KwPageMapping({
    required this.items,
    required this.providerRawCount,
    this.total,
    this.providerHasMoreFlag,
    this.nextCursor,
    this.warnings = const [],
  });

  /// 去重后保留的条目。
  final List<T> items;

  /// 平台本页原始条数，去重前。
  final int providerRawCount;
  final int? total;
  final bool? providerHasMoreFlag;
  final String? nextCursor;

  /// 部分损坏条目被丢弃时的告警；全部损坏必须是错误，不是空结果。
  final List<AppError> warnings;
}

/// kw 响应到领域模型的映射。真实字段映射（MUSICRID/SONGNAME/ARTIST/
/// ALBUMID/DURATION/N_MINFO）与 `ProviderPayload` 生成在 P1-04 交付。
abstract interface class KwCatalogMapper {
  KwPageMapping<Track> mapSearch(KwCatalogResponse response);
  KwPageMapping<Playlist> mapPlaylistSearch(KwCatalogResponse response);
  KwPageMapping<Playlist> mapRecommendedPlaylists(KwCatalogResponse response);
  Playlist mapPlaylist(KwCatalogResponse response);
  KwPageMapping<Track> mapPlaylistTracks(KwCatalogResponse response);
  Track mapTrack(KwCatalogResponse response);
  List<LyricLine> mapLyrics(KwCatalogResponse response);
  KwCommentsMapping mapComments(
    KwCatalogResponse response, {
    CommentSort sort = CommentSort.hot,
  });
}

final class KwCommentsMapping {
  const KwCommentsMapping({required this.items, required this.total});

  final List<CommentItem> items;
  final int total;
}
