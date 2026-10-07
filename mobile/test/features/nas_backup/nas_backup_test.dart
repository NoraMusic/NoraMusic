import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/nas_backup/application/nas_backup.dart';

void main() {
  group('NAS remote paths', () {
    test('normalizes separators and rejects traversal', () {
      expect(splitRemotePath(r'NoraMusic\files/album'), [
        'NoraMusic',
        'files',
        'album',
      ]);
      expect(
        () => splitRemotePath('NoraMusic/../private'),
        throwsA(isA<Object>()),
      );
      expect(
        () => splitRemotePath('NoraMusic/${String.fromCharCode(0)}file'),
        throwsA(isA<Object>()),
      );
    });

    test('joins and finds parent paths without escaping the share', () {
      expect(
        joinRemotePath('NoraMusic', 'files/song.mp3'),
        'NoraMusic/files/song.mp3',
      );
      expect(parentRemotePath('NoraMusic/files/song.mp3'), 'NoraMusic/files');
      expect(parentRemotePath('song.mp3'), '');
    });
  });

  test('NAS config round trips without a password field', () {
    const config = NasBackupConfig(
      host: '192.168.1.20',
      share: '家庭音乐',
      remoteShare: 'Music',
      remoteRoot: 'NoraMusic',
      username: 'backup',
      domain: 'WORKGROUP',
      autoBackup: true,
    );
    final json = config.toJson();
    expect(json.containsKey('password'), isFalse);
    expect(NasBackupConfig.fromJson(json).toJson(), json);
    expect(config.effectiveShare, 'Music');
  });

  test('legacy configs keep using the old share as the SMB share', () {
    final config = NasBackupConfig.fromJson({'host': 'nas', 'share': 'Music'});
    expect(config.effectiveShare, 'Music');
  });

  test('NAS config stores a selectable backup interval', () {
    const config = NasBackupConfig(
      host: '192.168.1.20',
      share: 'Music',
      autoBackup: true,
      backupInterval: NasBackupInterval.daily,
      dailyBackupHour: 23,
      dailyBackupMinute: 45,
    );
    final restored = NasBackupConfig.fromJson(config.toJson());
    expect(restored.backupInterval, NasBackupInterval.daily);
    expect(restored.dailyBackupHour, 23);
    expect(restored.dailyBackupMinute, 45);
    expect(
      NasBackupConfig.fromJson({'host': 'nas', 'share': 'Music'})
          .backupInterval,
      NasBackupInterval.everySixHours,
    );
  });

  test('daily backup delay points to the next selected time', () {
    final before = DateTime(2026, 10, 7, 1, 59, 30);
    expect(
      dailyBackupInitialDelay(before, hour: 2, minute: 0),
      const Duration(seconds: 30),
    );
    final after = DateTime(2026, 10, 7, 2, 0, 1);
    expect(
      dailyBackupInitialDelay(after, hour: 2, minute: 0),
      const Duration(hours: 23, minutes: 59, seconds: 59),
    );
  });

  test('manifest matching requires size, timestamp and digest', () {
    final modified = DateTime.utc(2026, 10, 6, 12, 30);
    final entry = {
      'sizeBytes': 42,
      'modifiedAt': modified.toIso8601String(),
      'sha256': 'abc',
    };
    expect(
      manifestEntryMatches(
        entry,
        sizeBytes: 42,
        modifiedAt: modified,
        sha256: 'abc',
      ),
      isTrue,
    );
    expect(
      manifestEntryMatches(
        entry,
        sizeBytes: 43,
        modifiedAt: modified,
        sha256: 'abc',
      ),
      isFalse,
    );
  });

  test('remote file planning is conservative for existing files', () {
    final modified = DateTime.utc(2026, 10, 6, 12, 30);
    final entry = {
      'sizeBytes': 42,
      'modifiedAt': modified.toIso8601String(),
      'sha256': 'abc',
    };
    expect(
      planRemoteFileAction(
        remoteExists: false,
        manifestEntry: null,
        sizeBytes: 42,
        modifiedAt: modified,
        sha256: 'abc',
      ),
      NasRemoteFileAction.upload,
    );
    expect(
      planRemoteFileAction(
        remoteExists: true,
        manifestEntry: null,
        sizeBytes: 42,
        modifiedAt: modified,
        sha256: 'abc',
      ),
      NasRemoteFileAction.skip,
    );
    expect(
      planRemoteFileAction(
        remoteExists: true,
        manifestEntry: entry,
        sizeBytes: 43,
        modifiedAt: modified,
        sha256: 'changed',
      ),
      NasRemoteFileAction.version,
    );
  });
}
