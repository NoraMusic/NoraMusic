import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

void main() {
  test('shows the actionable reason from catalog and source failures', () {
    expect(
      playbackFailureMessage(
        const CatalogException(
          AppError(
            code: ErrorCodes.accessRestricted,
            message: '平台限制访问',
            kind: AppErrorKind.network,
            retryable: false,
          ),
        ),
      ),
      '无法获取曲目详情：平台限制访问',
    );
    expect(
      playbackFailureMessage(
        const SourceException(
          AppError(
            code: ErrorCodes.noActiveSource,
            message: '没有激活的音源脚本',
            kind: AppErrorKind.unsupported,
            retryable: false,
          ),
        ),
      ),
      '音源未激活，请到“音源与插件”开启已导入的音源后重试',
    );
    expect(playbackFailureMessage(TimeoutException('secret')), contains('超时'));
  });
}
