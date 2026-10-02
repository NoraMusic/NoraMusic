import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

void main() {
  test('request failures keep actionable catalog messages', () {
    expect(
      requestFailure('CatalogUnavailable').error.message,
      '目录服务暂不可用，请检查网络后重试',
    );
    expect(requestFailure('AccessRestricted').error.message, '平台限制了目录请求，请稍后重试');
    expect(requestFailure('PaginationStalled').error.message, '歌单分页未完成，请重试');
  });
}
