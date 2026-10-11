import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/song_key.dart';

/// 可解释的平台分页游标。
///
/// 保存领域页、平台线协议页/offset、原始条数、去重后条数、本批交付条数
/// 和结束判据，使“本页返回多少、保留多少、为什么还有下一页”可被追溯。
/// 去重后条数为 0 不构成末页证据，hasMore 永远由 [providerRawCount] 与
/// 平台结束判据决定。
final class PageCursor {
  /// 直接构造游标；校验领域页码从 1 起、各项计数非负且逐层递减
  /// （交付 <= 去重 <= 原始），总数非负、平台固定页大小为正。
  PageCursor({
    required this.platform,
    required this.pageBase,
    required this.requestedPage,
    required this.requestedSize,
    required this.providerRawCount,
    required this.deduplicatedCount,
    required this.deliveredCount,
    required this.hasMore,
    this.providerPage,
    this.providerOffset,
    this.providerFixedSize,
    this.cursor,
    this.nextCursor,
    this.total,
  }) {
    if (requestedPage < 1 || requestedSize < 1) {
      throw FormatException('Domain pagination starts at page 1');
    }
    if (providerRawCount < 0 ||
        deduplicatedCount < 0 ||
        deliveredCount < 0 ||
        deliveredCount > deduplicatedCount ||
        deduplicatedCount > providerRawCount) {
      throw FormatException('Inconsistent pagination counts');
    }
    if (total != null && total! < 0) {
      throw FormatException('total must not be negative');
    }
    if (providerFixedSize != null && providerFixedSize! < 1) {
      throw FormatException('providerFixedSize must be positive');
    }
  }

  /// 由平台响应构造游标，按 [PlatformPageRules.hasMoreRule] 判定结束。
  ///
  /// [observedProviderPage] 是响应实际回显的线协议页；平台不回显时按规则
  /// 推导。停滞检测依赖“请求前进但平台没有前进”，因此回显值优先。
  factory PageCursor.fromProvider({
    required SourceCode platform,
    required PlatformPageRules rules,
    required int requestedPage,
    required int requestedSize,
    required int providerRawCount,
    required int deduplicatedCount,
    int? deliveredCount,
    int? total,
    bool? providerHasMoreFlag,
    String? cursor,
    String? nextCursor,
    int? observedProviderPage,
  }) {
    final effectiveSize = rules.effectivePageSize(requestedSize);
    final delivered = deliveredCount ?? deduplicatedCount;
    if (delivered > deduplicatedCount) {
      throw FormatException('deliveredCount exceeds deduplicatedCount');
    }
    return PageCursor(
      platform: platform,
      pageBase: rules.pageBase,
      requestedPage: requestedPage,
      requestedSize: requestedSize,
      providerPage:
          observedProviderPage ??
          (rules.usesOffset ? null : rules.providerPage(requestedPage)),
      providerOffset: rules.providerOffset(requestedPage, requestedSize),
      providerFixedSize:
          rules.pageSizeMode == PlatformPageSizeMode.fixed
              ? rules.fixedPageSize
              : null,
      cursor: cursor,
      nextCursor: nextCursor,
      total: total,
      hasMore: _resolveHasMore(
        rule: rules.hasMoreRule,
        effectiveSize: effectiveSize,
        requestedPage: requestedPage,
        providerRawCount: providerRawCount,
        total: total,
        providerHasMoreFlag: providerHasMoreFlag,
        nextCursor: nextCursor,
      ),
      providerRawCount: providerRawCount,
      deduplicatedCount: deduplicatedCount,
      deliveredCount: delivered,
    );
  }

  final SourceCode platform;
  final PageBase pageBase;
  final int requestedPage;
  final int requestedSize;
  final int? providerPage;
  final int? providerOffset;
  final int? providerFixedSize;
  final String? cursor;
  final String? nextCursor;
  final int? total;
  final int providerRawCount;
  final int deduplicatedCount;
  final int deliveredCount;
  final bool hasMore;

  /// 平台固定页大小超出请求页大小时，尾部保留在仓储页缓存中分批交付。
  int get bufferedCount => deduplicatedCount - deliveredCount;

  /// 按平台结束判据规则推导是否还有下一页：总数比较、平台标志、游标非空
  /// 或本页原始条数达到页大小。
  static bool _resolveHasMore({
    required PlatformHasMoreRule rule,
    required int effectiveSize,
    required int requestedPage,
    required int providerRawCount,
    required int? total,
    required bool? providerHasMoreFlag,
    required String? nextCursor,
  }) {
    switch (rule) {
      case PlatformHasMoreRule.total:
        final known = total;
        if (known == null) return providerRawCount >= effectiveSize;
        return requestedPage * effectiveSize < known;
      case PlatformHasMoreRule.providerFlag:
        return providerHasMoreFlag ?? false;
      case PlatformHasMoreRule.cursor:
        return nextCursor != null && nextCursor.isNotEmpty;
      case PlatformHasMoreRule.itemCount:
        return providerRawCount >= effectiveSize;
    }
  }

  /// 平台反复返回相同游标或相同线协议页时判定为停滞。
  /// 领域页没有前进（例如重试同一页）不算停滞。
  bool isStalledAgainst(PageCursor previous) {
    if (requestedPage <= previous.requestedPage) return false;
    final sameProviderPage =
        providerPage != null && providerPage == previous.providerPage;
    final sameNextCursor =
        nextCursor != null && nextCursor == previous.nextCursor;
    return sameProviderPage || sameNextCursor;
  }

  /// 没有下一页时返回 null；检测到停滞时抛 [CatalogException]，
  /// 由调用方停止自动加载并保留重试入口，不伪装成正常末页。
  PageRequest? nextPageRequest({PageCursor? previous}) {
    if (!hasMore) return null;
    if (previous != null && isStalledAgainst(previous)) {
      throw CatalogException(
        AppError(
          code: ErrorCodes.paginationStalled,
          message: '平台未推进分页游标，已停止自动加载',
          kind: AppErrorKind.conflict,
          retryable: true,
          fieldErrors: {
            'platform': platform.value,
            'requestedPage': '$requestedPage',
            'nextCursor': ?nextCursor,
          },
        ),
      );
    }
    return PageRequest(
      page: requestedPage + 1,
      pageSize: requestedSize,
      cursor: nextCursor,
    );
  }

  /// 投影为对外的 [PageInfo]，仅携带页码、页大小、总数、是否还有更多与下一页游标。
  PageInfo toPageInfo() => PageInfo(
    page: requestedPage,
    pageSize: requestedSize,
    total: total,
    hasMore: hasMore,
    nextCursor: nextCursor,
  );
}
