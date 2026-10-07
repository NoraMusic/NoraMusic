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

const nasBackupTaskName = 'noramusic.nas-backup.periodic';
const _nasBackupUniqueName = 'noramusic-nas-backup';

final nasBackupScheduleProvider = Provider<void>((ref) {
  ref.listen(nasBackupProvider.select((state) => state.config), (_, config) {
    unawaited(syncNasBackupSchedule(config));
  }, fireImmediately: true);
});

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

Future<void> initializeNasBackupScheduler() async {
  await Workmanager().initialize(nasBackupCallback);
}

Future<void> syncNasBackupSchedule(NasBackupConfig config) async {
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
