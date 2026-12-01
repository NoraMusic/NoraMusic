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

/// 在受保护 Zone 内完成系统 UI、播放服务与音乐库的初始化，再挂载根组件树；
/// 期间把播放会话、歌词/评论加载器等依赖通过 Provider override 注入。
Future<void> _runApp(AppLogger logger) async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await LiquidGlassShaders.ensureLoaded();
    } catch (error) {
      logger.record('liquid_glass', error);
    }
    if (!isIOS) {
      await initializeNasBackupScheduler();
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }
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
          builder: () => NoraAudioHandler(manageIosSession: isIOS),
          config: const AudioServiceConfig(
            androidNotificationChannelId: 'top.mynora.noramusic.playback',
            androidNotificationChannelName: 'NoraMusic 播放',
            // 保留暂停时的媒体通知，原生服务会独立释放唤醒锁。
            androidStopForegroundOnPause: false,
          ),
        );
    await audioHandler.configureSession();
    AppErrorReporting.install(logger);
    runApp(
      LibraryBootstrap(
        logger: logger,
        builder: (persistence) => ProviderScope(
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
      ),
    );
  }, (error, _) => logger.record('unhandled', error));
}
