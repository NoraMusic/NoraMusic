import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';

/// 应用版本信息，由原生系统通道返回，用于"关于"页展示。
class AppVersionInfo {
  /// 以版本号与构建号构造不可变版本信息。
  const AppVersionInfo(this.version, this.buildNumber);
  /// 语义化版本号（如 1.2.3）。
  final String version;
  /// 构建号，用于区分同一版本号下的不同打包。
  final String buildNumber;
}

/// "关于"页数据仓库：通过原生通道读取版本信息、打开项目或反馈页面。
class AboutRepository {
  /// 仓库无状态，允许常量构造以避免重复分配。
  const AboutRepository();
  /// 与原生侧约定的系统 MethodChannel。
  static const channel = MethodChannel('noramusic/system');

  /// 从原生通道加载版本信息；响应缺少合法字段时视为服务失败，
  /// 通过 [call] 支持超时与取消。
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

  /// 打开项目主页或反馈页；[feedback] 为 true 时跳转反馈页。
  Future<void> openProject(bool feedback, ServiceCall call) => call.wait(
    channel.invokeMethod<void>('openProjectPage', {
      'page': feedback ? 'feedback' : 'project',
    }),
  );
}

/// 全局单例的"关于"页仓库 provider。
final aboutRepositoryProvider = Provider((ref) => const AboutRepository());
/// 版本信息的自动释放异步 provider；离开页面时取消原生调用。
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
