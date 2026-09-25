import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/app/app_config.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';

class AppContainer {
  const AppContainer({required this.config, required this.logger});

  factory AppContainer.create({AppLogger? logger}) => AppContainer(
    config: AppConfig.fromEnvironment(),
    logger: logger ?? AppLogger(),
  );

  final AppConfig config;
  final AppLogger logger;
}

final appContainerProvider = Provider<AppContainer>(
  (ref) => throw StateError('AppContainer has not been initialized'),
);
