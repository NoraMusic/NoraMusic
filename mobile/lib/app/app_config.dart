class AppConfig {
  const AppConfig({required this.environment, this.cloudBaseUrl});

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
