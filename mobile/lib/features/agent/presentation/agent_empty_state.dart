import 'package:flutter/material.dart';
import 'package:noramusic/features/agent/presentation/agent_quick_action_chips.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 空状态 - 品牌引导区 + 示例指令网格
class AgentEmptyState extends StatelessWidget {
  const AgentEmptyState({super.key, required this.onQuickAction});

  final void Function(String) onQuickAction;

  static const _quickActions = [
    '播放收藏的歌曲',
    '推荐热门音乐',
    '播放舒缓音乐',
    '播放最近常听',
    '暂停当前播放',
    '收藏当前歌曲',
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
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
