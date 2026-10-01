import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';

class SystemPermissionStatus {
  const SystemPermissionStatus({
    required this.notifications,
    required this.overlay,
    required this.background,
    required this.storage,
  });

  final bool notifications;
  final bool overlay;
  final bool background;
  final bool storage;

  factory SystemPermissionStatus.fromMap(Map<String, dynamic>? map) {
    bool value(String key) => map?[key] == true;

    return SystemPermissionStatus(
      notifications: value('notifications'),
      overlay: value('overlay'),
      background: value('background'),
      storage: value('storage'),
    );
  }
}

class SystemRepository {
  const SystemRepository();
  static const _channel = MethodChannel('noramusic/system');

  Future<SystemPermissionStatus> permissionStatus() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'permissionStatus',
    );
    return SystemPermissionStatus.fromMap(result);
  }

  Future<void> requestPermission(String permission) => _channel
      .invokeMethod<void>('requestPermission', {'permission': permission});

  Future<void> shareText(String text, ServiceCall call) async {
    call.check();
    if (text.isEmpty || utf8.encode(text).length > 128 * 1024) {
      throw const ServiceFailure('SHARE_TOO_LARGE');
    }
    await call.wait(_channel.invokeMethod<void>('shareText', {'text': text}));
  }

  Future<void> exportDiagnostic(
    Map<String, dynamic> report,
    ServiceCall call,
  ) => shareText(const JsonEncoder.withIndent('  ').convert(report), call);
}

final systemRepositoryProvider = Provider<SystemRepository>(
  (ref) => const SystemRepository(),
);
