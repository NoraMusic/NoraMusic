import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/app/app.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

Future<void> main() {
  final logger = AppLogger();
  return _runApp(logger);
}

Future<void> _runApp(AppLogger logger) async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    final NoraAudioHandler audioHandler =
        await AudioService.init<NoraAudioHandler>(
          builder: NoraAudioHandler.new,
          config: const AudioServiceConfig(
            androidNotificationChannelId: 'top.mynora.noramusic.playback',
            androidNotificationChannelName: 'NoraMusic 播放',
            androidStopForegroundOnPause: false,
          ),
        );
    await audioHandler.configureSession();
    AppErrorReporting.install(logger);
    runApp(
      ProviderScope(
        overrides: [
          audioHandlerProvider.overrideWithValue(audioHandler),
          appLoggerProvider.overrideWithValue(logger),
          playerLyricsLoaderProvider.overrideWith((ref) {
            final repository = ref.watch(musicCatalogRepositoryProvider);
            return (track, scope) => repository.lyrics(track, scope: scope);
          }),
          playerCommentsLoaderProvider.overrideWith((ref) {
            final repository = ref.watch(musicCatalogRepositoryProvider);
            return (track, scope) =>
                repository.comments(track, sort: CommentSort.hot, scope: scope);
          }),
        ],
        child: NoraMusicApp(
          createContainer: () => AppContainer.create(logger: logger),
          onStartupError: (error, _) => logger.record('startup', error),
        ),
      ),
    );
  }, (error, _) => logger.record('unhandled', error));
}
