/// 运行时配置：环境标识与云服务器地址，通过 --dart-define 在编译期注入。
class AppConfig {
  /// 显式创建一份配置实例。
  const AppConfig({required this.environment, this.cloudBaseUrl});

  /// 从编译期环境读取 NORA_ENV（默认 production）与 NORA_CLOUD_BASE_URL；
  /// 云地址未配置时 cloudBaseUrl 为 null。
  factory AppConfig.fromEnvironment() {
    const cloudUrl = String.fromEnvironment('NORA_CLOUD_BASE_URL');
    return AppConfig(
      environment: const String.fromEnvironment(
        'NORA_ENV',
        defaultValue: 'production',
      ),
      cloudBaseUrl: cloudUrl.isEmpty ? null : cloudUrl,
    );
  }

  final String environment;
  final String? cloudBaseUrl;
}
