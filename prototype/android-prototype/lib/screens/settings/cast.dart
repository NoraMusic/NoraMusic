import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/icons.dart';

class CastScreen extends StatefulWidget {
  const CastScreen({super.key});

  @override
  State<CastScreen> createState() => _CastScreenState();
}

class _CastScreenState extends State<CastScreen>
    with SingleTickerProviderStateMixin {
  bool _scanning = false;
  bool _scanned = false;
  String? _device;
  double _vol = 60;
  bool _playing = true;
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _scan() {
    setState(() {
      _scanning = true;
      _scanned = false;
    });
    _ctl.repeat();
    Timer(const Duration(milliseconds: 2000), () {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _scanned = true;
      });
      _ctl.stop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('DLNA 投屏', trailing: const AppBadge('开发中', kind: 'dev')),
        if (_device == null) ...[
          if (_scanning)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Center(child: _ScanRing(ctl: _ctl)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 14, 0, 16),
            child: Text(
              '确保手机与设备在同一 Wi-Fi 下',
              textAlign: TextAlign.center,
              style: ts(12.5, color: C.text2),
            ),
          ),
          AppButton(
            _scanning ? '扫描中…' : '扫描设备',
            onTap: _scanning ? null : _scan,
          ),
          if (_scanned) ...[
            const SizedBox(height: 18),
            const SectionTitle('发现的设备'),
            const SizedBox(height: 10),
            _dev(
              '客厅电视',
              'DLNA · 192.168.1.15',
              const [Color(0xFF14B8A6), Color(0xFF0EA5E9)],
              '<rect x="2" y="4" width="20" height="13" rx="2"/><path d="M8 21h8M12 17v4"/>',
            ),
            _dev(
              '书房音箱',
              'DLNA · 192.168.1.22',
              const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
              '<path d="M4 9v6h4l5 4V5L8 9H4z"/><path d="M16.5 8.5a5 5 0 0 1 0 7"/>',
            ),
          ],
        ] else
          RiseIn(
            index: 0,
            child: CardBox(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: C.ok,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: C.ok, blurRadius: 8)],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '正在投放:$_device',
                              style: ts(15, w: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text('晴天 · 周杰伦', style: ts(12, color: C.text2)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Pressable(
                    onTap: () => setState(() => _playing = !_playing),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: C.surface2,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: AppSvg(
                        '<path d="${_playing ? AppIconPaths.pause : AppIconPaths.play}"/>',
                        size: 20,
                        color: C.text,
                        filled: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      AppSvg(
                        '<path d="M4 9v6h4l5 4V5L8 9H4z"/>',
                        size: 17,
                        color: C.text2,
                      ),
                      Expanded(
                        child: SliderTheme(
                          data: SliderThemeData(
                            trackHeight: 4,
                            activeTrackColor: C.accent,
                            inactiveTrackColor: C.surface2,
                            thumbColor: Colors.white,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 9,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 16,
                            ),
                            overlayColor: C.accent.withValues(alpha: 0.15),
                          ),
                          child: Slider(
                            value: _vol,
                            min: 0,
                            max: 100,
                            onChanged: (v) => setState(() => _vol = v),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 32,
                        child: Text(
                          '${_vol.round()}',
                          textAlign: TextAlign.right,
                          style: numTs(12, color: C.text2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    '断开投屏',
                    ghost: true,
                    onTap: () => setState(() => _device = null),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _dev(String name, String sub, List<Color> grad, String icon) {
    return Pressable(
      onTap: () => setState(() => _device = name),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Row(
          children: [
            EntryIcon(
              colors: grad,
              size: 42,
              radius: 12,
              child: AppSvg(icon, size: 19, color: Colors.white),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: ts(15, w: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(sub, style: numTs(12, color: C.text2)),
                ],
              ),
            ),
            const AppBadge('可连接'),
          ],
        ),
      ),
    );
  }
}

class _ScanRing extends StatelessWidget {
  final AnimationController ctl;
  const _ScanRing({required this.ctl});

  @override
  Widget build(BuildContext context) {
    const shifts = [0.0, 0.325, 0.65];
    return SizedBox(
      width: 150,
      height: 150,
      child: AnimatedBuilder(
        animation: ctl,
        builder: (_, __) => Stack(
          alignment: Alignment.center,
          children: [
            for (final s in shifts) _ring(s),
            Container(
              width: 150 * 0.24,
              height: 150 * 0.24,
              decoration: BoxDecoration(
                gradient: C.accentGrad,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: C.accent.withValues(alpha: 0.5),
                    blurRadius: 24,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ring(double shift) {
    final p = ((ctl.value - shift) % 1.0 + 1.0) % 1.0;
    return Transform.scale(
      scale: 1 + 0.9 * p,
      child: Opacity(
        opacity: (0.8 * (1 - p)).clamp(0.0, 1.0),
        child: Container(
          width: 150,
          height: 150,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: C.accent.withValues(alpha: 0.45),
              width: 2,
            ),
          ),
        ),
      ),
    );
  }
}
