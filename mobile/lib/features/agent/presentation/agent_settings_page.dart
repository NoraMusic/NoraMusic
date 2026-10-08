import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/agent/application/agent_settings.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class AgentSettingsPage extends ConsumerStatefulWidget {
  const AgentSettingsPage({super.key});

  @override
  ConsumerState<AgentSettingsPage> createState() => _AgentSettingsPageState();
}

class _AgentSettingsPageState extends ConsumerState<AgentSettingsPage> {
  late final TextEditingController _baseUrl;
  late final TextEditingController _model;
  late final TextEditingController _apiKey;
  bool _clearKey = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(agentSettingsProvider).settings;
    _baseUrl = TextEditingController(text: settings.baseUrl);
    _model = TextEditingController(text: settings.model);
    _apiKey = TextEditingController();
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _model.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  Future<void> _save({bool test = false}) async {
    final notifier = ref.read(agentSettingsProvider.notifier);
    await notifier.setBaseUrl(_baseUrl.text);
    await notifier.setModel(_model.text);
    if (_apiKey.text.trim().isNotEmpty) {
      await notifier.saveApiKey(_apiKey.text);
    } else if (_clearKey) {
      await notifier.saveApiKey('');
    }
    if (test) await notifier.testConnection();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(agentSettingsProvider);
    final tokens = NoraTokens.of(context);
    return SubPageScaffold(
      title: 'Agent',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PanelCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: ToggleRow(
              title: '启用 Agent',
              description: '在应用内打开可拖动的音乐助手',
              value: state.settings.enabled,
              enabled: !state.saving,
              onChanged: (value) async {
                await ref.read(agentSettingsProvider.notifier).setEnabled(value);
                if (value && mounted && !state.settings.isConfigured) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('请先完成模型配置并测试连接')),
                  );
                }
              },
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('模型连接'),
          const SizedBox(height: 10),
          _Field(
            label: 'API Base URL',
            hint: 'https://example.com/v1',
            controller: _baseUrl,
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: 12),
          _Field(
            label: '模型名称',
            hint: '例如 gpt-4.1-mini',
            controller: _model,
          ),
          const SizedBox(height: 12),
          _Field(
            label: 'API Key',
            hint: state.apiKeyConfigured ? '已保存，留空保持不变' : '可选，局域网服务可留空',
            controller: _apiKey,
            obscureText: true,
            suffix: state.apiKeyConfigured
                ? IconButton(
                    tooltip: '清除 API Key',
                    icon: Icon(Icons.delete_outline, color: tokens.colors.textSecondary),
                    onPressed: () => setState(() => _clearKey = true),
                  )
                : null,
          ),
          const SizedBox(height: 14),
          Text(
            '请求使用 Responses API。输入和必要的歌曲信息会发送到上面的服务地址，API Key 只保存在本机安全存储。',
            style: TextStyle(color: tokens.colors.textSecondary, fontSize: 12, height: 1.45),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: state.saving || state.testing ? null : () => _save(),
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('保存配置'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: state.saving || state.testing ? null : () => _save(test: true),
                  icon: state.testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_tethering_outlined),
                  label: const Text('测试连接'),
                ),
              ),
            ],
          ),
          if (state.message case final message?) ...[
            const SizedBox(height: 12),
            NoticeBar(
              kind: state.connectionOk ? NoticeBarKind.ok : NoticeBarKind.warn,
              text: message,
            ),
          ],
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.hint,
    required this.controller,
    this.keyboardType,
    this.obscureText = false,
    this.suffix,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final bool obscureText;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      minLines: 1,
      maxLines: 1,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        suffixIcon: suffix,
        filled: true,
        fillColor: tokens.colors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.shape.md),
          borderSide: BorderSide(color: tokens.colors.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.shape.md),
          borderSide: BorderSide(color: tokens.colors.hairline),
        ),
      ),
    );
  }
}
