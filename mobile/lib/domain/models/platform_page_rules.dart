/// 平台页大小模式：固定页大小或随请求变化。
enum PlatformPageSizeMode { fixed, variable }

/// 分页结束判据。
///
/// `total` 缺失时退化为 `itemCount`，不能用去重后条数判定末页。
enum PlatformHasMoreRule { total, providerFlag, cursor, itemCount }

/// 平台线协议页码基准：从 0 起（如 kw 搜索）或从 1 起（如 kw 推荐）。
enum PageBase { zeroBased, oneBased }

/// 平台线协议分页规则。领域页码始终从 1 开始，[firstPage] 是适配器
/// 对应动作在线协议上的起始页。
final class PlatformPageRules {
  /// 创建分页规则；校验起始页非负、最大页大小为正，固定模式下必须给出正且
  /// 不超过上限的固定页大小，游标结束判据要求平台支持游标。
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

  /// 由起始页推导线协议页码基准（0 起或 1 起）。
  PageBase get pageBase =>
      firstPage == 0 ? PageBase.zeroBased : PageBase.oneBased;

  /// 校验领域页码从 1 起，否则抛出格式异常。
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

  /// 计算平台实际页大小：固定模式返回固定值，否则把请求页大小裁剪到上限。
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
