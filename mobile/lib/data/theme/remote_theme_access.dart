import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';

final remoteThemeAccessProvider = Provider(
  (ref) => RemoteThemeAccess(ref.watch(cloudRepositoryProvider)),
);

class RemoteThemeAccess {
  RemoteThemeAccess(this.cloud);
  final CloudRepository cloud;

  Future<void> validate(Map<String, dynamic> metadata) async {
    final call = ServiceCall();
    try {
      await call.wait(cloud.ready);
      if (cloud.base.toString() != metadata['base']) {
        if (metadata['offlinePolicy'] == 'allow') return;
        throw const ServiceFailure('THEME_CONNECTION_REQUIRED');
      }
      final caps = object(
        await cloud.request(
          'GET',
          ['capabilities'],
          call,
          authenticated: false,
        ),
      );
      if (caps['serverInstanceId'] != metadata['instanceId']) {
        throw const ServiceFailure('THEME_SERVER_CHANGED');
      }
      final policy = object(caps['themes']);
      if (policy['enabled'] != true) {
        throw const ServiceFailure('THEMES_DISABLED');
      }
      metadata['offlinePolicy'] = policy['offlinePolicy'];
      metadata['access'] = policy['access'];
      await cloud.request(
        'POST',
        ['themes', 'validate-installed'],
        call,
        authenticated: policy['access'] != 'anonymous',
        body: {
          'id': metadata['serverThemeId'],
          'version': metadata['version'],
          'sha256': metadata['sha256'],
        },
      );
    } on ServiceFailure catch (error) {
      if (metadata['offlinePolicy'] == 'allow' &&
          const {
            'NETWORK_UNAVAILABLE',
            'TIMEOUT',
            'TLS_ERROR',
          }.contains(error.code)) {
        return;
      }
      rethrow;
    } finally {
      call.finish();
    }
  }
}
