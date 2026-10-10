import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/infrastructure/persistence/source_diagnostics_store.dart';

/// 音源诊断日志服务的全局 provider：绑定持久化仓库、异步初始化，
/// 并随 Riverpod 容器释放而销毁。
final sourceDiagnosticsProvider = Provider<SourceDiagnosticsService>((ref) {
  final store = SourceDiagnosticsStore();
  final service = SourceDiagnosticsService(load: store.load, save: store.save);
  unawaited(service.initialize());
  ref.onDispose(service.dispose);
  return service;
});

/// 把脱敏日志写入系统剪贴板的实现，抽成 provider 便于测试替换。
final sourceDiagnosticsCopyProvider = Provider<Future<void> Function(String)>(
  (ref) =>
      (text) => Clipboard.setData(ClipboardData(text: text)),
);
