import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';

/// 酷我（kw）目录端点。宿主、scheme 和明文流量安全评审由传输实现（P1-04）决定，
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
  /// 构造语义请求；queryParameters 固化为不可变视图，页码/页长必须从 1 起。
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

  /// 目标酷我接口端点。
  final KwCatalogEndpoint endpoint;
  /// 对应的目录操作，用于错误上下文与分页规则查询。
  final CatalogOperation operation;

  /// 领域页码，从 1 开始。
  final int requestedPage;

  /// 平台线协议页码：kw 搜索 zero-based，推荐 one-based。
  final int providerPage;
  /// 领域请求的每页条数。
  final int requestedSize;
  /// 该端点已文档化的查询参数。
  final Map<String, String> queryParameters;

  /// 仅输出分页与端点信息，不泄露查询参数内容。
  @override
  String toString() =>
      'KwCatalogRequest(${endpoint.name}, page=$requestedPage, '
      'providerPage=$providerPage, size=$requestedSize)';
}

/// 平台原始响应。schema 校验和字段映射在 mapper 中完成；HTTP 200 但 body
/// 是 HTML、缺字段或结构变化都必须映射成 `CatalogSchemaChanged`，不能空成功。
final class KwCatalogResponse {
  /// 由传输层填充：HTTP 状态、解码后的 body、响应头与缓存元信息。
  const KwCatalogResponse({
    required this.statusCode,
    this.body,
    this.headers = const {},
    this.fetchedAt,
    this.stale = false,
  });

  /// HTTP 状态码，非 200 由 mapper 统一转 schema 异常。
  final int statusCode;
  /// 已解码的响应体（正常应为 JSON 对象）。
  final Object? body;
  /// 响应头，供传输层做条件请求等扩展。
  final Map<String, String> headers;
  /// 内容实际抓取时间；缺失时适配器用注入时钟补全。
  final DateTime? fetchedAt;
  /// 是否降级自过期缓存。
  final bool stale;
}

/// 酷我（kw）HTTP 传输。真实 Dio 实现、`KwRequestProfile` 客户端参数和明文流量
/// 安全评审在 P1-04 交付；本层只提供类型化边界，测试使用受控替身。
abstract interface class KwCatalogTransport {
  /// 发送一条类型化目录请求并返回原始响应，重试与调度由实现层负责。
  Future<KwCatalogResponse> send(
    KwCatalogRequest request, {
    required RequestScope scope,
  });
}

/// 一页平台响应的映射结果。保留原始条数、总数、平台结束标记和告警，
/// 使分页游标能解释“返回多少、保留多少、为什么还有下一页”。
final class KwPageMapping<T> {
  /// 由 mapper 在批量映射后构造，携带分页游标所需的全部计数信息。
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
  /// 平台报告的结果总数，缺失时为 null，由游标退化为按条数判断。
  final int? total;
  /// 平台自报的"还有下一页"标记（若有），优先于条数推断。
  final bool? providerHasMoreFlag;
  /// 平台游标（如下一页 token），酷我多数接口为空。
  final String? nextCursor;

  /// 部分损坏条目被丢弃时的告警；全部损坏必须是错误，不是空结果。
  final List<AppError> warnings;
}

/// 酷我（kw）响应到领域模型的映射。真实字段映射（MUSICRID/SONGNAME/ARTIST/
/// ALBUMID/DURATION/N_MINFO）与 `ProviderPayload` 生成在 P1-04 交付。
abstract interface class KwCatalogMapper {
  /// 映射曲目搜索结果为 Track 分页。
  KwPageMapping<Track> mapSearch(KwCatalogResponse response);
  /// 映射歌单搜索结果为 Playlist 分页。
  KwPageMapping<Playlist> mapPlaylistSearch(KwCatalogResponse response);
  /// 映射推荐歌单列表为 Playlist 分页。
  KwPageMapping<Playlist> mapRecommendedPlaylists(KwCatalogResponse response);
  /// 映射单个歌单详情。
  Playlist mapPlaylist(KwCatalogResponse response);
  /// 映射歌单曲目为 Track 分页。
  KwPageMapping<Track> mapPlaylistTracks(KwCatalogResponse response);
  /// 映射单曲详情。
  Track mapTrack(KwCatalogResponse response);
  /// 映射歌词响应为按时间排序的歌词行。
  List<LyricLine> mapLyrics(KwCatalogResponse response);
  /// 映射评论响应，sort 决定取热门还是最新评论数组。
  KwCommentsMapping mapComments(
    KwCatalogResponse response, {
    CommentSort sort = CommentSort.hot,
  });
}

/// 酷我评论映射结果：评论条目与平台评论总数。
final class KwCommentsMapping {
  /// 由评论 mapper 构造。
  const KwCommentsMapping({required this.items, required this.total});

  /// 已映射的评论条目。
  final List<CommentItem> items;
  /// 平台报告的评论总数。
  final int total;
}
