import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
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

final iosLxTestScriptProvider =
    FutureProvider<({Uint8List bytes, String hash})>((ref) async {
      final asset = await rootBundle.load(iosLxTestScriptAsset);
      final bytes = asset.buffer.asUint8List(
        asset.offsetInBytes,
        asset.lengthInBytes,
      );
      return (bytes: bytes, hash: sha256.convert(bytes).toString());
    });

Future<String?> saveIosLxTestScript(Uint8List bytes) =>
    FilePicker.platform.saveFile(fileName: 'nora-lx-test.js', bytes: bytes);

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
      loadDismissedUpdates: () async =>
          ref.read(libraryPersistenceProvider).read('source-update-dismissed'),
      saveDismissedUpdates: (value) => ref
          .read(libraryPersistenceProvider)
          .write('source-update-dismissed', value),
      recordStore: ref.watch(sourceRecordStoreProvider),
      gateway: ref.watch(lxRuntimeGatewayProvider),
      importer: ref.watch(sourceImporterProvider),
      onlineSource: ref.watch(onlineScriptSourceProvider),
      fileStore: ref.watch(scriptFileStoreProvider),
      diagnostics: ref.watch(sourceDiagnosticsProvider),
      serializeResolutions: isIOS,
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
