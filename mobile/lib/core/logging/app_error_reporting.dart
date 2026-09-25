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
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      logger.record('platform', error);
      return true;
    };
    ErrorWidget.builder = (details) =>
        const Center(child: Text('页面暂时无法显示', textDirection: TextDirection.ltr));
  }
}
