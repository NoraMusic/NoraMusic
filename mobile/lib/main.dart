import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/app/app.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';

Future<void> main() {
  final logger = AppLogger();
  return _runApp(logger);
}

Future<void> _runApp(AppLogger logger) async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    AppErrorReporting.install(logger);
    runApp(
      ProviderScope(
        child: NoraMusicApp(
          createContainer: () => AppContainer.create(logger: logger),
          onStartupError: (error, _) => logger.record('startup', error),
        ),
      ),
    );
  }, (error, _) => logger.record('unhandled', error));
}
