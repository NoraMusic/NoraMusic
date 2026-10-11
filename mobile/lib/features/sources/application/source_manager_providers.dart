import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/sources/application/source_manager_notifier.dart';
import 'package:noramusic/features/sources/application/source_manager_state.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/infrastructure/lx/file_picker_script_source.dart';
import 'package:noramusic/infrastructure/lx/online_script_source.dart';
import 'package:noramusic/infrastructure/lx/lx_runtime_providers.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// 平台文件选择器实现。
final scriptFileSourceProvider = Provider<ScriptFileSource>(
  (ref) => const FilePickerScriptSource(),
);
/// 在线（HTTPS）脚本下载源，下载过程写入诊断日志。
final onlineScriptSourceProvider = Provider<OnlineScriptSource>(
  (ref) => HttpsScriptSource(diagnostics: ref.watch(sourceDiagnosticsProvider)),
);

/// 导入编排器。
final sourceImporterProvider = Provider<SourceImporter>(
  (ref) => SourceImporter(
    fileSource: ref.watch(scriptFileSourceProvider),
    fileStore: ref.watch(scriptFileStoreProvider),
    recordStore: ref.watch(sourceRecordStoreProvider),
  ),
);

/// Riverpod 控制器：把纯逻辑的 [SourceManagerNotifier] 接到状态树，
/// 状态写入转发给 [state]，随容器释放而 dispose。
final class SourceManagerController extends Notifier<SourceManagerState> {
  /// 纯逻辑的音源管理器实例，供其他 provider 直接复用为解析运行时。
  late final SourceManagerNotifier manager;

  @override
  SourceManagerState build() {
    final notifier = SourceManagerNotifier(
      loadSelection: () async =>
          ref.read(libraryPersistenceProvider).read('source-selection'),
      saveSelection: (value) =>
          ref.read(libraryPersistenceProvider).write('source-selection', value),
      recordStore: ref.watch(sourceRecordStoreProvider),
      gateway: ref.watch(lxRuntimeGatewayProvider),
      importer: ref.watch(sourceImporterProvider),
      onlineSource: ref.watch(onlineScriptSourceProvider),
      fileStore: ref.watch(scriptFileStoreProvider),
      diagnostics: ref.watch(sourceDiagnosticsProvider),
    );
    notifier.onState = (next) => state = next;
    manager = notifier;
    ref.onDispose(notifier.dispose);
    // 首帧后再引导：订阅原生事件并加载记录，避免在 build 期间写 state。
    unawaited(Future.microtask(notifier.start));
    return notifier.state;
  }
}

/// 音源管理页状态的全局 provider。
final sourceManagerProvider =
    NotifierProvider<SourceManagerController, SourceManagerState>(
      SourceManagerController.new,
    );

/// 曲目 -> 可播放 URL 解析器，复用音源 Notifier 作为运行时。
final trackResolverProvider = Provider<TrackResolver>((ref) {
  final manager = ref.watch(sourceManagerProvider.notifier).manager;
  return TrackResolver(runtime: manager, ensureStarted: manager.ensureReady);
});
