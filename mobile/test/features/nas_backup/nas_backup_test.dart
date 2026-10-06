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
      share: 'Music',
      remoteRoot: 'NoraMusic',
      username: 'backup',
      domain: 'WORKGROUP',
      autoBackup: true,
    );
    final json = config.toJson();
    expect(json.containsKey('password'), isFalse);
    expect(NasBackupConfig.fromJson(json).toJson(), json);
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
}
