import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/app/app_config.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';

/// 应用依赖容器：聚合全局配置与日志器，经 [appContainerProvider] 注入整个应用。
class AppContainer {
  /// 显式创建依赖容器。
  const AppContainer({required this.config, required this.logger});

  /// 按编译期环境构建容器；未传入日志器时创建默认 [AppLogger]。
  factory AppContainer.create({AppLogger? logger}) => AppContainer(
    config: AppConfig.fromEnvironment(),
    logger: logger ?? AppLogger(),
  );

  final AppConfig config;
  final AppLogger logger;
}

/// 全局依赖容器 provider；必须由根组件 override 后使用，否则读取即报未初始化错误。
final appContainerProvider = Provider<AppContainer>(
  (ref) => throw StateError('AppContainer has not been initialized'),
);
