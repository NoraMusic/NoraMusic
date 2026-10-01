import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/assistant/presentation/ai_state.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

class _AiMsg {
  const _AiMsg({required this.me, required this.text});

  final bool me;
  final String text;
}

const _greeting = '你好！想听什么风格的歌，或者聊聊最近喜欢的歌手？';

const _demoReply = '这是演示回复，真实模型将在 P2 接入。生成中可取消。';

const _quickQuestions = ['推荐类似晴天风格的歌', '今天适合听什么', '给我讲讲叶惠美这张专辑'];

/// AI 助手页(/assistant):本地演示对话,真实模型 P2 接入。
/// 未配置 AI 服务时禁用发送并引导到 /assistant/settings;生成中可取消。
class AssistantPage extends ConsumerStatefulWidget {
  const AssistantPage({super.key, this.backFallback = '/profile'});

  final String backFallback;

  @override
  ConsumerState<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends ConsumerState<AssistantPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_AiMsg> _msgs = [const _AiMsg(me: false, text: _greeting)];
  Timer? _genTimer;
  bool _generating = false;

  @override
  void dispose() {
    _genTimer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _send([String? preset]) {
    if (!ref.read(aiConfigProvider).configured || _generating) return;
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty) return;
    _input.clear();
    setState(() {
      _msgs.add(_AiMsg(me: true, text: text));
      _generating = true;
    });
    _scrollBottom();
    _genTimer?.cancel();
    _genTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() {
        _msgs.add(const _AiMsg(me: false, text: _demoReply));
        _generating = false;
      });
      _scrollBottom();
    });
  }

  void _cancelGeneration() {
    _genTimer?.cancel();
    _genTimer = null;
    if (!_generating) return;
    setState(() {
      _generating = false;
      _msgs.add(const _AiMsg(me: false, text: '已取消生成'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final configured = ref.watch(aiConfigProvider).configured;
    final canSend = configured && !_generating;
    return Scaffold(
      body: NoraPageBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                child: SubPageTop(
                  title: 'AI 助手',
                  backFallback: widget.backFallback,
                  trailing: IconButton(
                    tooltip: 'AI 设置',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => context.push('/assistant/settings'),
                    icon: Icon(
                      Icons.settings_outlined,
                      size: 20,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                  children: [
                    _introCard(tokens),
                    if (!configured) ...[
                      const SizedBox(height: 10),
                      NoticeBar(
                        kind: NoticeBarKind.warn,
                        text: '未配置 AI 服务',
                        trailing: GestureDetector(
                          onTap: () => context.push('/assistant/settings'),
                          child: Text(
                            '去设置 ›',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.colors.warning,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    for (final msg in _msgs) _bubble(tokens, msg),
                    if (_generating) _generatingRow(tokens),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final q in _quickQuestions) _quickChip(tokens, q),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 178),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: tokens.colors.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: tokens.colors.hairline),
                        ),
                        child: TextField(
                          controller: _input,
                          onSubmitted: (_) => _send(),
                          style: TextStyle(
                            fontSize: 13.5,
                            color: tokens.colors.textPrimary,
                          ),
                          cursorColor: tokens.colors.accent,
                          decoration: InputDecoration(
                            hintText: '问点什么…',
                            hintStyle: TextStyle(
                              fontSize: 13.5,
                              color: tokens.colors.textSecondary,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 11,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: '发送',
                      child: GestureDetector(
                        onTap: canSend ? () => _send() : null,
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            gradient: canSend
                                ? LinearGradient(
                                    colors: [tokens.colors.accent, tokens.colors.accent],
                                  )
                                : null,
                            color: canSend ? null : tokens.colors.surfaceVariant,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.send_rounded,
                            size: 17,
                            color: canSend ? Colors.white : tokens.colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _introCard(NoraThemeTokens tokens) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            tokens.colors.accent.withValues(alpha: 0.13),
            tokens.colors.accent.withValues(alpha: 0.07),
          ],
        ),
        borderRadius: BorderRadius.circular(tokens.shape.md),
        border: Border.all(color: tokens.colors.accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              '我是你的音乐助手，可以回答音乐相关问题、解释推荐理由。当前为演示回复，真实模型准备中。',
              style: TextStyle(
                fontSize: 12.5,
                color: tokens.colors.textSecondary,
                height: 1.6,
              ),
            ),
          ),
          GestureDetector(
            onTap: () => context.push('/assistant/tools'),
            child: Text(
              '能力边界 ›',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: tokens.colors.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickChip(NoraThemeTokens tokens, String q) {
    final enabled = ref.watch(aiConfigProvider).configured && !_generating;
    return Semantics(
      button: true,
      label: q,
      child: GestureDetector(
        onTap: enabled ? () => _send(q) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: tokens.colors.surfaceVariant,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            q,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: tokens.colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _generatingRow(NoraThemeTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _avatar(tokens, false),
          const SizedBox(width: 9),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: tokens.colors.surfaceVariant,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(16),
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
            ),
            child: Text(
              '生成中…',
              style: TextStyle(
                fontSize: 13.5,
                color: tokens.colors.textSecondary,
                height: 1.55,
              ),
            ),
          ),
          const SizedBox(width: 10),
          MiniPillButton(label: '取消', onPressed: _cancelGeneration),
        ],
      ),
    );
  }

  Widget _bubble(NoraThemeTokens tokens, _AiMsg msg) {
    final me = msg.me;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: me ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!me) ...[_avatar(tokens, false), const SizedBox(width: 9)],
          Flexible(
            child: Column(
              crossAxisAlignment: me
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
                  child: Text(
                    me ? '我' : 'AI',
                    style: TextStyle(fontSize: 10.5, color: tokens.colors.textSecondary),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    gradient: me
                        ? LinearGradient(
                            colors: [tokens.colors.accent, tokens.colors.accent],
                          )
                        : null,
                    color: me ? null : tokens.colors.surfaceVariant,
                    borderRadius: me
                        ? const BorderRadius.only(
                            topLeft: Radius.circular(16),
                            topRight: Radius.circular(4),
                            bottomLeft: Radius.circular(16),
                            bottomRight: Radius.circular(16),
                          )
                        : const BorderRadius.only(
                            topLeft: Radius.circular(4),
                            topRight: Radius.circular(16),
                            bottomLeft: Radius.circular(16),
                            bottomRight: Radius.circular(16),
                          ),
                  ),
                  child: Text(
                    msg.text,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: me ? Colors.white : tokens.colors.textPrimary,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (me) ...[const SizedBox(width: 9), _avatar(tokens, true)],
        ],
      ),
    );
  }

  Widget _avatar(NoraThemeTokens tokens, bool me) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: me
              ? const [Color(0xFF64748B), Color(0xFF334155)]
              : [tokens.colors.accent, tokens.colors.accent],
        ),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        me ? '我' : 'AI',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// AI 设置页(/assistant/settings):服务商与接口配置。
/// 密钥掩码展示、测试与保存分离;P0 保存仅会话内生效。
class AssistantSettingsPage extends ConsumerStatefulWidget {
  const AssistantSettingsPage({super.key, this.backFallback = '/assistant'});

  final String backFallback;

  @override
  ConsumerState<AssistantSettingsPage> createState() =>
      _AssistantSettingsPageState();
}

class _AssistantSettingsPageState extends ConsumerState<AssistantSettingsPage> {
  static const _providers = ['DeepSeek', 'OpenAI 兼容', '硅基流动', '自定义'];

  late final TextEditingController _key;
  late final TextEditingController _model;
  String _provider = 'DeepSeek';
  bool _obscure = true;
  bool _testing = false;
  Timer? _testTimer;

  @override
  void initState() {
    super.initState();
    final config = ref.read(aiConfigProvider);
    _provider = config.provider;
    _key = TextEditingController(text: config.maskedKey);
    _model = TextEditingController(text: config.model);
  }

  @override
  void dispose() {
    _testTimer?.cancel();
    _key.dispose();
    _model.dispose();
    super.dispose();
  }

  /// 输入框仍为已保存密钥的掩码时,保留原密钥,避免掩码被当成新密钥。
  String _resolvedKey(AiConfig config) {
    final entered = _key.text.trim();
    if (entered.isEmpty) return '';
    if (entered == config.maskedKey) return config.apiKey;
    return entered;
  }

  void _testConnection() {
    if (_testing) return;
    if (_resolvedKey(ref.read(aiConfigProvider)).isEmpty) return;
    setState(() => _testing = true);
    _testTimer?.cancel();
    _testTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() => _testing = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('P2 接入真实连通性测试')));
    });
  }

  void _save() {
    final config = ref.read(aiConfigProvider);
    final apiKey = _resolvedKey(config);
    ref
        .read(aiConfigProvider.notifier)
        .save(provider: _provider, apiKey: apiKey, model: _model.text);
    final saved = ref.read(aiConfigProvider);
    _key.value = TextEditingValue(
      text: saved.maskedKey,
      selection: TextSelection.collapsed(offset: saved.maskedKey.length),
    );
    setState(() {});
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('配置已保存')));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final canTest = _key.text.trim().isNotEmpty && !_testing;
    return SubPageScaffold(
      title: 'AI 设置',
      backFallback: widget.backFallback,
      trailing: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('服务商'),
          const SizedBox(height: 10),
          ChipSelector<String>(
            options: [for (final p in _providers) (p, p)],
            selected: _provider,
            onChanged: (v) => setState(() => _provider = v),
          ),
          const SizedBox(height: 18),
          const SectionTitle('接口配置'),
          const SizedBox(height: 10),
          _field(
            tokens,
            icon: Icons.key_outlined,
            controller: _key,
            hint: 'API Key',
            obscure: _obscure,
            onChanged: (_) => setState(() {}),
            trailing: IconButton(
              tooltip: _obscure ? '显示密钥' : '隐藏密钥',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 16,
                color: tokens.colors.textSecondary,
              ),
            ),
          ),
          _field(
            tokens,
            icon: Icons.memory_outlined,
            controller: _model,
            hint: '模型名',
          ),
          const NoticeBar(
            kind: NoticeBarKind.ok,
            icon: Icons.lock_outline,
            text: 'API Key 仅保存在本机会话内，不会上传或出现在日志中。',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: canTest ? _testConnection : null,
                  child: Text(_testing ? '测试中…' : '测试连接'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('保存配置'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field(
    NoraThemeTokens tokens, {
    required IconData icon,
    required TextEditingController controller,
    required String hint,
    bool obscure = false,
    ValueChanged<String>? onChanged,
    Widget? trailing,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.colors.hairline),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: tokens.colors.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: obscure,
              onChanged: onChanged,
              style: TextStyle(fontSize: 14, color: tokens.colors.textPrimary),
              cursorColor: tokens.colors.accent,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(fontSize: 14, color: tokens.colors.textSecondary),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// AI 工具设置页(/assistant/tools):能力边界说明,P0 仅展示。
class AssistantToolsPage extends StatelessWidget {
  const AssistantToolsPage({super.key, this.backFallback = '/assistant'});

  final String backFallback;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return SubPageScaffold(
      title: '能力边界',
      backFallback: backFallback,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('可以做的'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _toolRow(
                  tokens,
                  '音乐问答',
                  '歌手、专辑、曲风与背景知识',
                  const NoraBadge('可用', kind: NoraBadgeKind.ok),
                ),
                _toolRow(
                  tokens,
                  '推荐与解释',
                  '按描述推荐歌曲并说明理由',
                  const NoraBadge('可用', kind: NoraBadgeKind.ok),
                ),
                _toolRow(
                  tokens,
                  '歌词解读',
                  '解释歌词含义与创作背景',
                  const NoraBadge('开发中', kind: NoraBadgeKind.dev),
                  last: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('不会做的'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _toolRow(
                  tokens,
                  '自动操作播放器',
                  '不会替你播放、切歌或调音量',
                  const NoraBadge('明确禁用', kind: NoraBadgeKind.blocked),
                ),
                _toolRow(
                  tokens,
                  '自动创建歌单',
                  '推荐结果仅展示，需你手动收藏',
                  const NoraBadge('明确禁用', kind: NoraBadgeKind.blocked),
                ),
                _toolRow(
                  tokens,
                  '访问账号数据',
                  '不读取收藏、历史等私人数据',
                  const NoraBadge('明确禁用', kind: NoraBadgeKind.blocked),
                  last: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const NoticeBar(
            kind: NoticeBarKind.warn,
            text: 'AI 只提供建议，所有实际操作都由你确认后执行；对话内容不会用于训练。',
          ),
        ],
      ),
    );
  }

  Widget _toolRow(
    NoraThemeTokens tokens,
    String title,
    String desc,
    Widget badge, {
    bool last = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(bottom: BorderSide(color: tokens.colors.hairline)),
            ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: TextStyle(fontSize: 11.5, color: tokens.colors.textSecondary),
                ),
              ],
            ),
          ),
          badge,
        ],
      ),
    );
  }
}
