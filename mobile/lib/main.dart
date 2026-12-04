import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/app/app.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/app/library_bootstrap.dart';
import 'package:noramusic/app/playback_session_lifecycle.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/data/cloud/sync_service.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/features/nas_backup/application/nas_backup_background.dart';
import 'package:noramusic/features/agent/application/agent_speech_service.dart';

/// 应用入口：创建全局日志器，并在错误保护区内启动整个应用。
Future<void> main() {
  final logger = AppLogger();
  return _runApp(logger);
}

/// 界面和系统播放动作共用同一个音频服务与曲库容器。
Future<void> _runApp(AppLogger logger) async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    final audioHandler = NoraAudioHandler(manageIosSession: isIOS);
    final audioReady = _initializeAudio(audioHandler);
    Future<ProviderContainer>? opening;
    Future<ProviderContainer> loadLibrary() => opening ??= () async {
      try {
        final persistence = await openLibrary(logger);
        return ProviderContainer(
          overrides: [
            libraryPersistenceProvider.overrideWithValue(persistence),
            audioHandlerProvider.overrideWithValue(audioHandler),
            audioEffectSessionProvider.overrideWith(
              (ref) => audioHandler.audioSessionIds,
            ),
            audioEffectTrackProvider.overrideWith(
              (ref) =>
                  audioHandler.mediaItem.map((item) => item?.id).distinct(),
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
        );
      } catch (_) {
        opening = null;
        rethrow;
      }
    }();

    Future<bool> resumeExternal({Future<bool> Function()? canStart}) async {
      try {
        await audioReady;
        final container = await loadLibrary();
        return await container
            .read(playerProvider.notifier)
            .resumeFromExternal(canStart: canStart);
      } catch (error) {
        logger.record('playback.resume', error);
        return false;
      }
    }

    audioHandler.restorePlayback = () => resumeExternal();
    const requests = MethodChannel('noramusic/playback_requests');
    requests.setMethodCallHandler((call) async {
      if (call.method != 'resume') throw MissingPluginException(call.method);
      final token = call.arguments as int?;
      return resumeExternal(
        canStart: token == null
            ? null
            : () async =>
                  await requests.invokeMethod<bool>('canResume', token) ??
                  false,
      );
    });
    await audioReady;
    unawaited(
      requests
          .invokeMethod<void>('ready')
          .onError<MissingPluginException>((_, _) {}),
    );

    try {
      await LiquidGlassShaders.ensureLoaded();
    } catch (error) {
      logger.record('liquid_glass', error);
    }
    if (!isIOS) {
      await initializeNasBackupScheduler();
    }
    AppErrorReporting.install(logger);
    runApp(
      LibraryBootstrap(
        load: loadLibrary,
        child: Consumer(
          builder: (context, ref, _) {
            // 常驻同步器：同步不应依赖用户是否打开设置页。
            ref.watch(syncNotifierProvider);
            ref.watch(audioEffectsProvider);
            ref.read(sourceManagerProvider);
            if (!isIOS) {
              ref.watch(nasBackupScheduleProvider);
              unawaited(ref.read(agentSpeechServiceProvider).warmUp());
            }
            return PlaybackSessionLifecycle(
              child: NoraMusicApp(
                createContainer: () => AppContainer.create(logger: logger),
                onStartupError: (error, _) => logger.record('startup', error),
                enableDebugConsole: true,
              ),
            );
          },
        ),
      ),
    );
  }, (error, _) => logger.record('unhandled', error));
}

Future<void> _initializeAudio(NoraAudioHandler handler) async {
  await AudioService.init<NoraAudioHandler>(
    builder: () => handler,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'top.mynora.noramusic.playback',
      androidNotificationChannelName: 'NoraMusic 播放',
      androidStopForegroundOnPause: false,
    ),
  );
  await handler.configureSession();
}
