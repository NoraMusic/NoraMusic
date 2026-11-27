import 'package:flutter/material.dart';
import 'package:noramusic/features/agent/presentation/agent_quick_action_chips.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 空状态 - 品牌引导区 + 示例指令网格
///
/// 助手对话流程的起点：会话还没有任何消息时展示，
/// 通过示例快捷指令引导用户发起第一轮对话。
class AgentEmptyState extends StatelessWidget {
  /// 创建空状态组件；[onQuickAction] 在点击快捷指令时直接发送该指令。
  const AgentEmptyState({
    super.key,
    required this.onQuickAction,
    required this.topPadding,
  });

  final double topPadding;

  /// 选中快捷指令后直接发送指令文本的回调。
  final void Function(String) onQuickAction;

  /// 内置的示例快捷指令，与 [AgentQuickActionChips] 的图标顺序对应。
  static const _quickActions = [
    '播放收藏的歌曲',
    '推荐热门音乐',
    '播放舒缓音乐',
    '播放最近常听',
    '暂停当前播放',
    '收藏当前歌曲',
  ];

  /// 渲染品牌光环、引导文案与快捷指令网格。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, topPadding + 48, 24, 24),
      child: Column(
        children: [
          // 品牌区：渐变光环 + sparkle 图标
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tokens.colors.accent, tokens.colors.accentPress],
              ),
              boxShadow: [
                BoxShadow(
                  color: tokens.colors.accent.withValues(alpha: 0.35),
                  blurRadius: 32,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Icon(
              Icons.auto_awesome,
              size: 32,
              color: tokens.colors.textOnAccent,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Nora Agent',
            style: TextStyle(
              color: tokens.colors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '告诉我你想听什么，播放、收藏、找歌都可以',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: tokens.colors.textSecondary,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 28),
          AgentQuickActionChips(
            actions: _quickActions,
            onSelect: onQuickAction,
          ),
        ],
      ),
    );
  }
}
