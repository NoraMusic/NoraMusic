import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/mock_data.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/toast.dart';

class RecognitionScreen extends StatefulWidget {
  const RecognitionScreen({super.key});

  @override
  State<RecognitionScreen> createState() => _RecognitionScreenState();
}

class _RecognitionScreenState extends State<RecognitionScreen>
    with SingleTickerProviderStateMixin {
  int _stage = 0; // 0 idle / 1 listening / 2 done
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  void _start() {
    if (_stage == 1) return;
    _timer?.cancel();
    setState(() => _stage = 1);
    _ctl.duration = const Duration(milliseconds: 900);
    _ctl.repeat();
    _timer = Timer(const Duration(milliseconds: 3000), () {
      if (!mounted) return;
      setState(() => _stage = 2);
      _ctl.duration = const Duration(milliseconds: 2400);
      _ctl.repeat();
    });
  }

  void _reset() {
    _timer?.cancel();
    setState(() => _stage = 0);
    _ctl.duration = const Duration(milliseconds: 2400);
    _ctl.repeat();
  }

  @override
  Widget build(BuildContext context) {
    final listening = _stage == 1;
    final status = _stage == 0
        ? '点击开始识别'
        : (_stage == 1 ? '正在聆听…' : '识别完成 · 1 个结果');
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('听歌识曲'),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 30, 0, 12),
          child: Column(
            children: [
              Pressable(
                onTap: _start,
                child: SizedBox(
                  width: 228,
                  height: 228,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      _ring(0, listening),
                      _ring(0.5, listening),
                      Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          gradient: C.accentGrad,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: C.accent.withValues(alpha: 0.45),
                              blurRadius: 36,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: const AppSvg(
                          '<path d="M12 15a3 3 0 0 0 3-3V6a3 3 0 1 0-6 0v6a3 3 0 0 0 3 3z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2M12 19v3"/>',
                          size: 40,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 22),
                child: Text(status, style: ts(13, color: C.text2)),
              ),
            ],
          ),
        ),
        if (_stage == 2) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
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
                    '真实识别服务未接入,以下为演示结果',
                    style: ts(12, color: C.text2),
                  ),
                ),
                const AppBadge('暂不可用', kind: 'blocked'),
              ],
            ),
          ),
          RiseIn(
            index: 0,
            child: CardBox(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      const CoverArt(
                        colors: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                        title: '晴天',
                        size: 52,
                        radius: 12,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text('晴天', style: ts(15, w: FontWeight.w600)),
                                const SizedBox(width: 7),
                                const AppBadge('相似度 96%', kind: 'ok'),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text('周杰伦 · 叶惠美', style: ts(12, color: C.text2)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          '播放',
                          fontSize: 13,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          onTap: () {
                            final s = findSong('s01');
                            if (s != null) {
                              appState.playSong(s);
                              toast('正在播放:晴天');
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          '收藏',
                          ghost: true,
                          fontSize: 13,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          onTap: () {
                            appState.toggleFav('s01');
                            toast('已收藏(演示)');
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          '重新识别',
                          ghost: true,
                          fontSize: 13,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          onTap: _reset,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
        const SectionTitle('识别历史'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _hist('起风了', '买辣椒也用券 · 昨天 21:08', const [
                  Color(0xFFFBBF24),
                  Color(0xFFF97316),
                ], 's05'),
                Container(height: 1, color: C.surfaceBorder),
                _hist('海阔天空', 'Beyond · 3 天前', const [
                  Color(0xFF0EA5E9),
                  Color(0xFF2563EB),
                ], 's03'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _ring(double shift, bool listening) {
    final color = listening
        ? C.accent2.withValues(alpha: 0.6)
        : C.accent.withValues(alpha: 0.5);
    return AnimatedBuilder(
      animation: _ctl,
      builder: (_, __) {
        final p = ((_ctl.value - shift) % 1.0 + 1.0) % 1.0;
        return Transform.scale(
          scale: 1 + 0.9 * p,
          child: Opacity(
            opacity: (0.8 * (1 - p)).clamp(0.0, 1.0),
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 2),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _hist(String title, String sub, List<Color> grad, String id) {
    return Pressable(
      onTap: () {
        final s = findSong(id);
        if (s != null) {
          appState.playSong(s);
          toast('正在播放:$title');
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            CoverArt(colors: grad, title: title, size: 44, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ts(14, w: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(sub, style: ts(12, color: C.text2)),
                ],
              ),
            ),
            AppSvg('<path d="M9 6l6 6-6 6"/>', size: 16, color: C.text2),
          ],
        ),
      ),
    );
  }
}
