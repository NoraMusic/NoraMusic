import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/nas_backup/application/nas_backup.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';
import 'package:noramusic/core/platform/app_platform.dart';

/// WorkManager 周期备份任务的名称，后台回调据此过滤自己负责的任务。
const nasBackupTaskName = 'noramusic.nas-backup.periodic';
/// WorkManager 内部唯一标识，注册与取消始终复用同一个名字，避免残留多个周期任务。
const _nasBackupUniqueName = 'noramusic-nas-backup';

/// 引导 provider：监听备份配置变化并同步 WorkManager 调度，本身不产生值。
final nasBackupScheduleProvider = Provider<void>((ref) {
  ref.listen(nasBackupProvider.select((state) => state.config), (_, config) {
    unawaited(syncNasBackupSchedule(config));
  }, fireImmediately: true);
});

/// WorkManager 后台入口：运行在独立 isolate，没有 provider 容器，
/// 需手动重建数据库、仓库与 SMB 客户端后执行一次增量备份，并把结果写回本地历史。
@pragma('vm:entry-point')
void nasBackupCallback() {
  Workmanager().executeTask((task, _) async {
    DartPluginRegistrant.ensureInitialized();
    if (task != nasBackupTaskName) return true;

    final persistence = LibraryPersistence(
      CloudStore(driftDatabase(name: 'nora_library')),
    );
    NasBackupRepository? repository;
    try {
      await persistence.initialize();
      repository = NasBackupRepository(persistence, const DeviceSecretStore());
      final config = repository.readConfig();
      if (!config.configured || !config.autoBackup) return true;
      final client = SmbNasStorageClient(config, await repository.password());
      try {
        await NasBackupRunner(
          directories: LocalAudioDirectories(
            downloads: () async {
              final root = await getApplicationDocumentsDirectory();
              return Directory(p.join(root.path, 'NoraMusic', 'downloads'));
            },
            cache: () async => getTemporaryDirectory().then(
              (root) =>
                  Directory(p.join(root.path, 'NoraMusic', 'audio-cache')),
            ),
          ),
          client: client,
          remoteRoot: config.remoteRoot,
        ).run(onProgress: (_) {}, check: () {});
        await repository.saveSuccess(DateTime.now());
        return true;
      } finally {
        await client.disconnect();
      }
    } catch (error, stack) {
      await repository?.saveFailure(nasFailureText(error));
      debugPrint('NAS automatic backup failed: $error\n$stack');
      return false;
    } finally {
      persistence.dispose();
    }
  });
}

/// 在主 isolate 启动时初始化 WorkManager，使后台备份回调可被系统调度。
Future<void> initializeNasBackupScheduler() async {
  await Workmanager().initialize(nasBackupCallback);
}

/// 按最新配置注册或取消周期备份任务。
/// 未启用自动备份或配置不完整时立即取消，避免旧调度继续触发备份；
/// “每天”选项通过 initialDelay 把首次执行逼近用户选择的时间，
/// 因为 WorkManager 的周期任务只能表达“最早多久后再运行”，无法指定精确时刻。
Future<void> syncNasBackupSchedule(NasBackupConfig config) async {
  if (isIOS) return;
  final workmanager = Workmanager();
  if (!config.autoBackup || !config.configured) {
    await workmanager.cancelByUniqueName(_nasBackupUniqueName);
    return;
  }
  await workmanager.registerPeriodicTask(
    _nasBackupUniqueName,
    nasBackupTaskName,
    frequency: config.backupInterval.duration,
    initialDelay: config.backupInterval == NasBackupInterval.daily
        ? dailyBackupInitialDelay(
            DateTime.now(),
            hour: config.dailyBackupHour,
            minute: config.dailyBackupMinute,
          )
        : null,
    constraints: Constraints(
      networkType: config.requireUnmetered
          ? NetworkType.unmetered
          : NetworkType.connected,
      requiresCharging: config.requireCharging,
    ),
    backoffPolicy: BackoffPolicy.exponential,
    backoffPolicyDelay: const Duration(minutes: 30),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    foregroundServiceConfig: ForegroundServiceConfig(
      notificationTitle: 'NoraMusic NAS 备份',
      notificationText: '正在备份已下载的音乐',
    ),
  );
}
