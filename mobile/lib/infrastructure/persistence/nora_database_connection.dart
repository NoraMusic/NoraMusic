import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:path_provider/path_provider.dart';

QueryExecutor openNoraDatabase(String name) => driftDatabase(
  name: name,
  native: isIOS
      ? const DriftNativeOptions(
          databaseDirectory: getApplicationSupportDirectory,
        )
      : null,
);
