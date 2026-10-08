import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/services/update_repository.dart';
import 'package:noramusic/core/services/download_progress.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// Coordinates the launch-time update check and remembers the version the user
/// explicitly dismissed. A new release naturally has a different version and
/// becomes eligible for prompting again.
final updatePromptProvider = Provider<UpdatePromptController>((ref) {
  return UpdatePromptController(
    cloud: ref.watch(cloudRepositoryProvider),
    persistence: ref.watch(libraryPersistenceProvider),
    repository: UpdateRepository(ref.watch(cloudRepositoryProvider)),
  );
});

final class UpdatePromptController {
  UpdatePromptController({
    required this.cloud,
    required this.persistence,
    required this.repository,
  });

  static const stateKey = 'update-prompt';

  final CloudRepository cloud;
  final LibraryPersistence persistence;
  final UpdateRepository repository;
  Future<Map<String, dynamic>?>? _inFlight;

  Future<Map<String, dynamic>?> check() {
    final current = _inFlight;
    if (current != null) return current;
    final future = _check();
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
  }

  Future<Map<String, dynamic>?> _check() async {
    ServiceCall? call;
    try {
      await cloud.ready;
      // The update channel is the configured self-hosted cloud server. Startup
      // remains usable when the user has not configured one or it is offline.
      if (cloud.base == null) return null;
      call = ServiceCall(timeout: const Duration(seconds: 12));
      final result = await repository.check(call);
      if (result['available'] == false || result['upToDate'] == true) {
        return null;
      }
      final version = result['version'];
      if (version is! String || version.trim().isEmpty) return null;
      final dismissed = persistence.read(stateKey)?['dismissedVersion'];
      if (dismissed == version) return null;
      return result;
    } on ServiceFailure {
      // A launch check is best effort. Manual checking still surfaces errors.
      return null;
    } catch (_) {
      return null;
    } finally {
      call?.finish();
    }
  }

  Future<void> dismiss(String version) async {
    await persistence.write(stateKey, {'dismissedVersion': version});
  }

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
