import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/agent/application/agent_settings.dart';
import 'package:noramusic/features/agent/presentation/agent_capabilities_page.dart';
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
  late final TextEditingController _asrBaseUrl;
  late final TextEditingController _asrModel;
  late final TextEditingController _ttsBaseUrl;
  late final TextEditingController _ttsModel;
  late final TextEditingController _ttsVoice;
  late final TextEditingController _asrApiKey;
  late final TextEditingController _ttsApiKey;
  bool _clearKey = false;
  bool _clearAsrKey = false;
  bool _clearTtsKey = false;
  bool _testingAsr = false;
  bool _testingTts = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(agentSettingsProvider).settings;
    _baseUrl = TextEditingController(text: settings.baseUrl);
    _model = TextEditingController(text: settings.model);
    _apiKey = TextEditingController();
    _asrBaseUrl = TextEditingController(text: settings.asrBaseUrl);
    _asrModel = TextEditingController(text: settings.asrModel);
    _ttsBaseUrl = TextEditingController(text: settings.ttsBaseUrl);
    _ttsModel = TextEditingController(text: settings.ttsModel);
    _ttsVoice = TextEditingController(text: settings.ttsVoice);
    _asrApiKey = TextEditingController();
    _ttsApiKey = TextEditingController();
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _model.dispose();
    _apiKey.dispose();
    _asrBaseUrl.dispose();
    _asrModel.dispose();
    _ttsBaseUrl.dispose();
    _ttsModel.dispose();
    _ttsVoice.dispose();
    _asrApiKey.dispose();
    _ttsApiKey.dispose();
    super.dispose();
  }

  Future<void> _save({bool test = false}) async {
    final notifier = ref.read(agentSettingsProvider.notifier);
    await notifier.setBaseUrl(_baseUrl.text);
    await notifier.setModel(_model.text);
    await notifier.setAsrBaseUrl(_asrBaseUrl.text);
    await notifier.setAsrModel(_asrModel.text);
    await notifier.setTtsBaseUrl(_ttsBaseUrl.text);
    await notifier.setTtsModel(_ttsModel.text);
    await notifier.setTtsVoice(_ttsVoice.text);
    if (_apiKey.text.trim().isNotEmpty) {
      await notifier.saveApiKey(_apiKey.text);
    } else if (_clearKey) {
      await notifier.saveApiKey('');
    }
    if (_asrApiKey.text.trim().isNotEmpty) {
      await notifier.saveAsrApiKey(_asrApiKey.text);
    } else if (_clearAsrKey) {
      await notifier.saveAsrApiKey('');
    }
    if (_ttsApiKey.text.trim().isNotEmpty) {
      await notifier.saveTtsApiKey(_ttsApiKey.text);
    } else if (_clearTtsKey) {
      await notifier.saveTtsApiKey('');
    }
    if (test) {
      await notifier.testConnection();
    } else if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('配置已保存')));
    }
  }

  Future<void> _saveAsr({bool test = false}) async {
    final notifier = ref.read(agentSettingsProvider.notifier);
    await notifier.setAsrBaseUrl(_asrBaseUrl.text);
    await notifier.setAsrModel(_asrModel.text);
    if (_asrApiKey.text.trim().isNotEmpty) {
      await notifier.saveAsrApiKey(_asrApiKey.text);
    } else if (_clearAsrKey) {
      await notifier.saveAsrApiKey('');
    }
    if (!mounted) return;
    if (test) {
      setState(() => _testingAsr = true);
      // TODO: 实际测试 ASR 连接
      await Future.delayed(const Duration(seconds: 1));
      if (mounted) setState(() => _testingAsr = false);
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('ASR 配置已保存')));
    }
  }

  Future<void> _saveTts({bool test = false}) async {
    final notifier = ref.read(agentSettingsProvider.notifier);
    await notifier.setTtsBaseUrl(_ttsBaseUrl.text);
    await notifier.setTtsModel(_ttsModel.text);
    await notifier.setTtsVoice(_ttsVoice.text);
    if (_ttsApiKey.text.trim().isNotEmpty) {
      await notifier.saveTtsApiKey(_ttsApiKey.text);
    } else if (_clearTtsKey) {
      await notifier.saveTtsApiKey('');
    }
    if (!mounted) return;
    if (test) {
      setState(() => _testingTts = true);
      // TODO: 实际测试 TTS 连接
      await Future.delayed(const Duration(seconds: 1));
      if (mounted) setState(() => _testingTts = false);
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('TTS 配置已保存')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(agentSettingsProvider);
    final tokens = NoraTokens.of(context);
    return SubPageScaffold(
      title: '智能助手',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (state.settings.isConfigured && state.connectionOk) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.colors.successSubtle,
                borderRadius: BorderRadius.circular(tokens.shape.lg),
                border: Border.all(
                  color: tokens.colors.success.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: tokens.colors.success,
                      borderRadius: BorderRadius.circular(tokens.shape.md),
                    ),
                    child: Icon(
                      Icons.check_circle_outline,
                      color: tokens.colors.textOnAccent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Agent 已就绪',
                          style: TextStyle(
                            color: tokens.colors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '可以开始使用音乐助手',
                          style: TextStyle(
                            color: tokens.colors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
          PanelCard(
            padding: const EdgeInsets.all(16),
            child: ToggleRow(
              title: '启用 Agent',
              description: '在应用左侧打开可拖动的音乐助手',
              value: state.settings.enabled,
              enabled: !state.saving,
              onChanged: (value) async {
                await ref
                    .read(agentSettingsProvider.notifier)
                    .setEnabled(value);
                if (value && context.mounted && !state.settings.isConfigured) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('请先完成模型配置并测试连接')),
                  );
                }
              },
            ),
          ),
          const SizedBox(height: 28),
          NoraSecondaryButton(
            label: '查看 Agent 能力',
            icon: Icons.auto_awesome_motion_outlined,
            fullWidth: true,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AgentCapabilitiesPage(),
                ),
              );
            },
          ),
          const SizedBox(height: 28),
          _SectionHeader(title: '模型连接', icon: Icons.psychology_outlined),
          const SizedBox(height: 12),
          _ServiceConfigCard(
            fields: [
              _FieldSpec(
                label: 'API Base URL',
                hint: 'https://api.deepseek.com',
                controller: _baseUrl,
                keyboardType: TextInputType.url,
              ),
              _FieldSpec(
                label: '模型名称',
                hint: 'deepseek-flash',
                controller: _model,
              ),
              _FieldSpec(
                label: 'API Key',
                hint: state.apiKeyConfigured ? '已保存，留空保持不变' : '可选，局域网服务可留空',
                controller: _apiKey,
                obscureText: true,
                clearTooltip: state.apiKeyConfigured ? '清除 API Key' : null,
                onClear: () => setState(() => _clearKey = true),
              ),
            ],
            note: '请求使用 Responses API。输入和必要的歌曲信息会发送到上面的服务地址，API Key 只存在本机安全存储。',
            testLabel: '测试连接',
            testIcon: Icons.wifi_tethering_outlined,
            saving: state.saving,
            testing: state.testing,
            onSave: () => _save(),
            onTest: () => _save(test: true),
            footer: switch (state.message) {
              final message? => NoticeBar(
                kind: state.connectionOk
                    ? NoticeBarKind.ok
                    : NoticeBarKind.warn,
                text: message,
              ),
              _ => null,
            },
          ),
          const SizedBox(height: 28),
          _SectionHeader(title: '语音识别（ASR）', icon: Icons.mic_outlined),
          const SizedBox(height: 12),
          _ServiceConfigCard(
            fields: [
              _FieldSpec(
                label: 'ASR API Base URL',
                hint: 'https://api.siliconflow.cn/v1/audio/transcriptions',
                controller: _asrBaseUrl,
                keyboardType: TextInputType.url,
              ),
              _FieldSpec(
                label: 'ASR 模型',
                hint: 'FunAudioLLM/SenseVoiceSmall',
                controller: _asrModel,
              ),
              _FieldSpec(
                label: 'ASR API Key',
                hint: state.asrApiKeyConfigured ? '已保存，留空保持不变' : '局域网服务可留空',
                controller: _asrApiKey,
                obscureText: true,
                clearTooltip: state.asrApiKeyConfigured
                    ? '清除 ASR API Key'
                    : null,
                onClear: () => setState(() => _clearAsrKey = true),
              ),
            ],
            note: '录音先在本机生成 WAV 格式，再发送到 ASR 服务。可以使用不同厂商或局域网网关，不依赖荣耀语音服务。',
            testLabel: '测试识别',
            testIcon: Icons.mic_outlined,
            testing: _testingAsr,
            onSave: () => _saveAsr(),
            onTest: () => _saveAsr(test: true),
          ),
          const SizedBox(height: 28),
          _SectionHeader(title: '语音合成（TTS）', icon: Icons.volume_up_outlined),
          const SizedBox(height: 12),
          _ServiceConfigCard(
            fields: [
              _FieldSpec(
                label: 'TTS API Base URL',
                hint: 'https://api.siliconflow.cn/v1/audio/speech',
                controller: _ttsBaseUrl,
                keyboardType: TextInputType.url,
              ),
              _FieldSpec(
                label: 'TTS 模型',
                hint: 'fnlp/MOSS-TTSD-v0.5',
                controller: _ttsModel,
              ),
              _FieldSpec(
                label: 'TTS 音色',
                hint: 'fnlp/MOSS-TTSD-v0.5:alex',
                controller: _ttsVoice,
              ),
              _FieldSpec(
                label: 'TTS API Key',
                hint: state.ttsApiKeyConfigured ? '已保存，留空保持不变' : '局域网服务可留空',
                controller: _ttsApiKey,
                obscureText: true,
                clearTooltip: state.ttsApiKeyConfigured
                    ? '清除 TTS API Key'
                    : null,
                onClear: () => setState(() => _clearTtsKey = true),
              ),
            ],
            note: '朗读文本会发送到 TTS 服务生成音频。可以使用不同厂商或局域网网关，不依赖荣耀语音服务。',
            testLabel: '测试朗读',
            testIcon: Icons.volume_up_outlined,
            testing: _testingTts,
            onSave: () => _saveTts(),
            onTest: () => _saveTts(test: true),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: tokens.colors.accentSubtle,
            borderRadius: BorderRadius.circular(tokens.shape.sm),
          ),
          child: Icon(icon, size: 18, color: tokens.colors.accent),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            color: tokens.colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }
}

