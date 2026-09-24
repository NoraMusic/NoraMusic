import 'dart:async';

import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/dialog.dart';
import '../../widgets/toast.dart';
import '../together/d_widgets.dart';

class CloudServerScreen extends StatefulWidget {
  const CloudServerScreen({super.key});

  @override
  State<CloudServerScreen> createState() => _CloudServerScreenState();
}

class _CloudServerScreenState extends State<CloudServerScreen> {
  final _addr = TextEditingController(text: 'http://192.168.1.8:8080');
  bool _scanning = false;
  bool _reconnecting = false;
  bool _showDevs = false;

  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() => setState(() {});

  @override
  void dispose() {
    appState.removeListener(_onState);
    _addr.dispose();
    super.dispose();
  }

  void _scan() {
    if (_scanning) return;
    setState(() {
      _scanning = true;
      _showDevs = false;
    });
    Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _showDevs = true;
      });
      toast('发现 2 台设备');
    });
  }

  void _reconnect() {
    if (_reconnecting) return;
    setState(() => _reconnecting = true);
    Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() {
        _reconnecting = false;
        appState.csConnected = true;
      });
      appState.setTheme(appState.themeMode);
      toast('连接成功,延迟 23ms(演示)');
    });
  }

  void _pick(String name, String ip) {
    setState(() => _addr.text = 'http://$ip');
    toast('已选择「$name」');
  }

  Future<void> _disconnect() async {
    final ok = await showAppDialog(
      context,
      title: '断开连接',
      message: '断开后云同步、检查更新、分享与一起听将不可用。',
    );
    if (ok == true && mounted) {
      setState(() => appState.csConnected = false);
      appState.setTheme(appState.themeMode);
      toast('已断开连接(演示)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final connected = appState.csConnected;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        const SubPageTop('云服务器配置'),
        CardBox(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('服务器地址', style: ts(14, w: FontWeight.w700)),
              AccField(
                icon: const AppSvg(
                  '<path d="M10 14a5 5 0 0 0 7.1 0l3-3a5 5 0 0 0-7.1-7.1l-1.5 1.5M14 10a5 5 0 0 0-7.1 0l-3 3a5 5 0 0 0 7.1 7.1l1.5-1.5"/>',
                  size: 16,
                ),
                controller: _addr,
                margin: const EdgeInsets.only(top: 12),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      _reconnecting ? '连接中…' : '重新连接',
                      onTap: _reconnect,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton(
                      _scanning ? '扫描中…' : '局域网扫描',
                      ghost: true,
                      onTap: _scan,
                    ),
                  ),
                ],
              ),
              if (_scanning) const SizedBox(height: 12),
              if (_scanning) const ScanBar(),
            ],
          ),
        ),
        if (_showDevs) ...[
          const SizedBox(height: 24),
          const SectionTitle('发现的设备'),
          const SizedBox(height: 12),
          CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _dev('NovaHome Server', '192.168.1.8:8080', true),
                _dev('书房 NAS', '192.168.1.21:8080', false),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        const SectionTitle('连接状态'),
        const SizedBox(height: 12),
        CardBox(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CsDot(color: connected ? C.ok : C.danger),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      connected
                          ? '已连接 · NovaHome Server'
                          : '未连接 · NovaHome Server',
                      style: ts(14.5, w: FontWeight.w700),
                    ),
                  ),
                  AppBadge(
                    connected ? '正常' : '已断开',
                    kind: connected ? 'ok' : 'blocked',
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '192.168.1.8:8080 · 延迟 23ms · v0.3.2',
                  style: numTs(12, color: C.text2),
                ),
              ),
              if (connected)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: GhostDangerBar('断开连接', onTap: _disconnect),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle('服务器能力'),
        const SizedBox(height: 12),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              for (final cap in const ['账号与登录', '云同步', '分享服务', '一起听房间'])
                _cap(cap),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dev(String name, String ip, bool cur) {
    return Pressable(
      onTap: () => _pick(name, ip),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: const AppSvg(
                '<rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><path d="M7 7.5h.01M7 16.5h.01"/>',
                size: 16,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(14, w: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    ip,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: numTs(12, color: C.text2),
                  ),
                ],
              ),
            ),
            if (cur) const AppBadge('当前', kind: 'ok'),
          ],
        ),
      ),
    );
  }

  Widget _cap(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          const AppSvg(
            '<path d="M5 13l4 4L19 7"/>',
            size: 15,
            color: Color(0xFF34D399),
            strokeWidth: 2.5,
          ),
          const SizedBox(width: 10),
          Text(text, style: ts(13.5, w: FontWeight.w500)),
          const Spacer(),
          const AppBadge('支持', kind: 'ok'),
        ],
      ),
    );
  }
}

// cs-dot:9px 圆点 + 同色辉光
class CsDot extends StatelessWidget {
  final Color color;
  const CsDot({super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: color, blurRadius: 8)],
      ),
    );
  }
}

// btn-ghost 整宽 + 危险色文字
class GhostDangerBar extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const GhostDangerBar(this.label, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: ts(14, w: FontWeight.w600, color: C.danger),
        ),
      ),
    );
  }
}

// lm-scan:4px 进度条,一次 1.6s 填充
class ScanBar extends StatefulWidget {
  const ScanBar({super.key});

  @override
  State<ScanBar> createState() => _ScanBarState();
}

class _ScanBarState extends State<ScanBar> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..forward();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anim = CurvedAnimation(parent: _ctl, curve: kEase);
    return Container(
      height: 4,
      decoration: BoxDecoration(
        color: C.surface2,
        borderRadius: BorderRadius.circular(2),
      ),
      clipBehavior: Clip.hardEdge,
      child: AnimatedBuilder(
        animation: anim,
        builder: (context, _) => FractionallySizedBox(
          widthFactor: anim.value,
          child: Container(
            decoration: BoxDecoration(
              gradient: C.accentGrad,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}
