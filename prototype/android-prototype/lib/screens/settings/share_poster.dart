import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class SharePosterScreen extends StatefulWidget {
  const SharePosterScreen({super.key});

  @override
  State<SharePosterScreen> createState() => _SharePosterScreenState();
}

class _SharePosterScreenState extends State<SharePosterScreen> {
  int _tpl = 0;

  static const _tpls = [
    [Color(0xFF1D4ED8), Color(0xFF0891B2)],
    [Color(0xFF0EA5E9), Color(0xFF34D399)],
    [Color(0xFFF59E0B), Color(0xFFEF4444)],
  ];

  @override
  Widget build(BuildContext context) {
    final grad = _tpls[_tpl];
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('分享海报'),
        const SizedBox(height: 6),
        RiseIn(
          index: 0,
          child: Center(
            child: Container(
              width: 230,
              decoration: BoxDecoration(
                color: C.surface,
                borderRadius: BorderRadius.circular(kRadiusL),
                boxShadow: C.shadow,
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    height: 150,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: grad,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '晴',
                      style:
                          ts(
                            52,
                            w: FontWeight.w800,
                            color: Colors.white.withValues(alpha: 0.95),
                          ).copyWith(
                            shadows: const [
                              Shadow(
                                color: Color(0x4D000000),
                                blurRadius: 10,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('晴天', style: ts(15, w: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text('周杰伦 · 叶惠美', style: ts(11, color: C.text2)),
                        Container(
                          margin: const EdgeInsets.only(top: 14),
                          padding: const EdgeInsets.only(top: 11),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: C.surfaceBorder),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'NovaMusic · 扫码一起听',
                              style: ts(10, color: C.text2),
                            ),
                            Text(
                              'novamusic.app',
                              style: numTs(10, color: C.text2),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('海报模板'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _tpls.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Pressable(
                    onTap: () => setState(() => _tpl = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 64,
                      height: 88,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _tpl == i ? C.accent : C.surfaceBorder,
                          width: 2,
                        ),
                        boxShadow: _tpl == i
                            ? [
                                BoxShadow(
                                  color: C.accent.withValues(alpha: 0.3),
                                  blurRadius: 14,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          Expanded(
                            flex: 55,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: _tpls[i],
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 45,
                            child: Container(color: C.surface2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        RiseIn(
          index: 2,
          child: AppButton('保存图片到相册', onTap: () => toast('保存海报功能开发中')),
        ),
        const SizedBox(height: 16),
        RiseIn(
          index: 3,
          child: CardBox(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Container(
                  width: 110,
                  height: 110,
                  margin: const EdgeInsets.only(top: 14, bottom: 8),
                  decoration: BoxDecoration(
                    color: C.surface2,
                    borderRadius: BorderRadius.circular(kRadiusS),
                  ),
                  child: Opacity(
                    opacity: 0.22,
                    child: Icon(Icons.qr_code_2, size: 90, color: C.text),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('海报二维码 ', style: ts(12, color: C.text2)),
                    const AppBadge('二维码生成暂不可用', kind: 'blocked'),
                  ],
                ),
                const SizedBox(height: 6),
                Text('等待本地二维码生成组件接入', style: ts(11, color: C.text2)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