/// 单个配置项的描述：标签、提示、控制器与可选的清除操作。
class _FieldSpec {
  const _FieldSpec({
    required this.label,
    required this.hint,
    required this.controller,
    this.keyboardType,
    this.obscureText = false,
    this.clearTooltip,
    this.onClear,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final bool obscureText;

  /// 非空时在输入框右侧显示清除按钮。
  final String? clearTooltip;
  final VoidCallback? onClear;
}

/// 服务配置卡片：一组输入框 + 说明条 + 保存/测试按钮，模型/ASR/TTS 三段共用。
class _ServiceConfigCard extends StatelessWidget {
  const _ServiceConfigCard({
    required this.fields,
    required this.note,
    required this.testLabel,
    required this.testIcon,
    required this.onSave,
    required this.onTest,
    this.saving = false,
    this.testing = false,
    this.footer,
  });

  final List<_FieldSpec> fields;
  final String note;
  final String testLabel;
  final IconData testIcon;
  final VoidCallback onSave;
  final VoidCallback onTest;
  final bool saving;
  final bool testing;

  /// 卡片底部附加内容（如连接测试结果）。
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final busy = saving || testing;
    return PanelCard(
      hoverable: false,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < fields.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            _LabeledField(spec: fields[i]),
          ],
          const SizedBox(height: 14),
          NoticeBar(kind: NoticeBarKind.info, text: note),
          const SizedBox(height: 16),
          NoraPrimaryButton(
            label: '保存配置',
            icon: Icons.save_outlined,
            fullWidth: true,
            loading: saving,
            onPressed: busy ? null : onSave,
          ),
          const SizedBox(height: 10),
          NoraSecondaryButton(
            label: testLabel,
            icon: testIcon,
            fullWidth: true,
            loading: testing,
            onPressed: busy ? null : onTest,
          ),
          if (footer != null) ...[const SizedBox(height: 12), footer!],
        ],
      ),
    );
  }
}

