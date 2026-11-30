import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Platform adapters depend on the actual host, independently of widget themes.
bool get isIOS => !kIsWeb && Platform.isIOS;

const iosMockCatalogEnabled = bool.fromEnvironment(
  'NORA_IOS_MOCK_CATALOG',
  defaultValue: kDebugMode,
);
