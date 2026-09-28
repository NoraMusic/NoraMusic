import 'package:flutter_riverpod/flutter_riverpod.dart';

/// AI 助手配置。P0 仅保存在会话内存中:密钥不落盘、不上传、不写入日志;
/// P2 接入时改为加密本地存储。
final class AiConfig {
  const AiConfig({
    this.provider = 'DeepSeek',
    this.apiKey = '',
    this.model = 'deepseek-chat',
  });

  /// 服务商名称(DeepSeek / OpenAI 兼容 / 硅基流动 / 自定义)。
  final String provider;

  /// 明文密钥只存在于内存中,UI 展示一律使用 [maskedKey]。
  final String apiKey;

  /// 模型名,默认 deepseek-chat。
  final String model;

  /// 是否已配置(填入了 API Key)。
  bool get configured => apiKey.trim().isNotEmpty;

  /// 掩码展示:仅保留前 3 位与后 2 位,其余以 * 代替。
  String get maskedKey {
    final key = apiKey.trim();
    if (key.isEmpty) return '';
    if (key.length <= 5) return '*' * key.length;
    return '${key.substring(0, 3)}${'*' * (key.length - 5)}'
        '${key.substring(key.length - 2)}';
  }

  AiConfig copyWith({String? provider, String? apiKey, String? model}) =>
      AiConfig(
        provider: provider ?? this.provider,
        apiKey: apiKey ?? this.apiKey,
        model: model ?? this.model,
      );
}

class AiConfigNotifier extends Notifier<AiConfig> {
  @override
  AiConfig build() => const AiConfig();

  /// 保存配置;仅写入会话内存态。
  void save({
    required String provider,
    required String apiKey,
    required String model,
  }) {
    state = AiConfig(
      provider: provider,
      apiKey: apiKey.trim(),
      model: model.trim().isEmpty ? 'deepseek-chat' : model.trim(),
    );
  }
}

final aiConfigProvider = NotifierProvider<AiConfigNotifier, AiConfig>(
  AiConfigNotifier.new,
);