/// 带固定标签的输入框：标签在输入框上方，避免浮动标签在大字号下挤压内容。
class _LabeledField extends StatelessWidget {
  const _LabeledField({required this.spec});

  final _FieldSpec spec;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          spec.label,
          style: TextStyle(
            color: tokens.colors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: spec.controller,
          keyboardType: spec.keyboardType,
          obscureText: spec.obscureText,
          minLines: 1,
          maxLines: 1,
          style: TextStyle(color: tokens.colors.textPrimary, fontSize: 14),
          decoration: InputDecoration(
            hintText: spec.hint,
            hintStyle: TextStyle(
              color: tokens.colors.textTertiary,
              fontSize: 14,
            ),
            suffixIcon: spec.clearTooltip != null
                ? IconButton(
                    tooltip: spec.clearTooltip,
                    icon: Icon(
                      Icons.delete_outline,
                      color: tokens.colors.textSecondary,
                    ),
                    onPressed: spec.onClear,
                  )
                : null,
            filled: true,
            fillColor: tokens.colors.surfaceVariant.withValues(alpha: 0.3),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(tokens.shape.md),
              borderSide: BorderSide(color: tokens.colors.hairline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(tokens.shape.md),
              borderSide: BorderSide(color: tokens.colors.hairline),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(tokens.shape.md),
              borderSide: BorderSide(color: tokens.colors.accent, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
