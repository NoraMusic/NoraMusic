import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';

class SystemPermissionStatus {
  const SystemPermissionStatus({
    required this.notifications,
    required this.mediaNotification,
    required this.overlay,
    required this.background,
    required this.storage,
    required this.microphone,
  });

  final bool notifications;

  /// Whether the runtime notification permission and the media notification
  /// channel are both available for the lock-screen/system player.
  final bool mediaNotification;
  final bool overlay;
  final bool background;
  final bool storage;
  final bool microphone;

  factory SystemPermissionStatus.fromMap(Map<String, dynamic>? map) {
    bool value(String key) => map?[key] == true;

    return SystemPermissionStatus(
      notifications: value('notifications'),
      mediaNotification: value('mediaNotification'),
      overlay: value('overlay'),
      background: value('background'),
      storage: value('storage'),
      microphone: value('microphone'),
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

  /// Notification permission is required for the media notification on
  /// Android 13+. Request it from a user-initiated playback action so the
  /// foreground service can publish its media notification immediately.
  ///
  /// Permission handling must never prevent audio playback (for example in a
  /// test host or when the user has permanently denied the permission).
  Future<void> ensureNotificationPermission() async {
    try {
      final status = await permissionStatus().timeout(
        const Duration(seconds: 2),
      );
      if (!status.notifications) {
        // Wait for the user response so the foreground service is started
        // only after the notification can actually be published.
        await requestPermission('notifications')
            .timeout(const Duration(seconds: 15));
      }
    } catch (_) {
      // Notification permission is an enhancement; playback remains usable
      // when the platform channel is unavailable or the request is rejected.
    }
  }

  Future<void> ensureMicrophonePermission() async {
    try {
      final status = await permissionStatus().timeout(
        const Duration(seconds: 2),
      );
      if (!status.microphone) {
        await requestPermission('microphone').timeout(
          const Duration(seconds: 15),
        );
      }
    } catch (_) {
      rethrow;
    }
  }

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
