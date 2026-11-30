import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';

/// 系统各权限的当前授予状态快照。
class SystemPermissionStatus {
  /// 以各项权限布尔值构造状态。
  const SystemPermissionStatus({
    required this.notifications,
    required this.mediaNotification,
    required this.overlay,
    required this.background,
    required this.storage,
    required this.microphone,
  });

  final bool notifications;

  /// 运行时通知权限与媒体通知渠道是否同时可用，
  /// 即锁屏/系统播放器通知能否发出。
  final bool mediaNotification;
  final bool overlay;
  final bool background;
  final bool storage;
  final bool microphone;

  /// 从原生通道返回的 Map 解析状态；缺键按未授予处理。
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

/// 通过 `noramusic/system` 方法通道访问权限、分享等原生系统能力。
class SystemRepository {
  /// 无状态仓库，可直接常量构造。
  const SystemRepository();
  static const _channel = MethodChannel('noramusic/system');

  /// 查询全部系统权限的当前状态。
  Future<SystemPermissionStatus> permissionStatus() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'permissionStatus',
    );
    return SystemPermissionStatus.fromMap(result);
  }

  /// 主动向系统请求指定权限，等待用户答复。
  Future<void> requestPermission(String permission) => _channel
      .invokeMethod<void>('requestPermission', {'permission': permission});

  /// Android 13+ 发媒体通知需要先取得通知权限；在用户触发的播放动作里
  /// 请求它，前台服务才能立即发布媒体通知。
  ///
  /// 权限处理绝不能阻断播放（如测试宿主或用户已永久拒绝的场景）。
  Future<void> ensureNotificationPermission() async {
    if (isIOS) return;
    try {
      final status = await permissionStatus().timeout(
        const Duration(seconds: 2),
      );
      if (!status.notifications) {
        // 等待用户答复后再继续，确保前台服务启动时通知真的能发。
        await requestPermission('notifications')
            .timeout(const Duration(seconds: 15));
      }
    } catch (_) {
      // 通知权限只是体验增强；通道不可用或请求被拒时播放仍然可用。
    }
  }

  /// 确保录音权限可用（语音识别输入用）；失败直接上抛交由调用方提示。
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

  /// 调起系统分享面板发送文本；超过 128 KiB 直接拒绝。
  Future<void> shareText(String text, ServiceCall call) async {
    call.check();
    if (text.isEmpty || utf8.encode(text).length > 128 * 1024) {
      throw const ServiceFailure('SHARE_TOO_LARGE');
    }
    await call.wait(_channel.invokeMethod<void>('shareText', {'text': text}));
  }

  /// 把诊断报告格式化为缩进 JSON 后走分享通道导出。
  Future<void> exportDiagnostic(
    Map<String, dynamic> report,
    ServiceCall call,
  ) => shareText(const JsonEncoder.withIndent('  ').convert(report), call);
}

/// 系统能力访问的全局单例入口。
final systemRepositoryProvider = Provider<SystemRepository>(
  (ref) => const SystemRepository(),
);
