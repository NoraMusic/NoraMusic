import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/infrastructure/persistence/source_diagnostics_store.dart';

final sourceDiagnosticsProvider = Provider<SourceDiagnosticsService>((ref) {
  final store = SourceDiagnosticsStore();
  final service = SourceDiagnosticsService(load: store.load, save: store.save);
  unawaited(service.initialize());
  ref.onDispose(service.dispose);
  return service;
});

final sourceDiagnosticsCopyProvider = Provider<Future<void> Function(String)>(
  (ref) =>
      (text) => Clipboard.setData(ClipboardData(text: text)),
);
