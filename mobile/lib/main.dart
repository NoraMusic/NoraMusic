import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/app/app.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/app/library_bootstrap.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/features/nas_backup/application/nas_backup_background.dart';
import 'package:noramusic/features/nas_backup/application/nas_backup.dart';

Future<void> main() {
  final logger = AppLogger();
  return _runApp(logger);
}

Future<void> _runApp(AppLogger logger) async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await initializeNasBackupScheduler();
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    // 边到边绘制 + 透明系统导航栏，让页面背景延伸到手势条区域，
    // 避免底部出现与页面背景不一致的系统白条。
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: Color(0x00000000),
        systemNavigationBarContrastEnforced: false,
      ),
    );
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
      LibraryBootstrap(
        builder: (persistence) => ProviderScope(
          overrides: [
            libraryPersistenceProvider.overrideWithValue(persistence),
            audioHandlerProvider.overrideWithValue(audioHandler),
            audioEffectSessionProvider.overrideWith(
              (ref) => audioHandler.audioSessionIds,
            ),
            audioEffectTrackProvider.overrideWith(
              (ref) => audioHandler.mediaItem.map((item) => item?.id).distinct(),
            ),
            appLoggerProvider.overrideWithValue(logger),
            playerLyricsLoaderProvider.overrideWith((ref) {
              final repository = ref.watch(musicCatalogRepositoryProvider);
              return (track, scope) => repository.lyrics(track, scope: scope);
            }),
            playerCommentsLoaderProvider.overrideWith((ref) {
              final repository = ref.watch(musicCatalogRepositoryProvider);
              return (track, scope, sort) =>
                  repository.comments(track, sort: sort, scope: scope);
            }),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              ref.read(sourceManagerProvider);
              ref.watch(audioEffectsProvider);
              ref.listen(nasBackupProvider, (_, next) {
                unawaited(syncNasBackupSchedule(next.config));
              }, fireImmediately: true);
              return NoraMusicApp(
                createContainer: () => AppContainer.create(logger: logger),
                onStartupError: (error, _) => logger.record('startup', error),
                enableDebugConsole: true,
              );
            },
          ),
        ),
      ),
    );
  }, (error, _) => logger.record('unhandled', error));
}
