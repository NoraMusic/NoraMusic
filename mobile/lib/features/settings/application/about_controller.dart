import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';

class AppVersionInfo {
  const AppVersionInfo(this.version, this.buildNumber);
  final String version;
  final String buildNumber;
}

class AboutRepository {
  const AboutRepository();
  static const channel = MethodChannel('noramusic/system');

  Future<AppVersionInfo> load(ServiceCall call) async {
    final result = await call.wait(
      channel.invokeMapMethod<String, dynamic>('appInfo'),
    );
    if (result?['version'] is! String || result?['buildNumber'] is! String) {
      throw const ServiceFailure('INVALID_RESPONSE');
    }
    return AppVersionInfo(
      result!['version'] as String,
      result['buildNumber'] as String,
    );
  }

  Future<void> openProject(bool feedback, ServiceCall call) => call.wait(
    channel.invokeMethod<void>('openProjectPage', {
      'page': feedback ? 'feedback' : 'project',
    }),
  );
}

final aboutRepositoryProvider = Provider((ref) => const AboutRepository());
final appVersionProvider = FutureProvider.autoDispose<AppVersionInfo>((
  ref,
) async {
  final call = ServiceCall(timeout: const Duration(seconds: 5));
  ref.onDispose(call.cancel);
  try {
    return await ref.read(aboutRepositoryProvider).load(call);
  } finally {
    call.finish();
  }
});
