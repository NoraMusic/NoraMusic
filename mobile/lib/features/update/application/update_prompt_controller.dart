import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/services/update_repository.dart';
import 'package:noramusic/core/services/download_progress.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// 协调启动时的更新检查，并记住用户明确忽略过的版本号。
/// 新版本发布后版本号自然不同，会重新具备提示资格。
final updatePromptProvider = Provider<UpdatePromptController>((ref) {
  return UpdatePromptController(
    cloud: ref.watch(cloudRepositoryProvider),
    persistence: ref.watch(libraryPersistenceProvider),
    repository: UpdateRepository(ref.watch(cloudRepositoryProvider)),
  );
});

/// 更新提示控制器：查询云端发布通道，过滤掉无更新或已被忽略的版本。
final class UpdatePromptController {
  /// 创建控制器；[repository] 负责实际的版本查询与下载安装。
  UpdatePromptController({
    required this.cloud,
    required this.persistence,
    required this.repository,
  });

  /// 持久化键：保存用户已忽略的更新版本。
  static const stateKey = 'update-prompt';

  final CloudRepository cloud;
  final LibraryPersistence persistence;
  final UpdateRepository repository;
  Future<Map<String, dynamic>?>? _inFlight;

  /// 检查可用更新：并发调用复用同一个进行中的请求，
  /// 避免启动路径上重复发起版本查询。
  Future<Map<String, dynamic>?> check() {
    final current = _inFlight;
    if (current != null) return current;
    final future = _check();
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  /// 实际查询逻辑：仅当发现新版本且用户未忽略该版本时返回发布详情，
  /// 其余情况（未配置服务器 / 已最新 / 已忽略）返回 null。
  Future<Map<String, dynamic>?> _check() async {
    ServiceCall? call;
    try {
      await cloud.ready;
      // 更新通道优先为编译期配置的 ShipHub，其次是已配置的自建云服务器；
      // 两者都不可用时，启动流程仍可正常使用，只是不提示更新。
      if (cloud.base == null && !repository.usesShipHub) return null;
      call = ServiceCall(timeout: const Duration(seconds: 12));
      final result = await repository.check(call);
      if (result['available'] == false || result['upToDate'] == true) {
        return null;
      }
      final version = result['version'];
      if (version is! String || version.trim().isEmpty) return null;
      final dismissed = persistence.read(stateKey)?['dismissedVersion'];
      // 强制更新不受“已忽略版本”影响。
      if (dismissed == version && result['forceUpdate'] != true) return null;
      return result;
    } on ServiceFailure {
      // 启动检查尽力而为即可；手动检查仍会向用户暴露错误。
      return null;
    } catch (_) {
      return null;
    } finally {
      call?.finish();
    }
  }

  /// 记录用户已忽略的版本，持久化后同版本不再提示。
  Future<void> dismiss(String version) async {
    await persistence.write(stateKey, {'dismissedVersion': version});
  }

  /// 下载发布包并触发安装；安装阶段先补发一次满进度的
  /// [DownloadPhase.installing] 回调，让 UI 能区分下载完成与安装中。
  Future<void> downloadAndInstall(
    Map<String, dynamic> release,
    ServiceCall call,
    {DownloadProgressCallback? onProgress}
  ) async {
    final path = await repository.download(release, call, onProgress: onProgress);
    onProgress?.call(DownloadProgress(
      receivedBytes: release['sizeBytes'] as int,
      totalBytes: release['sizeBytes'] as int,
      phase: DownloadPhase.installing,
    ));
    await repository.install(path, call);
  }
}
