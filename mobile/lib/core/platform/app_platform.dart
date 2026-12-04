import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Platform adapters depend on the actual host, independently of widget themes.
bool get isIOS => !kIsWeb && Platform.isIOS;
bool get isAndroid => !kIsWeb && Platform.isAndroid;

const iosMockCatalogEnabled = bool.fromEnvironment('NORA_IOS_MOCK_CATALOG');
