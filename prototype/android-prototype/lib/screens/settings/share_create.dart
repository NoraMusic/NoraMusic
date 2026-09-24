import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/dialog.dart';
import '../../widgets/toast.dart';

class ShareCreateScreen extends StatefulWidget {
  const ShareCreateScreen({super.key});

  @override
  State<ShareCreateScreen> createState() => _ShareCreateScreenState();
}

class _ShareCreateScreenState extends State<ShareCreateScreen> {
  int _type = 0;
  String _expire = '3 天';
  bool _hasActive = true;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('创建分享', trailing: const AppBadge('开发中', kind: 'dev')),
        const SectionTitle('分享内容'),
        const SizedBox(height: 10),
        RiseIn(
          index: 0,
          child: Row(
            children: [
              _typeCard(
                '单曲',
                '晴天 · 周杰伦',
                const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                '<path d="M9 18V6l12-3v12"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="15" r="3"/>',
                0,
              ),
              const SizedBox(width: 10),
              _typeCard(
                '歌单',
                '深夜电台 · 16 首',
                const [Color(0xFF0EA5E9), Color(0xFF34D399)],
                '<path d="M4 6h16M4 12h16M4 18h10"/>',
                1,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('有效期'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: Wrap(
            spacing: 8,
            children: [
              for (final s in ['1 天', '3 天', '7 天']) _chip(s),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('分享链接'),
        const SizedBox(height: 10),
        RiseIn(
          index: 2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(kRadiusM),
              border: Border.all(color: C.surfaceBorder),
            ),
            child: Row(
              children: [
                AppSvg(
                  '<path d="M10 13a5 5 0 0 0 7.5.5l3-3a5 5 0 0 0-7-7l-1.7 1.7"/><path d="M14 11a5 5 0 0 0-7.5-.5l-3 3a5 5 0 0 0 7 7l1.7-1.7"/>',
                  size: 16,
                  color: C.text2,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'novamusic.app/s/a8Kd2x',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: numTs(12.5, color: C.text2),
                  ),
                ),
                AppButton(
                  '复制',
                  fontSize: 12,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  onTap: () => toast('链接已复制'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        RiseIn(
          index: 3,
          child: AppButton(
            '生成分享海报',
            ghost: true,
            icon: AppSvg(
              '<rect x="3" y="3" width="18" height="18" rx="3"/><path d="M3 15l5-5 4 4 3-3 6 6"/>',
              size: 15,
              color: C.text,
            ),
            onTap: () => go('share-poster'),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('进行中的分享'),
        const SizedBox(height: 10),
        if (_hasActive)
          RiseIn(
            index: 4,
            child: CardBox(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const CoverArt(
                    colors: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                    title: '晴天',
                    size: 44,
                    radius: 10,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('晴天 · 单曲分享', style: ts(14, w: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(
                          '剩余 2 天 · 已被打开 5 次',
                          style: numTs(12, color: C.text2),
                        ),
                      ],
                    ),
                  ),
                  Pressable(
                    onTap: () async {
                      final ok = await showAppDialog(
                        context,
                        title: '撤回分享',
                        message: '撤回后该分享链接将立即失效,确定撤回吗?',
                        danger: true,
                        okText: '撤回',
                      );
                      if (ok == true) {
                        setState(() => _hasActive = false);
                        toast('分享已撤回');
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: C.surface2,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '撤回',
                        style: ts(11, w: FontWeight.w700, color: C.danger),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('暂无进行中的分享', style: ts(12, color: C.text2)),
          ),
      ],
    );
  }

  Widget _typeCard(String t, String d, List<Color> grad, String icon, int i) {
    final active = _type == i;
    return Expanded(
      child: Pressable(
        onTap: () {
          setState(() => _type = i);
          toast('分享内容:$t');
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(kRadiusM),
            border: Border.all(
              color: active ? C.accent : C.surfaceBorder,
              width: 1.5,
            ),
            gradient: active
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x1F3B82F6), Color(0x0D22D3EE)],
                  )
                : null,
            boxShadow: active
                ? [
                    BoxShadow(
                      color: C.accent.withValues(alpha: 0.18),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EntryIcon(
                colors: grad,
                size: 36,
                radius: 11,
                child: AppSvg(icon, size: 17, color: Colors.white),
              ),
              const SizedBox(height: 10),
              Text(t, style: ts(14.5, w: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(d, style: ts(11, color: C.text2, height: 1.55)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String s) {
    final active = _expire == s;
    return Pressable(
      onTap: () => setState(() => _expire = s),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: active ? C.accentGrad : null,
          color: active ? null : C.surface2,
          borderRadius: BorderRadius.circular(999),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: C.accent.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          s,
          style: ts(
            13,
            w: FontWeight.w600,
            color: active ? Colors.white : C.text2,
          ),
        ),
      ),
    );
  }
}
