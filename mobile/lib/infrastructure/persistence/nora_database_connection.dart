import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:path_provider/path_provider.dart';

QueryExecutor openNoraDatabase(String name, {Directory? directory}) =>
    driftDatabase(
      name: name,
      native: directory != null
          ? DriftNativeOptions(databaseDirectory: () async => directory)
          : isIOS
          ? const DriftNativeOptions(
              databaseDirectory: getApplicationSupportDirectory,
            )
          : null,
    );
