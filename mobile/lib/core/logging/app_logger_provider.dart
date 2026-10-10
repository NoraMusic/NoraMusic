import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';

/// 全局日志器 provider；默认自建实例，main 启动时通过 override 注入共享实例。
final appLoggerProvider = Provider<AppLogger>((ref) => AppLogger());
