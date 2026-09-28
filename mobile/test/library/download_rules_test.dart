import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

import '../support/catalog_test_doubles.dart';

void main() {
  test('all tokens render once and invalid path characters are contained', () {
    final track = fakeTrack(title: 'A/B:%s');
    final name = renderDownloadName(
      '%u - %t - %s - %a - %q - %d',
      track,
      source: 'kw',
      quality: 'flac',
      date: DateTime(2026, 9, 27),
    );
    expect(name, 'kw - A_B_%s - 测试作者 - 未知专辑 - flac - 2026-09-27');
    expect(() => validateDownloadPattern('%x'), throwsFormatException);
    expect(() => validateDownloadPattern('   '), throwsFormatException);
    expect(
      utf8
          .encode(
            renderDownloadName(
              List.filled(50, '%t').join(),
              track,
              source: 'kw',
              quality: '320k',
              date: DateTime(2026),
            ),
          )
          .length,
      lessThanOrEqualTo(180),
    );
  });

  test(
    'rules round-trip, settings persist and legacy task gets defaults',
    () async {
      final persistence = LibraryPersistence();
      final container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      final updated = const DownloadRules().copyWith(
        namePattern: '%s - %t',
        lyricFormat: '标准LRC歌词',
        cover: false,
      );
      container.read(downloadRulesProvider.notifier).update(updated);
      await persistence.flush();
      expect(
        container.read(downloadRulesProvider).rules.toJson(),
        updated.toJson(),
      );
      container.dispose();

      final next = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      expect(next.read(downloadRulesProvider).rules.toJson(), updated.toJson());
      next.dispose();
      expect(
        StoredDownload.fromJson({
          'id': 'legacy',
          'track': storeLibraryTrack(fakeTrack()),
          'status': 'failed',
          'message': '旧任务',
        }).rules.toJson(),
        const DownloadRules().toJson(),
      );
      persistence.dispose();
    },
  );

  test('task snapshot remains unchanged when preference changes', () {
    final first = const DownloadRules();
    final changed = first.copyWith(namePattern: '%a - %t', lyrics: false);
    final task = StoredDownload(
      id: 'download-1',
      track: fakeTrack(),
      status: 'queued',
      message: '等待下载',
      rules: first,
      createdAt: DateTime(2026, 9, 27),
    );
    expect(StoredDownload.fromJson(task.toJson()).rules.namePattern, '%t - %s');
    expect(changed.namePattern, '%a - %t');
  });
}
