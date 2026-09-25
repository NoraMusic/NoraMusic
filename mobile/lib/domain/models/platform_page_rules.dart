enum PlatformPageSizeMode { fixed, variable }

/// 分页结束判据。
///
/// `total` 缺失时退化为 `itemCount`，不能用去重后条数判定末页。
enum PlatformHasMoreRule { total, providerFlag, cursor, itemCount }

enum PageBase { zeroBased, oneBased }

/// 平台线协议分页规则。领域页码始终从 1 开始，[firstPage] 是适配器
/// 对应动作在线协议上的起始页。
final class PlatformPageRules {
  PlatformPageRules({
    required this.firstPage,
    required this.pageSizeMode,
    this.fixedPageSize,
    required this.maxPageSize,
    required this.hasMoreRule,
    this.usesOffset = false,
    this.cursorSupported = false,
  }) {
    if (firstPage < 0) {
      throw FormatException('firstPage must not be negative');
    }
    if (maxPageSize < 1) {
      throw FormatException('maxPageSize must be positive');
    }
    if (pageSizeMode == PlatformPageSizeMode.fixed) {
      final fixed = fixedPageSize;
      if (fixed == null || fixed < 1) {
        throw FormatException('fixedPageSize is required and must be positive');
      }
      if (fixed > maxPageSize) {
        throw FormatException('fixedPageSize must not exceed maxPageSize');
      }
    }
    if (hasMoreRule == PlatformHasMoreRule.cursor && !cursorSupported) {
      throw FormatException('cursor hasMoreRule requires cursorSupported');
    }
  }

  final int firstPage;
  final PlatformPageSizeMode pageSizeMode;
  final int? fixedPageSize;
  final int maxPageSize;
  final PlatformHasMoreRule hasMoreRule;
  final bool usesOffset;
  final bool cursorSupported;

  PageBase get pageBase =>
      firstPage == 0 ? PageBase.zeroBased : PageBase.oneBased;

  int _checkDomainPage(int domainPage) {
    if (domainPage < 1) {
      throw FormatException('Domain page starts at 1');
    }
    return domainPage;
  }

  /// 领域页 -> 平台线协议页。kw 搜索 firstPage=0 得到 pn=page-1，
  /// kw 推荐 firstPage=1 得到 pn=page。
  int providerPage(int domainPage) {
    _checkDomainPage(domainPage);
    return firstPage + domainPage - 1;
  }

  int effectivePageSize(int requestedSize) {
    if (requestedSize < 1) {
      throw FormatException('requestedSize must be positive');
    }
    if (pageSizeMode == PlatformPageSizeMode.fixed) return fixedPageSize!;
    return requestedSize > maxPageSize ? maxPageSize : requestedSize;
  }

  /// offset 按平台实际页大小推进，不按去重后条数推进。
  int? providerOffset(int domainPage, int requestedSize) {
    if (!usesOffset) return null;
    _checkDomainPage(domainPage);
    return (domainPage - 1) * effectivePageSize(requestedSize);
  }
}
