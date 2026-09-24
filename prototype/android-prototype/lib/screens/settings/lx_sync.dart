import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/toast.dart';

class LxSyncScreen extends StatefulWidget {
  const LxSyncScreen({super.key});

  @override
  State<LxSyncScreen> createState() => _LxSyncScreenState();
}

class _LxSyncScreenState extends State<LxSyncScreen> {
  final _addr = TextEditingController(text: '192.168.1.8:23330');
  bool _connected = false;
  bool _connecting = false;
  String _strategy = '合并';
  double _prog = 0;
  Timer? _timer;

  @override
  void dispose() {
    _addr.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _connect() {
    if (_connecting) return;
    setState(() => _connecting = true);
    Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _connected = true;
      });
      toast('已连接洛雪同步服务(演示)');
    });
  }

  void _start() {
    if (!_connected) {
      toast('请先连接桌面端');
      return;
    }
    _timer?.cancel();
    setState(() => _prog = 0);
    _timer = Timer.periodic(const Duration(milliseconds: 110), (_) {
      if (!mounted) return;
      setState(() {
        _prog += 0.06 + (0.04 * ((_prog * 13) % 1));
        if (_prog >= 1) {
          _prog = 1;
          _timer?.cancel();
          toast('同步完成(演示)');
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('LX 同步', trailing: const AppBadge('开发中', kind: 'dev')),
        RiseIn(
          index: 0,
          child: Container(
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
                    '加密连接等待真实服务接入,以下为交互演示。',
                    style: ts(12, color: C.text2),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        RiseIn(
          index: 1,
          child: CardBox(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _connected ? C.ok : C.text2,
                        shape: BoxShape.circle,
                        boxShadow: _connected
                            ? [
                                BoxShadow(
                                  color: C.ok.withValues(alpha: 0.6),
                                  blurRadius: 8,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _connected ? '已连接' : '未连接',
                            style: ts(15, w: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text('连接洛雪音乐桌面端的同步服务', style: ts(12, color: C.text2)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: C.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: C.surfaceBorder),
                  ),
                  child: Row(
                    children: [
                      AppSvg(
                        '<rect x="2" y="4" width="20" height="13" rx="2"/><path d="M8 21h8M12 17v4"/>',
                        size: 17,
                        color: C.text2,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: TextField(
                          controller: _addr,
                          style: numTs(14),
                          cursorColor: C.accent,
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                AppButton(
                  _connecting ? '连接中…' : (_connected ? '重新连接' : '连接'),
                  onTap: _connect,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('同步策略'),
        const SizedBox(height: 10),
        RiseIn(
          index: 2,
          child: Wrap(
            spacing: 8,
            children: [
              for (final s in ['合并', '以手机为准', '以桌面为准']) _stratChip(s),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('差异预览'),
        const SizedBox(height: 10),
        RiseIn(
          index: 3,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              children: const [
                _DiffRow(
                  '晴天',
                  '周杰伦 · 叶惠美',
                  [Color(0xFF34D399), Color(0xFF0EA5E9)],
                  '+ 新增',
                  'ok',
                ),
                _DiffRow(
                  '海阔天空',
                  'Beyond · 乐与怒',
                  [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                  '+ 新增',
                  'ok',
                ),
                _DiffRow(
                  '起风了',
                  '买辣椒也用券',
                  [Color(0xFFFBBF24), Color(0xFFF97316)],
                  '+ 新增',
                  'ok',
                ),
                _DiffRow(
                  '卡农',
                  '帕赫贝尔',
                  [Color(0xFF64748B), Color(0xFF334155)],
                  '- 移除',
                  'blocked',
                  del: true,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        RiseIn(index: 4, child: AppButton('开始同步', onTap: _start)),
        if (_prog > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: SizedBox(
                      height: 6,
                      child: Stack(
                        children: [
                          Container(color: C.surface2),
                          FractionallySizedBox(
                            widthFactor: _prog,
                            child: Container(
                              decoration: BoxDecoration(gradient: C.accentGrad),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${(_prog * 100).round()}%',
                  style: numTs(12, color: C.text2),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _stratChip(String s) {
    final active = _strategy == s;
    return Pressable(
      onTap: () => setState(() => _strategy = s),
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

class _DiffRow extends StatelessWidget {
  final String title;
  final String sub;
  final List<Color> grad;
  final String badge;
  final String kind;
  final bool del;
  const _DiffRow(
    this.title,
    this.sub,
    this.grad,
    this.badge,
    this.kind, {
    this.del = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Opacity(
        opacity: del ? 0.55 : 1,
        child: Row(
          children: [
            CoverArt(colors: grad, title: title, size: 44, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: ts(15, w: FontWeight.w600).copyWith(
                      decoration: del
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(sub, style: ts(12, color: C.text2)),
                ],
              ),
            ),
            AppBadge(badge, kind: kind),
          ],
        ),
      ),
    );
  }
}
