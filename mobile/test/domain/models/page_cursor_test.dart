import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/page_cursor.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/song_key.dart';

PlatformPageRules _rules({
  PlatformHasMoreRule hasMore = PlatformHasMoreRule.total,
  int firstPage = 0,
  PlatformPageSizeMode pageSizeMode = PlatformPageSizeMode.variable,
  int? fixedPageSize,
  bool cursorSupported = false,
}) => PlatformPageRules(
  firstPage: firstPage,
  pageSizeMode: pageSizeMode,
  maxPageSize: 100,
  fixedPageSize: fixedPageSize,
  hasMoreRule: hasMore,
  cursorSupported: cursorSupported,
);

void main() {
  group('PageCursor hasMore', () {
    test('total 判据：已覆盖总数才结束', () {
      final first = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(),
        requestedPage: 1,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        total: 100,
      );
      final last = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(),
        requestedPage: 5,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        total: 100,
      );

      expect(first.hasMore, isTrue);
      expect(last.hasMore, isFalse);
    });

    test('total 缺失时退化为原始条数判据，不当成末页', () {
      final cursor = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(),
        requestedPage: 2,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
      );

      expect(cursor.total, isNull);
      expect(cursor.hasMore, isTrue);
    });

    test('本页全部重复也不能提前判定末页', () {
      final cursor = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(hasMore: PlatformHasMoreRule.itemCount),
        requestedPage: 3,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 0,
        deliveredCount: 0,
      );

      expect(cursor.deduplicatedCount, 0);
      expect(cursor.hasMore, isTrue);
      expect(cursor.nextPageRequest()!.page, 4);
    });

    test('providerFlag 判据只信任平台标记', () {
      final withFlag = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(hasMore: PlatformHasMoreRule.providerFlag),
        requestedPage: 1,
        requestedSize: 20,
        providerRawCount: 3,
        deduplicatedCount: 3,
        providerHasMoreFlag: true,
      );
      final withoutFlag = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(hasMore: PlatformHasMoreRule.providerFlag),
        requestedPage: 1,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
      );

      expect(withFlag.hasMore, isTrue);
      expect(withoutFlag.hasMore, isFalse);
    });

    test('cursor 判据按平台游标判断', () {
      final rules = _rules(
        hasMore: PlatformHasMoreRule.cursor,
        cursorSupported: true,
      );
      final withCursor = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: rules,
        requestedPage: 1,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        nextCursor: 'next-token',
      );
      final exhausted = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: rules,
        requestedPage: 2,
        requestedSize: 20,
        providerRawCount: 5,
        deduplicatedCount: 5,
      );

      expect(withCursor.hasMore, isTrue);
      expect(exhausted.hasMore, isFalse);
      expect(exhausted.nextPageRequest(), isNull);
    });
  });

  group('PageCursor 固定页大小缓冲', () {
    test('平台返回大页时保留尾部并解释交付数量', () {
      final cursor = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(
          pageSizeMode: PlatformPageSizeMode.fixed,
          fixedPageSize: 100,
          hasMore: PlatformHasMoreRule.itemCount,
        ),
        requestedPage: 1,
        requestedSize: 20,
        providerRawCount: 100,
        deduplicatedCount: 100,
        deliveredCount: 20,
      );

      expect(cursor.providerFixedSize, 100);
      expect(cursor.deliveredCount, 20);
      expect(cursor.bufferedCount, 80);
      expect(cursor.toPageInfo().pageSize, 20);
    });

    test('offset 按平台实际页大小推进，不按去重数量推进', () {
      final cursor = PageCursor.fromProvider(
        platform: SourceCode('wy'),
        rules: PlatformPageRules(
          firstPage: 1,
          pageSizeMode: PlatformPageSizeMode.fixed,
          fixedPageSize: 50,
          maxPageSize: 50,
          hasMoreRule: PlatformHasMoreRule.itemCount,
          usesOffset: true,
        ),
        requestedPage: 3,
        requestedSize: 20,
        providerRawCount: 50,
        deduplicatedCount: 12,
        deliveredCount: 12,
      );

      expect(cursor.providerOffset, 100);
      expect(cursor.providerPage, isNull);
    });
  });

  group('PageCursor 分页停滞', () {
    test('平台重复返回相同游标时停止自动加载并可重试', () {
      final rules = _rules(
        hasMore: PlatformHasMoreRule.cursor,
        cursorSupported: true,
      );
      final first = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: rules,
        requestedPage: 1,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        nextCursor: 'same-token',
      );
      final second = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: rules,
        requestedPage: 2,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        nextCursor: 'same-token',
      );

      expect(second.isStalledAgainst(first), isTrue);
      expect(
        () => second.nextPageRequest(previous: first),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.error.code,
            'code',
            ErrorCodes.paginationStalled,
          ),
        ),
      );
    });

    test('平台重复返回相同线协议页时判定停滞', () {
      final first = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(),
        requestedPage: 1,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        total: 500,
        observedProviderPage: 0,
      );
      final repeated = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(),
        requestedPage: 2,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        total: 500,
        observedProviderPage: 0,
      );

      expect(repeated.providerPage, first.providerPage);
      expect(repeated.isStalledAgainst(first), isTrue);
      expect(
        () => repeated.nextPageRequest(previous: first),
        throwsA(isA<CatalogException>()),
      );
    });

    test('重试同一领域页不算停滞，仍能继续取下一页', () {
      final first = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(),
        requestedPage: 2,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        total: 500,
      );
      final retry = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: _rules(),
        requestedPage: 2,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        total: 500,
      );

      expect(retry.isStalledAgainst(first), isFalse);
      expect(retry.nextPageRequest(previous: first)!.page, 3);
    });

    test('正常推进时游标携带下一页请求', () {
      final rules = _rules(
        hasMore: PlatformHasMoreRule.cursor,
        cursorSupported: true,
      );
      final first = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: rules,
        requestedPage: 1,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        nextCursor: 'token-2',
      );
      final second = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: rules,
        requestedPage: 2,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        cursor: 'token-2',
        nextCursor: 'token-3',
      );

      final next = second.nextPageRequest(previous: first)!;
      expect(next.page, 3);
      expect(next.pageSize, 20);
      expect(next.cursor, 'token-3');
    });
  });

  group('PageCursor 校验', () {
    test('拒绝自相矛盾的条数', () {
      expect(
        () => PageCursor(
          platform: SourceCode.kw,
          pageBase: PageBase.zeroBased,
          requestedPage: 1,
          requestedSize: 20,
          providerRawCount: 10,
          deduplicatedCount: 12,
          deliveredCount: 10,
          hasMore: false,
        ),
        throwsFormatException,
      );
      expect(
        () => PageCursor(
          platform: SourceCode.kw,
          pageBase: PageBase.zeroBased,
          requestedPage: 1,
          requestedSize: 20,
          providerRawCount: 10,
          deduplicatedCount: 10,
          deliveredCount: 11,
          hasMore: false,
        ),
        throwsFormatException,
      );
      expect(
        () => PageCursor(
          platform: SourceCode.kw,
          pageBase: PageBase.zeroBased,
          requestedPage: 0,
          requestedSize: 20,
          providerRawCount: 0,
          deduplicatedCount: 0,
          deliveredCount: 0,
          hasMore: false,
        ),
        throwsFormatException,
      );
      expect(
        () => PageCursor(
          platform: SourceCode.kw,
          pageBase: PageBase.zeroBased,
          requestedPage: 1,
          requestedSize: 20,
          providerRawCount: 0,
          deduplicatedCount: 0,
          deliveredCount: 0,
          total: -1,
          hasMore: false,
        ),
        throwsFormatException,
      );
    });

    test('deliveredCount 不能超过去重后条数', () {
      expect(
        () => PageCursor.fromProvider(
          platform: SourceCode.kw,
          rules: _rules(),
          requestedPage: 1,
          requestedSize: 20,
          providerRawCount: 20,
          deduplicatedCount: 5,
          deliveredCount: 6,
          total: 40,
        ),
        throwsFormatException,
      );
    });
  });
}
