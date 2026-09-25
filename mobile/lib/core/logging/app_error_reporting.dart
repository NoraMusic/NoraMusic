import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class AppLogger {
  AppLogger({void Function(String message)? write})
    : _write = write ?? debugPrint;

  final void Function(String message) _write;

  void record(String phase, Object error) {
    // Exception messages can contain URLs, tokens or local paths.
    _write('NoraMusic $phase failed (${error.runtimeType})');
  }
}

class AppErrorReporting {
  static void install(AppLogger logger) {
    FlutterError.onError = (details) {
      logger.record('flutter', details.exception);
      // 调试构建保留完整堆栈便于真机排查;release 只记录类型,不泄露路径与凭据。
      if (kDebugMode) {
        debugPrintStack(
          label: 'NoraMusic flutter error: ${details.exception}',
          stackTrace: details.stack,
        );
      }
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      logger.record('platform', error);
      return true;
    };
    ErrorWidget.builder = (details) =>
        const Center(child: Text('页面暂时无法显示', textDirection: TextDirection.ltr));
  }
}
