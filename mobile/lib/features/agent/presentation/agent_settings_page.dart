import 'package:flutter/material.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/agent/application/agent_settings.dart';
import 'package:noramusic/features/agent/application/agent_speech_service.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';
import 'package:noramusic/features/agent/presentation/agent_capabilities_page.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 设置页：配置大模型连接、ASR/TTS 语音服务商，并提供启用开关、能力说明入口与连接测试。
class AgentSettingsPage extends ConsumerStatefulWidget {
  /// 创建智能助手设置页。
  const AgentSettingsPage({super.key});

  /// 创建设置页状态。
  @override
  ConsumerState<AgentSettingsPage> createState() => _AgentSettingsPageState();
}

/// 设置页状态：持有各输入框控制器与 ASR/TTS 服务商选择，负责保存配置和触发连接测试。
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
  late AgentSpeechProvider _asrProvider;
  late AgentSpeechProvider _ttsProvider;
  bool _clearKey = false;
  bool _clearAsrKey = false;
  bool _clearTtsKey = false;
  bool _testingAsr = false;
  bool _testingTts = false;

  /// 用当前已保存的配置初始化各输入框；API Key 不回显，仅按需填写新值。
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
    _asrProvider = settings.asrProvider;
    _ttsProvider = settings.ttsProvider;
  }

  /// 释放全部文本输入控制器。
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

  /// 保存模型连接与语音服务的全部配置；API Key 仅在填写新值或点击清除时更新。
  /// [test] 为 true 时保存后立即测试模型连接而非弹出保存成功提示。
  Future<void> _save({bool test = false}) async {
    final notifier = ref.read(agentSettingsProvider.notifier);
    await notifier.setBaseUrl(_baseUrl.text);
    await notifier.setModel(_model.text);
    await notifier.setAsrBaseUrl(_asrBaseUrl.text);
    await notifier.setAsrModel(_asrModel.text);
    await notifier.setAsrProvider(_asrProvider);
    await notifier.setTtsBaseUrl(_ttsBaseUrl.text);
    await notifier.setTtsModel(_ttsModel.text);
    await notifier.setTtsVoice(_ttsVoice.text);
    await notifier.setTtsProvider(_ttsProvider);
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

  /// 仅保存 ASR 语音识别配置；[test] 为 true 时保存后立即用内置测试音频验证识别效果。
  Future<void> _saveAsr({bool test = false}) async {
    final notifier = ref.read(agentSettingsProvider.notifier);
    await notifier.setAsrBaseUrl(_asrBaseUrl.text);
    await notifier.setAsrModel(_asrModel.text);
    await notifier.setAsrProvider(_asrProvider);
    if (_asrApiKey.text.trim().isNotEmpty) {
      await notifier.saveAsrApiKey(_asrApiKey.text);
    } else if (_clearAsrKey) {
      await notifier.saveAsrApiKey('');
    }
    if (!mounted) return;
    if (test) {
      setState(() => _testingAsr = true);
      try {
        final text = await ref
            .read(agentSpeechServiceProvider)
            .testAsrConnection();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                text == null || text.isEmpty
                    ? 'ASR 服务连接成功，但测试音频未识别到文字'
                    : 'ASR 测试成功：$text',
              ),
            ),
          );
        }
      } on AgentSpeechException catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.message)));
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('ASR 测试失败，请检查配置和网络后重试')));
        }
      } finally {
        if (mounted) setState(() => _testingAsr = false);
      }
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('ASR 配置已保存')));
    }
  }

  /// 仅保存 TTS 语音合成配置；[test] 为 true 时保存后立即合成并播放一段测试语音。
  Future<void> _saveTts({bool test = false}) async {
    final notifier = ref.read(agentSettingsProvider.notifier);
    await notifier.setTtsBaseUrl(_ttsBaseUrl.text);
    await notifier.setTtsModel(_ttsModel.text);
    await notifier.setTtsVoice(_ttsVoice.text);
    await notifier.setTtsProvider(_ttsProvider);
    if (_ttsApiKey.text.trim().isNotEmpty) {
      await notifier.saveTtsApiKey(_ttsApiKey.text);
    } else if (_clearTtsKey) {
      await notifier.saveTtsApiKey('');
    }
    if (!mounted) return;
    if (test) {
      setState(() => _testingTts = true);
      try {
        await ref.read(agentSpeechServiceProvider).testTtsConnection();
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('TTS 测试成功，已播放测试语音')));
        }
      } on AgentSpeechException catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.message)));
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('TTS 测试失败，请检查配置和网络后重试')));
        }
      } finally {
        if (mounted) setState(() => _testingTts = false);
      }
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('TTS 配置已保存')));
    }
  }

  /// 渲染设置页：就绪状态卡、启用开关、能力入口，以及模型连接 / ASR / TTS 三段配置。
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
                NoraCupertinoPageRoute<void>(
                  pageTitle: 'Agent 能力',
                  builder: (_) => const AgentCapabilitiesPage(),
                ),
              );
            },
          ),
          const SizedBox(height: 28),
          // 模型连接区块：配置对话大模型的 Base URL、模型名与 API Key，支持保存与连接测试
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
                clearTooltip: '清除 API Key',
                onClear: () {
                  _apiKey.clear();
                  setState(() => _clearKey = true);
                },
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
          if (!isIOS) ...[
            const SizedBox(height: 28),
            // 语音识别（ASR）区块：配置识别端点、模型与密钥。
            _SectionHeader(title: '语音识别（ASR）', icon: Icons.mic_outlined),
            const SizedBox(height: 12),
            _ServiceConfigCard(
              provider: _ProviderField(
                label: 'ASR 服务商',
                value: _asrProvider,
                onChanged: (value) {
                  if (value != null) setState(() => _asrProvider = value);
                },
              ),
              fields: [
                _FieldSpec(
                  label: 'ASR API Base URL',
                  hint: _asrBaseHint(_asrProvider),
                  controller: _asrBaseUrl,
                  keyboardType: TextInputType.url,
                ),
                _FieldSpec(
                  label: 'ASR 模型',
                  hint: _asrModelHint(_asrProvider),
                  controller: _asrModel,
                ),
                _FieldSpec(
                  label: 'ASR API Key',
                  hint: state.asrApiKeyConfigured ? '已保存，留空保持不变' : '局域网服务可留空',
                  controller: _asrApiKey,
                  obscureText: true,
                  clearTooltip: '清除 ASR API Key',
                  onClear: () {
                    _asrApiKey.clear();
                    setState(() => _clearAsrKey = true);
                  },
                ),
              ],
              note: _asrNote(_asrProvider),
              testLabel: '测试识别',
              testIcon: Icons.mic_outlined,
              testing: _testingAsr,
              onSave: () => _saveAsr(),
              onTest: () => _saveAsr(test: true),
            ),
          ],
          const SizedBox(height: 28),
          // 语音合成（TTS）区块：选择服务商（OpenAI 兼容 / 阿里云百炼 / MiniMax）并配置合成端点、模型、音色与密钥
          _SectionHeader(title: '语音合成（TTS）', icon: Icons.volume_up_outlined),
          const SizedBox(height: 12),
          _ServiceConfigCard(
            provider: _ProviderField(
              label: 'TTS 服务商',
              value: _ttsProvider,
              onChanged: (value) {
                if (value != null) setState(() => _ttsProvider = value);
              },
            ),
            fields: [
              _FieldSpec(
                label: 'TTS API Base URL',
                hint: _ttsBaseHint(_ttsProvider),
                controller: _ttsBaseUrl,
                keyboardType: TextInputType.url,
              ),
              _FieldSpec(
                label: 'TTS 模型',
                hint: _ttsModelHint(_ttsProvider),
                controller: _ttsModel,
              ),
              _FieldSpec(
                label: 'TTS 音色',
                hint: _ttsVoiceHint(_ttsProvider),
                controller: _ttsVoice,
              ),
              _FieldSpec(
                label: 'TTS API Key',
                hint: state.ttsApiKeyConfigured ? '已保存，留空保持不变' : '局域网服务可留空',
                controller: _ttsApiKey,
                obscureText: true,
                clearTooltip: '清除 TTS API Key',
                onClear: () {
                  _ttsApiKey.clear();
                  setState(() => _clearTtsKey = true);
                },
              ),
            ],
            note: _ttsNote(_ttsProvider),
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

/// 按 ASR 服务商返回推荐端点示例：OpenAI 兼容走 /audio/transcriptions，百炼走 multimodal-generation，MiniMax 走 speech_to_text。
String _asrBaseHint(AgentSpeechProvider provider) => switch (provider) {
  AgentSpeechProvider.openAiCompatible =>
    'https://api.siliconflow.cn/v1/audio/transcriptions',
  AgentSpeechProvider.bailian => 'https://{WorkspaceId}.cn-beijing.maas.aliyuncs.com/api/v1/services/aigc/multimodal-generation/generation',
  AgentSpeechProvider.minimax => 'https://api.minimax.cn/v1/speech_to_text',
};

/// 按 ASR 服务商返回默认模型名示例（SenseVoiceSmall / Qwen-Audio ASR / MiniMax asr-1.0）。
String _asrModelHint(AgentSpeechProvider provider) => switch (provider) {
  AgentSpeechProvider.openAiCompatible => 'FunAudioLLM/SenseVoiceSmall',
  AgentSpeechProvider.bailian => 'qwen-audio-3.1-asr-flash',
  AgentSpeechProvider.minimax => 'asr-1.0',
};

/// 说明所选 ASR 服务商的录音编码与请求方式，提示 Base URL 的填写要求。
String _asrNote(AgentSpeechProvider provider) => switch (provider) {
  AgentSpeechProvider.openAiCompatible =>
    '录音先在本机生成 WAV 格式，再以 OpenAI 兼容 multipart 请求发送。SiliconFlow 和局域网网关可以直接使用。',
  AgentSpeechProvider.bailian => '录音会编码成 WAV Data URL，调用百炼 multimodal-generation 接口。Base URL 请填完整 generation 地址。',
  AgentSpeechProvider.minimax =>
    '录音以 multipart 文件发送到 MiniMax speech_to_text 接口，模型通常填写 asr-1.0。',
};

/// 按 TTS 服务商返回推荐端点示例：OpenAI 兼容走 /audio/speech，百炼走 SpeechSynthesizer，MiniMax 走 t2a_v2。
String _ttsBaseHint(AgentSpeechProvider provider) => switch (provider) {
  AgentSpeechProvider.openAiCompatible =>
    'https://api.siliconflow.cn/v1/audio/speech',
  AgentSpeechProvider.bailian => 'https://{WorkspaceId}.cn-beijing.maas.aliyuncs.com/api/v1/services/audio/tts/SpeechSynthesizer',
  AgentSpeechProvider.minimax => 'https://api.minimax.cn/v1/t2a_v2',
};

/// 按 TTS 服务商返回默认合成模型名示例。
String _ttsModelHint(AgentSpeechProvider provider) => switch (provider) {
  AgentSpeechProvider.openAiCompatible => 'fnlp/MOSS-TTSD-v0.5',
  AgentSpeechProvider.bailian => 'qwen-audio-3.0-tts-flash',
  AgentSpeechProvider.minimax => 'speech-2.8-hd',
};

/// 按 TTS 服务商返回默认音色取值示例。
String _ttsVoiceHint(AgentSpeechProvider provider) => switch (provider) {
  AgentSpeechProvider.openAiCompatible => 'fnlp/MOSS-TTSD-v0.5:alex',
  AgentSpeechProvider.bailian => 'longanhuan_v3.6',
  AgentSpeechProvider.minimax => 'male-qn-qingse',
};

/// 说明所选 TTS 服务商的音频返回形式与应用侧的下载/解码播放流程。
String _ttsNote(AgentSpeechProvider provider) => switch (provider) {
  AgentSpeechProvider.openAiCompatible =>
    '朗读文本会发送到 OpenAI 兼容的 /audio/speech 接口并接收音频字节。',
  AgentSpeechProvider.bailian => '百炼会返回一个临时音频地址，应用会自动下载后播放。Qwen-Audio-TTS 和 CosyVoice 使用 SpeechSynthesizer 地址。',
  AgentSpeechProvider.minimax => 'MiniMax 返回十六进制音频数据，应用会自动解码为 MP3 后播放。',
};

/// 设置区块标题：图标 + 标题文字，用于模型连接 / ASR / TTS 各段之上。
class _SectionHeader extends StatelessWidget {
  /// 创建区块标题，[title] 为标题文字，[icon] 为左侧图标。
  const _SectionHeader({required this.title, required this.icon});

  /// 标题文字。
  final String title;
  /// 标题左侧的图标。
  final IconData icon;

  /// 渲染图标块与标题文本。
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
  /// 声明一个输入框的配置，供 _ServiceConfigCard 批量渲染。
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
  /// 创建配置卡片；[fields] 为输入项列表，[note] 为说明条文字，
  /// [onSave]/[onTest] 分别对应保存与连接测试，[saving]/[testing] 控制按钮 loading 与禁用。
  const _ServiceConfigCard({
    required this.fields,
    required this.note,
    required this.testLabel,
    required this.testIcon,
    required this.onSave,
    required this.onTest,
    this.provider,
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
  final Widget? provider;
  final bool saving;
  final bool testing;

  /// 卡片底部附加内容（如连接测试结果）。
  final Widget? footer;

  /// 依次渲染可选的服务商选择行、输入框列表、说明条、保存/测试按钮与底部附加内容。
  @override
  Widget build(BuildContext context) {
    final busy = saving || testing;
    return PanelCard(
      hoverable: false,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (provider != null) ...[provider!, const SizedBox(height: 14)],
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

/// 语音服务商选择行：下拉切换 ASR/TTS 使用的服务商，联动更新端点、模型等提示。
class _ProviderField extends StatelessWidget {
  /// 创建服务商选择行，[value] 为当前服务商，[onChanged] 在用户切换时回调。
  const _ProviderField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  /// 选择行上方的标签文字。
  final String label;
  /// 当前选中的语音服务商。
  final AgentSpeechProvider value;
  /// 服务商变更回调。
  final ValueChanged<AgentSpeechProvider?> onChanged;

  /// 渲染标签与服务商下拉框。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: tokens.colors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<AgentSpeechProvider>(
          initialValue: value,
          items: [
            for (final provider in AgentSpeechProvider.values)
              DropdownMenuItem(value: provider, child: Text(provider.label)),
          ],
          onChanged: onChanged,
          decoration: InputDecoration(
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

/// 带固定标签的输入框：标签在输入框上方，避免浮动标签在大字号下挤压内容。
class _LabeledField extends StatelessWidget {
  /// 按 [spec] 描述的标签、提示与控制器渲染单个配置输入框。
  const _LabeledField({required this.spec});

  /// 该输入框的配置描述。
  final _FieldSpec spec;

  /// 渲染标签文本与输入框，按需附加清除按钮。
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
