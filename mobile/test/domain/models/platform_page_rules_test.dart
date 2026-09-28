import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';

void main() {
  group('PlatformPageRules', () {
    test('kw 搜索是 zero-based：pn = 领域页 - 1', () {
      final rules = PlatformPageRules(
        firstPage: 0,
        pageSizeMode: PlatformPageSizeMode.variable,
        maxPageSize: 100,
        hasMoreRule: PlatformHasMoreRule.total,
      );

      expect(rules.pageBase, PageBase.zeroBased);
      expect(rules.providerPage(1), 0);
      expect(rules.providerPage(3), 2);
      expect(rules.providerOffset(3, 20), isNull);
    });

    test('kw 推荐是 one-based：pn = 领域页', () {
      final rules = PlatformPageRules(
        firstPage: 1,
        pageSizeMode: PlatformPageSizeMode.variable,
        maxPageSize: 100,
        hasMoreRule: PlatformHasMoreRule.total,
      );

      expect(rules.pageBase, PageBase.oneBased);
      expect(rules.providerPage(1), 1);
      expect(rules.providerPage(4), 4);
    });

    test('offset 平台按实际页大小推进 offset', () {
      final rules = PlatformPageRules(
        firstPage: 1,
        pageSizeMode: PlatformPageSizeMode.variable,
        maxPageSize: 100,
        hasMoreRule: PlatformHasMoreRule.total,
        usesOffset: true,
      );

      expect(rules.providerOffset(1, 30), 0);
      expect(rules.providerOffset(3, 30), 60);
    });

    test('variable 模式把请求页大小裁剪到 maxPageSize', () {
      final rules = PlatformPageRules(
        firstPage: 0,
        pageSizeMode: PlatformPageSizeMode.variable,
        maxPageSize: 50,
        hasMoreRule: PlatformHasMoreRule.itemCount,
      );

      expect(rules.effectivePageSize(20), 20);
      expect(rules.effectivePageSize(500), 50);
    });

    test('fixed 模式忽略请求页大小并用于 offset 计算', () {
      final rules = PlatformPageRules(
        firstPage: 0,
        pageSizeMode: PlatformPageSizeMode.fixed,
        fixedPageSize: 100,
        maxPageSize: 100,
        hasMoreRule: PlatformHasMoreRule.itemCount,
        usesOffset: true,
      );

      expect(rules.effectivePageSize(10), 100);
      expect(rules.providerOffset(3, 10), 200);
    });

    test('拒绝非法规则，避免各平台分页约定被写错后静默生效', () {
      expect(
        () => PlatformPageRules(
          firstPage: -1,
          pageSizeMode: PlatformPageSizeMode.variable,
          maxPageSize: 20,
          hasMoreRule: PlatformHasMoreRule.total,
        ),
        throwsFormatException,
      );
      expect(
        () => PlatformPageRules(
          firstPage: 0,
          pageSizeMode: PlatformPageSizeMode.variable,
          maxPageSize: 0,
          hasMoreRule: PlatformHasMoreRule.total,
        ),
        throwsFormatException,
      );
      expect(
        () => PlatformPageRules(
          firstPage: 0,
          pageSizeMode: PlatformPageSizeMode.fixed,
          maxPageSize: 20,
          hasMoreRule: PlatformHasMoreRule.total,
        ),
        throwsFormatException,
      );
      expect(
        () => PlatformPageRules(
          firstPage: 0,
          pageSizeMode: PlatformPageSizeMode.fixed,
          fixedPageSize: 50,
          maxPageSize: 20,
          hasMoreRule: PlatformHasMoreRule.total,
        ),
        throwsFormatException,
      );
      expect(
        () => PlatformPageRules(
          firstPage: 0,
          pageSizeMode: PlatformPageSizeMode.variable,
          maxPageSize: 20,
          hasMoreRule: PlatformHasMoreRule.cursor,
        ),
        throwsFormatException,
      );
    });

    test('领域页码从 1 开始，0 页和负页被拒绝', () {
      final rules = PlatformPageRules(
        firstPage: 0,
        pageSizeMode: PlatformPageSizeMode.variable,
        maxPageSize: 20,
        hasMoreRule: PlatformHasMoreRule.total,
      );

      expect(() => rules.providerPage(0), throwsFormatException);
      expect(() => rules.effectivePageSize(0), throwsFormatException);
    });
  });
}
