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

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _nick = TextEditingController();
  final _name = TextEditingController();
  final _pwd = TextEditingController();
  int _mode = 0; // 0登录 1注册
  bool _showPwd = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() => setState(() {});

  @override
  void dispose() {
    appState.removeListener(_onState);
    _nick.dispose();
    _name.dispose();
    _pwd.dispose();
    super.dispose();
  }

  void _submit() {
    if (_loading) return;
    if (_name.text.trim().isEmpty || _pwd.text.isEmpty) {
      toast('请输入账号和密码');
      return;
    }
    if (_mode == 1 && _nick.text.trim().isEmpty) {
      toast('请输入昵称');
      return;
    }
    setState(() => _loading = true);
    Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() {
        appState.loggedIn = true;
        _loading = false;
      });
      appState.setTheme(appState.themeMode);
      toast('${_mode == 1 ? '注册成功' : '登录成功'},欢迎回来(演示)');
    });
  }

  Future<void> _logout() async {
    final ok = await showAppDialog(
      context,
      title: '退出登录',
      message: '退出后云同步功能将不可用,本地数据保留。',
    );
    if (ok == true && mounted) {
      setState(() => appState.loggedIn = false);
      appState.setTheme(appState.themeMode);
      toast('已退出登录');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        const SubPageTop('账号'),
        NoticeBar(
          warn: true,
          margin: const EdgeInsets.only(bottom: 18),
          icon: const AppSvg(
            '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
            size: 15,
          ),
          children: [
            Expanded(
              child: Text(
                '本地服务切片,真实认证(Logto)开发中',
                style: ts(12, color: C.text2),
              ),
            ),
            const AppBadge('开发中', kind: 'dev'),
          ],
        ),
        if (!appState.loggedIn) ..._form() else ..._profile(),
      ],
    );
  }

  List<Widget> _form() {
    return [
      Container(
        width: 72,
        height: 72,
        margin: const EdgeInsets.only(top: 6, bottom: 4),
        decoration: BoxDecoration(
          gradient: C.accentGrad,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: C.accent.withValues(alpha: 0.4),
              blurRadius: 26,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: const Text(
          'N',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
      const SizedBox(height: 4),
      Center(
        child: Text('登录后同步收藏、歌单与统计', style: ts(13, color: C.text2)),
      ),
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: SegControl(
          items: const ['登录', '注册'],
          index: _mode,
          onChanged: (i) => setState(() => _mode = i),
        ),
      ),
      if (_mode == 1)
        AccField(
          icon: const AppSvg(
            '<circle cx="12" cy="8" r="4"/><path d="M4 21v-1a8 8 0 0 1 16 0v1"/>',
            size: 16,
          ),
          controller: _nick,
          hint: '昵称',
        ),
      AccField(
        icon: const AppSvg(
          '<circle cx="12" cy="12" r="4"/><path d="M16 8v5a3 3 0 0 0 6 0v-1a10 10 0 1 0-4 8"/>',
          size: 16,
        ),
        controller: _name,
        hint: '账号 / 邮箱',
      ),
      AccField(
        icon: const AppSvg(
          '<rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
          size: 16,
        ),
        controller: _pwd,
        hint: '密码',
        obscure: !_showPwd,
        trailing: Pressable(
          onTap: () => setState(() => _showPwd = !_showPwd),
          child: Opacity(
            opacity: _showPwd ? 1 : 0.6,
            child: AppSvg(
              '<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7-10-7-10-7z"/><circle cx="12" cy="12" r="3"/>',
              size: 17,
              color: C.text2,
            ),
          ),
        ),
      ),
      SizedBox(
        width: double.infinity,
        child: Opacity(
          opacity: _loading ? 0.75 : 1,
          child: AppButton(
            _loading
                ? (_mode == 1 ? '注册中…' : '登录中…')
                : (_mode == 1 ? '注册并登录' : '登 录'),
            icon: _loading ? const BtnSpinner() : null,
            onTap: _loading ? () {} : _submit,
          ),
        ),
      ),
      const SizedBox(height: 16),
      Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('还没有服务器?', style: ts(12.5, color: C.text2)),
            Pressable(
              onTap: () => go('cloud-server'),
              child: Text('配置云服务器 ›', style: ts(12.5, color: C.accent)),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _profile() {
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 20, 0, 6),
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                gradient: C.accentGrad,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Text(
                '乐',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('乐小星', style: ts(19, w: FontWeight.w800)),
                const SizedBox(width: 7),
                const AppBadge('即将支持'),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('已连接 · 192.168.1.8', style: ts(12, color: C.text2)),
                const SizedBox(width: 6),
                AppBadge(
                  appState.csConnected ? '同步正常' : '同步已断开',
                  kind: appState.csConnected ? 'ok' : 'blocked',
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      EntryRow(
        icon: const AppSvg(
          '<path d="M21 12a9 9 0 1 1-2.6-6.4L21 8"/><path d="M21 3v5h-5"/>',
          size: 19,
        ),
        grad: const [Color(0xFF1D4ED8), Color(0xFF22D3EE)],
        title: '云同步',
        sub: '喜欢 · 歌单 · 最近播放',
        numSub: true,
        arrow: true,
        onTap: () => go('cloud-sync'),
      ),
      EntryRow(
        icon: const AppSvg(
          '<circle cx="12" cy="8" r="4"/><path d="M4 21v-1a8 8 0 0 1 16 0v1"/>',
          size: 19,
        ),
        grad: const [Color(0xFF0EA5E9), Color(0xFF34D399)],
        title: '个人资料',
        sub: '头像、昵称与签名',
        arrow: true,
        onTap: () => go('account-profile'),
      ),
      EntryRow(
        icon: const AppSvg(
          '<rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><path d="M7 7.5h.01M7 16.5h.01"/>',
          size: 19,
        ),
        grad: const [Color(0xFF64748B), Color(0xFF334155)],
        title: '云服务器配置',
        sub: '192.168.1.8:8080 · 延迟 23ms',
        numSub: true,
        arrow: true,
        onTap: () => go('cloud-server'),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: SizedBox(
          width: double.infinity,
          child: GhostDangerButton('退出登录', onTap: _logout),
        ),
      ),
    ];
  }
}

// btn-ghost 整宽 + 危险色文字
class GhostDangerButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const GhostDangerButton(this.label, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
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
