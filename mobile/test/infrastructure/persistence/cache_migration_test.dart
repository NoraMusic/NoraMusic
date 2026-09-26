import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

void main() {
  test(
    'version 1 upgrade creates cache without deleting source records',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'nora-cache-migration-',
      );
      final file = File('${directory.path}/test.sqlite');
      final old = AppDatabase.forTesting(NativeDatabase(file));
      await old.customStatement(
        "INSERT INTO source_records (id, display_name, script_version, script_sha256, "
        "script_file_name, import_type, imported_at, runtime_status) "
        "VALUES ('fixture', 'fixture', '1', 'fixture-hash', 'fixture.js', 'localFile', 1, 'imported')",
      );
      await old.customStatement('DROP TABLE catalog_caches');
      await old.customStatement('PRAGMA user_version = 1');
      await old.close();
      final upgraded = AppDatabase.forTesting(NativeDatabase(file));
      try {
        expect(
          (await upgraded.select(upgraded.sourceRecords).get()).single.id,
          'fixture',
        );
        expect(await upgraded.select(upgraded.catalogCaches).get(), isEmpty);
        final version = await upgraded
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(version.read<int>('user_version'), 2);
      } finally {
        await upgraded.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
