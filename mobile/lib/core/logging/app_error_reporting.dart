import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:noramusic/core/debug/logarte_debug.dart';

class AppLogger {
  AppLogger({void Function(String message)? write})
    : _write = write ?? debugPrint;

  final void Function(String message) _write;
  final ValueNotifier<List<String>> _debugEntries = ValueNotifier(const []);

  ValueListenable<List<String>> get debugEntries => _debugEntries;

  void clearDebugEntries() => _debugEntries.value = const [];

  void record(String phase, Object error) {
    // Exception messages can contain URLs, tokens or local paths.
    final message = 'NoraMusic $phase failed (${error.runtimeType})';
    _write(message);
    logarteMessage(message);
    if (kDebugMode) {
      final now = DateTime.now();
      final time =
          '${now.hour.toString().padLeft(2, '0')}:'
          '${now.minute.toString().padLeft(2, '0')}:'
          '${now.second.toString().padLeft(2, '0')}';
      _debugEntries.value = [
        ..._debugEntries.value.skip(
          _debugEntries.value.length > 99 ? _debugEntries.value.length - 99 : 0,
        ),
        '$time $message',
      ];
    }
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
