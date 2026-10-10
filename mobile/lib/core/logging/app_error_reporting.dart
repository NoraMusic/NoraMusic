import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:noramusic/core/debug/logarte_debug.dart';

/// 应用级日志器：只记录阶段与错误类型，避免异常消息里的 URL、凭据或本地路径外泄；
/// debug 模式下额外保留最近 100 条供调试控制台展示。
class AppLogger {
  /// 创建日志器，默认输出到 debugPrint，可传入自定义输出函数。
  AppLogger({void Function(String message)? write})
    : _write = write ?? debugPrint;

  final void Function(String message) _write;
  final ValueNotifier<List<String>> _debugEntries = ValueNotifier(const []);

  /// debug 模式下最近错误日志的可监听视图。
  ValueListenable<List<String>> get debugEntries => _debugEntries;

  /// 清空调试控制台缓存的日志条目。
  void clearDebugEntries() => _debugEntries.value = const [];

  /// 记录某个阶段的错误：输出脱敏消息，并在 debug 模式下追加带时间戳的缓存条目。
  void record(String phase, Object error) {
    // 异常消息可能包含 URL、Token 或本地路径，只记录错误类型，不记录原文。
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

/// 全局错误上报入口：把 Flutter 框架错误与平台 Isolate 错误统一接入 [AppLogger]。
class AppErrorReporting {
  /// 安装 FlutterError、PlatformDispatcher 与 ErrorWidget 的处理器。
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
