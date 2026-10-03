import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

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
                  style: TextStyle(
                    fontSize: 11.5,
                    color: tokens.colors.textSecondary,
                  ),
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
