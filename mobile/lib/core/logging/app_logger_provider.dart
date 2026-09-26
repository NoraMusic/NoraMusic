import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';

final appLoggerProvider = Provider<AppLogger>((ref) => AppLogger());
