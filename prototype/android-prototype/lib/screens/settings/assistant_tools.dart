import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class AssistantToolsScreen extends StatelessWidget {
  const AssistantToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('能力边界'),
        const SectionTitle('可以做的'),
        const SizedBox(height: 10),
        RiseIn(
          index: 0,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _row(
                  '音乐问答',
                  '歌手、专辑、曲风与背景知识',
                  const AppBadge('可用', kind: 'ok'),
                  tap: true,
                ),
                _row(
                  '推荐与解释',
                  '按描述推荐歌曲并说明理由',
                  const AppBadge('可用', kind: 'ok'),
                  tap: true,
                ),
                _row(
                  '歌词解读',
                  '解释歌词含义与创作背景',
                  const AppBadge('开发中', kind: 'dev'),
                  tap: true,
                  last: true,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('不会做的'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: const [
                _Row2('自动操作播放器', '不会替你播放、切歌或调音量'),
                _Row2('自动创建歌单', '推荐结果仅展示,需你手动收藏'),
                _Row2('访问账号数据', '不读取收藏、历史等私人数据', last: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        RiseIn(
          index: 2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: C.warn.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(kRadiusS),
              border: Border.all(color: C.warn.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                AppSvg(
                  '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
                  size: 15,
                  color: C.warn,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'AI 只提供建议,所有实际操作都由你确认后执行;对话内容不会用于训练。',
                    style: ts(12, color: C.text2, height: 1.55),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(
    String t,
    String d,
    Widget badge, {
    bool tap = false,
    bool last = false,
  }) {
    return Pressable(
      onTap: tap ? () => toast('直接在本页对话中使用') : () {},
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: last
            ? null
            : BoxDecoration(
                border: Border(bottom: BorderSide(color: C.surfaceBorder)),
              ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t, style: ts(14.5, w: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(d, style: ts(11.5, color: C.text2)),
                ],
              ),
            ),
            badge,
          ],
        ),
      ),
    );
  }
}

class _Row2 extends StatelessWidget {
  final String t;
  final String d;
  final bool last;
  const _Row2(this.t, this.d, {this.last = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(bottom: BorderSide(color: C.surfaceBorder)),
            ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: ts(14.5, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(d, style: ts(11.5, color: C.text2)),
              ],
            ),
          ),
          const AppBadge('暂未开放,明确禁用'),
        ],
      ),
    );
  }
}
