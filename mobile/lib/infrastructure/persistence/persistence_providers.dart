import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/repositories/source_record_store.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';
import 'package:noramusic/infrastructure/persistence/app_script_file_store.dart';
import 'package:noramusic/infrastructure/persistence/drift_source_record_store.dart';

/// 应用数据库单例，随容器释放。
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// 音源记录持久化入口。
final sourceRecordStoreProvider = Provider<SourceRecordStore>(
  (ref) => DriftSourceRecordStore(ref.watch(appDatabaseProvider)),
);

/// 脚本私有目录存取。
final scriptFileStoreProvider = Provider<ScriptFileStore>(
  (ref) => AppScriptFileStore(),
);
