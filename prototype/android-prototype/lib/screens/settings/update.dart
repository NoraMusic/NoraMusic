import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/dialog.dart';
import '../../widgets/toast.dart';
import '../together/d_widgets.dart';

class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key});

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  bool _auto = true;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    appState.removeListener(_onState);
    super.dispose();
  }

  Future<void> _check() async {
    if (!appState.csConnected) {
      final ok = await showAppDialog(
        context,
        title: '需要云服务器',
        message: '检查更新通过你配置的自建云服务器下发。请先连接云服务器后再检查更新。',
      );
      if (ok == true) go('cloud-server');
      return;
    }
    if (_checking) return;
    setState(() => _checking = true);
    Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      setState(() => _checking = false);
      toast('已是最新版本 v1.4.2');
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = appState.csConnected;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('检查更新'),
        RiseIn(
          index: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: (cs ? C.accent : C.warn).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(kRadiusS),
              border: Border.all(
                color: (cs ? C.accent : C.warn).withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                AppSvg(
                  cs
                      ? '<rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><path d="M7 7.5h.01M7 16.5h.01"/>'
                      : '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
                  size: 15,
                  color: cs ? C.accent : C.warn,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    cs
                        ? '更新通道:NovaHome Server · 192.168.1.8'
                        : '未连接云服务器,无法检查更新',
                    style: ts(12, color: C.text2),
                  ),
                ),
                if (cs)
                  const AppBadge('已连接', kind: 'ok')
                else
                  Pressable(
                    onTap: () => go('cloud-server'),
                    child: Text(
                      '去配置 ›',
                      style: ts(12, w: FontWeight.w700, color: C.accent),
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: Column(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    gradient: C.accentGrad,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: C.accent.withValues(alpha: 0.4),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'N',
                    style: ts(28, w: FontWeight.w800, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 10),
                Text('NovaMusic', style: ts(17, w: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('v1.4.2 · 当前为最新版本', style: numTs(12, color: C.text2)),
                const SizedBox(height: 16),
                Opacity(
                  opacity: cs ? 1 : 0.5,
                  child: SizedBox(
                    width: double.infinity,
                    child: Center(
                      child: AppButton(
                        _checking ? '检查中…' : '检查更新',
                        icon: _checking ? const BtnSpinner(size: 15) : null,
                        onTap: _check,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '启动时自动检查更新',
                          style: ts(13.5, w: FontWeight.w600),
                        ),
                      ),
                      AppSwitch(
                        value: _auto,
                        onChanged: (v) {
                          setState(() => _auto = v);
                          toast('自动检查更新 ${v ? "已开启" : "已关闭"}');
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('更新日志'),
        const SizedBox(height: 10),
        RiseIn(
          index: 2,
          child: const _VerLog(
            ver: 'v1.4.2',
            date: '2026-09-18 · 当前版本',
            items: ['新增一起听房间审批与共享队列', '均衡器支持十段自定义拖拽', '修复弱网下播放链接过期的问题'],
          ),
        ),
        RiseIn(
          index: 3,
          child: const _VerLog(
            ver: 'v1.4.1',
            date: '2026-08-30',
            items: ['本地音乐扫描速度提升 40%', '新增歌词时间轴校正入口', '修复收藏页多选状态残留'],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
          child: Text(
            '被忽略的版本不再提示更新,可在后续版本中恢复提醒。',
            style: ts(11.5, color: C.text2),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('关于'),
        const SizedBox(height: 10),
        RiseIn(
          index: 4,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _aboutRow(
                  '开源协议',
                  trailing: Text('MIT', style: ts(12, color: C.text2)),
                  onTap: () => toast('开源协议:MIT License'),
                ),
                _aboutRow(
                  '项目地址',
                  trailing: Text(
                    'github.com/novamusic',
                    style: numTs(12, color: C.text2),
                  ),
                  onTap: () => toast('项目地址已复制(演示)'),
                ),
                _aboutRow(
                  '意见反馈',
                  badge: true,
                  trailing: AppSvg(
                    '<path d="M9 6l6 6-6 6"/>',
                    size: 15,
                    color: C.text2,
                  ),
                  onTap: () => toast('意见反馈入口暂未开放'),
                  last: true,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _aboutRow(
    String t, {
    required Widget trailing,
    required VoidCallback onTap,
    bool badge = false,
    bool last = false,
  }) {
    return Pressable(
      onTap: onTap,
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
              child: Row(
                children: [
                  Text(t, style: ts(14, w: FontWeight.w600)),
                  if (badge) ...[
                    const SizedBox(width: 7),
                    const AppBadge('即将支持'),
                  ],
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _VerLog extends StatefulWidget {
  final String ver;
  final String date;
  final List<String> items;
  const _VerLog({required this.ver, required this.date, required this.items});

  @override
  State<_VerLog> createState() => _VerLogState();
}

class _VerLogState extends State<_VerLog> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Column(
        children: [
          Pressable(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.ver,
                          style: numTs(14.5, w: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(widget.date, style: ts(11.5, color: C.text2)),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 250),
                    child: AppSvg(
                      '<path d="M6 9l6 6 6-6"/>',
                      size: 16,
                      color: C.text2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final it in widget.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 6,
                      ),
                      child: Text(
                        '· $it',
                        style: ts(11.5, color: C.text2, height: 1.55),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
