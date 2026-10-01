import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/account/presentation/account_state.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

void _showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

bool _isValidServerUrl(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return false;
  if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
    return false;
  }
  final uri = Uri.tryParse(trimmed);
  return uri != null && uri.host.isNotEmpty;
}

/// 整宽渐变主按钮;[busy] 时禁用并显示提交中文案。
class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.busyLabel,
    this.icon,
  });

  final String label;
  final String? busyLabel;
  final IconData? icon;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Opacity(
      opacity: busy ? 0.7 : 1,
      child: Semantics(
        button: true,
        enabled: !busy,
        label: label,
        child: InkWell(
          onTap: busy ? null : onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [tokens.colors.accent, tokens.colors.accent],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: tokens.colors.accent.withValues(alpha: 0.4),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                else if (icon != null)
                  Icon(icon, size: 16, color: Colors.white),
                if (busy || icon != null) const SizedBox(width: 8),
                Text(
                  busy ? (busyLabel ?? label) : label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 整宽幽灵按钮;surfaceVariant 底,[danger] 时 error 色文字。
class _GhostBar extends StatelessWidget {
  const _GhostBar({
    required this.label,
    required this.onPressed,
    this.danger = false,
    this.busy = false,
    this.busyLabel,
  });

  final String label;
  final String? busyLabel;
  final bool danger;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Opacity(
      opacity: busy ? 0.7 : 1,
      child: Semantics(
        button: true,
        enabled: !busy,
        label: label,
        child: InkWell(
          onTap: busy ? null : onPressed,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: tokens.colors.surfaceVariant,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tokens.colors.hairline),
            ),
            alignment: Alignment.center,
            child: Text(
              busy ? (busyLabel ?? label) : label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: danger ? tokens.colors.danger : tokens.colors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 账号域输入框:surfaceVariant 底 + 14 圆角 + 前缀图标。
class _InputField extends StatelessWidget {
  const _InputField({
    required this.controller,
    required this.icon,
    this.hint,
    this.obscure = false,
    this.trailing,
  });

  final TextEditingController controller;
  final IconData icon;
  final String? hint;
  final bool obscure;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark
            ? tokens.colors.surfaceVariant.withValues(alpha: 0.5)
            : tokens.colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? tokens.colors.hairline.withValues(alpha: 0.3)
              : tokens.colors.hairline,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.1 : 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        style: TextStyle(
          fontSize: 14.5,
          color: tokens.colors.textPrimary,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
            fontSize: 14,
            color: tokens.colors.textSecondary.withValues(alpha: 0.6),
            fontWeight: FontWeight.w400,
          ),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Icon(icon, size: 18, color: tokens.colors.textSecondary),
          ),
          suffixIcon: trailing,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
        ),
      ),
    );
  }
}

/// 定时填充进度条:[duration] 内 0→1 填充,结束回调 [onEnd]。
class _TimedProgress extends StatelessWidget {
  const _TimedProgress({required this.duration, required this.onEnd});

  final Duration duration;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      onEnd: onEnd,
      builder: (context, v, _) => ProgressLine(value: v),
    );
  }
}

/// 渐变圆形头像/Logo。
class _GradientAvatar extends StatelessWidget {
  const _GradientAvatar({required this.char, required this.size});

  final String char;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tokens.colors.accent, tokens.colors.accent],
        ),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: tokens.colors.accent.withValues(alpha: 0.4),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        char,
        style: TextStyle(
          fontSize: size * 0.42,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// 账号页(/account):未登录显示登录/注册表单,已登录显示账号面板。
class AccountPage extends ConsumerStatefulWidget {
  const AccountPage({super.key});

  @override
  ConsumerState<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends ConsumerState<AccountPage> {
  final _nick = TextEditingController();
  final _name = TextEditingController();
  final _pwd = TextEditingController();
  int _mode = 0; // 0 登录 1 注册
  bool _showPwd = false;
  bool _loading = false;

  @override
  void dispose() {
    _nick.dispose();
    _name.dispose();
    _pwd.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (_name.text.trim().isEmpty || _pwd.text.isEmpty) {
      _showSnack(context, '请输入账号和密码');
      return;
    }
    if (_mode == 1 && _nick.text.trim().isEmpty) {
      _showSnack(context, '请输入邀请码');
      return;
    }
    setState(() => _loading = true);
    final notifier = ref.read(accountSessionProvider.notifier);
    final error = _mode == 1
        ? await notifier.register(
            _name.text,
            _pwd.text,
            _nick.text.trim(),
          )
        : await notifier.login(_name.text, _pwd.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (error != null) {
      _showSnack(context, error);
      return;
    }
    _showSnack(context, '${_mode == 1 ? '注册成功' : '登录成功'},欢迎回来');
  }

  Future<void> _logout() async {
    final ok = await showNoraConfirmDialog(
      context,
      title: '退出登录',
      message: '退出后云同步功能将不可用,本地数据保留。',
      okText: '退出登录',
      danger: true,
    );
    if (ok != true || !mounted) return;
    ref.read(accountSessionProvider.notifier).logout();
    _showSnack(context, '已退出登录');
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(accountSessionProvider);
    return SubPageScaffold(
      title: '账号',
      backFallback: '/profile',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 18),
            child: NoticeBar(
              kind: NoticeBarKind.warn,
              text: '本地服务切片,真实认证(Logto)开发中',
              trailing: NoraBadge('开发中', kind: NoraBadgeKind.dev),
            ),
          ),
          if (!session.loggedIn) _buildForm() else _buildProfile(session),
        ],
      ),
    );
  }

  Widget _buildForm() {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        const Center(child: _GradientAvatar(char: 'N', size: 80)),
        const SizedBox(height: 16),
        Center(
          child: Text(
            '登录后同步收藏、歌单与统计',
            style: TextStyle(
              fontSize: 13,
              color: tokens.colors.textSecondary.withValues(alpha: 0.8),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Container(
          margin: const EdgeInsets.only(bottom: 20),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: tokens.colors.surfaceVariant.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tokens.colors.hairline.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              for (final (i, label) in const [(0, '登录'), (1, '注册')])
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _mode = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        gradient: _mode == i
                            ? LinearGradient(
                                colors: [tokens.colors.accent, tokens.colors.accent],
                              )
                            : null,
                        color: _mode != i
                            ? tokens.colors.surface.withValues(alpha: 0.3)
                            : null,
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: _mode == i
                            ? [
                                BoxShadow(
                                  color: tokens.colors.accent.withValues(alpha: 0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_mode == i)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Icon(
                                Icons.check,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _mode == i
                                  ? Colors.white
                                  : tokens.colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_mode == 1)
          _InputField(controller: _nick, icon: Icons.key_outlined, hint: '邀请码'),
        _InputField(
          controller: _name,
          icon: Icons.alternate_email,
          hint: '账号 / 邮箱',
        ),
        _InputField(
          controller: _pwd,
          icon: Icons.lock_outline,
          hint: '密码',
          obscure: !_showPwd,
          trailing: IconButton(
            tooltip: _showPwd ? '隐藏密码' : '显示密码',
            icon: Icon(
              _showPwd ? Icons.visibility : Icons.visibility_off,
              size: 18,
              color: tokens.colors.textSecondary,
            ),
            onPressed: () => setState(() => _showPwd = !_showPwd),
          ),
        ),
        _PrimaryButton(
          label: _mode == 1 ? '注册并登录' : '登 录',
          busyLabel: _mode == 1 ? '注册中…' : '登录中…',
          busy: _loading,
          onPressed: _submit,
        ),
        const SizedBox(height: 16),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '还没有服务器?',
                style: TextStyle(fontSize: 12.5, color: tokens.colors.textSecondary),
              ),
              GestureDetector(
                onTap: () => context.push('/account/server'),
                child: Text(
                  '配置云服务器 ›',
                  style: TextStyle(fontSize: 12.5, color: tokens.colors.accent),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfile(AccountSession session) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final server = ref.watch(cloudServerProvider);
    final serverUrl = server.serverUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
          child: Column(
            children: [
              _GradientAvatar(char: session.avatarChar ?? '乐', size: 76),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      session.nickname ?? '乐小星',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  const NoraBadge('即将支持'),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      serverUrl == null
                          ? '未配置云服务器'
                          : server.connected
                          ? '已连接 · ${server.serverName ?? serverUrl}'
                          : '未连接 · ${server.serverName ?? serverUrl}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (serverUrl == null)
                    const NoraBadge('未配置', kind: NoraBadgeKind.blocked)
                  else if (server.connected)
                    const NoraBadge('正常', kind: NoraBadgeKind.ok)
                  else
                    const NoraBadge('已断开', kind: NoraBadgeKind.blocked),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        EntryRow(
          icon: Icons.sync,
          colors: const [Color(0xFF1D4ED8), Color(0xFF22D3EE)],
          title: '云同步',
          subtitle: '喜欢 · 歌单 · 最近播放',
          onTap: () => context.push('/account/sync'),
        ),
        EntryRow(
          icon: Icons.person_outline,
          colors: const [Color(0xFF0EA5E9), Color(0xFF34D399)],
          title: '个人资料',
          subtitle: '头像、昵称与签名',
          onTap: () => context.push('/account/profile'),
        ),
        EntryRow(
          icon: Icons.dns_outlined,
          colors: const [Color(0xFF64748B), Color(0xFF334155)],
          title: '云服务器配置',
          subtitle: serverUrl ?? '未配置',
          onTap: () => context.push('/account/server'),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: _GhostBar(label: '退出登录', danger: true, onPressed: _logout),
        ),
      ],
    );
  }
}

/// 个人资料页(/account/profile):登录后可编辑昵称与签名。
class AccountProfilePage extends ConsumerStatefulWidget {
  const AccountProfilePage({super.key});

  @override
  ConsumerState<AccountProfilePage> createState() => _AccountProfilePageState();
}

class _AccountProfilePageState extends ConsumerState<AccountProfilePage> {
  late final TextEditingController _nick;
  final _bio = TextEditingController(text: '在音乐里躲一躲。');
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nick = TextEditingController(
      text: ref.read(accountSessionProvider).nickname ?? '',
    );
  }

  @override
  void dispose() {
    _nick.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    setState(() => _saving = false);
    _showSnack(context, '资料已保存(演示)');
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(accountSessionProvider);
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    if (!session.loggedIn) {
      return SubPageScaffold(
        title: '个人资料',
        backFallback: '/account',
        child: SizedBox(
          height: 380,
          child: EmptyState(
            title: '登录后可编辑个人资料',
            description: '登录自建账号后,可修改头像、昵称与签名,并同步到其他设备。',
            actionLabel: '去登录',
            onAction: () => context.push('/account'),
          ),
        ),
      );
    }
    return SubPageScaffold(
      title: '个人资料',
      backFallback: '/account',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: GestureDetector(
              onTap: () => _showSnack(context, '选择图片(演示占位)'),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: _GradientAvatar(
                      char: session.avatarChar ?? '乐',
                      size: 96,
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 10,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: tokens.colors.surfaceVariant,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: [tokens.colors.surface, tokens.colors.surfaceVariant].last,
                          width: 2,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.photo_camera_outlined,
                        size: 14,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Center(
            child: Text(
              '点击头像更换',
              style: TextStyle(fontSize: 11.5, color: tokens.colors.textSecondary),
            ),
          ),
          const SizedBox(height: 24),
          const SectionTitle('基本资料'),
          const SizedBox(height: 12),
          _InputField(controller: _nick, icon: Icons.person_outline, hint: '昵称'),
          _InputField(controller: _bio, icon: Icons.format_quote, hint: '签名'),
          _PrimaryButton(
            label: '保存',
            busyLabel: '保存中…',
            busy: _saving,
            onPressed: _save,
          ),
          const SizedBox(height: 24),
          const SectionTitle('安全'),
          const SizedBox(height: 12),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _securityRow('Passkey 登录', '免密码,使用系统生物识别登录'),
                _securityRow('两步验证', '登录时额外验证一次性验证码'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _securityRow(String title, String desc) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Opacity(
      opacity: 0.5,
      child: InkWell(
        onTap: () => _showSnack(context, '$title功能暂未开放'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.colors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const NoraBadge('即将支持'),
                      ],
                    ),
                    const SizedBox(height: 3),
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
              Icon(Icons.chevron_right, size: 18, color: tokens.colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// 云服务器配置页(/account/server):测试连接只探测不写配置,保存才写入。
class CloudServerPage extends ConsumerStatefulWidget {
  const CloudServerPage({super.key});

  @override
  ConsumerState<CloudServerPage> createState() => _CloudServerPageState();
}

class _CloudServerPageState extends ConsumerState<CloudServerPage> {
  late final TextEditingController _addr;
  bool _testing = false;
  bool _saving = false;
  bool _scanning = false;
  bool _showDevices = false;

  @override
  void initState() {
    super.initState();
    _addr = TextEditingController(
      text: ref.read(cloudServerProvider).serverUrl ?? '',
    );
  }

  @override
  void dispose() {
    _addr.dispose();
    super.dispose();
  }

  /// 测试连接:仅本地模拟探测,不写入 [cloudServerProvider]。
  Future<void> _test() async {
    if (_testing || _saving) return;
    if (!_isValidServerUrl(_addr.text)) {
      _showSnack(context, '请输入合法的服务器地址(以 http:// 或 https:// 开头)');
      return;
    }
    setState(() => _testing = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() => _testing = false);
    _showSnack(context, '连接测试通过,延迟 23ms(演示)');
  }

  Future<void> _save() async {
    if (_saving || _testing) return;
    final url = _addr.text.trim();
    if (!_isValidServerUrl(url)) {
      _showSnack(context, '请输入合法的服务器地址(以 http:// 或 https:// 开头)');
      return;
    }
    setState(() => _saving = true);
    final error = await ref.read(cloudServerProvider.notifier).connect(url);
    if (!mounted) return;
    setState(() => _saving = false);
    _showSnack(context, error == null ? '配置已保存并连接' : '连接失败:$error');
  }

  void _scan() {
    if (_scanning) return;
    setState(() {
      _scanning = true;
      _showDevices = false;
    });
  }

  void _finishScan() {
    if (!mounted || !_scanning) return;
    setState(() {
      _scanning = false;
      _showDevices = true;
    });
    _showSnack(context, '发现 2 台设备(演示)');
  }

  void _pickDevice(String name, String ip) {
    setState(() => _addr.text = 'http://$ip');
    _showSnack(context, '已选择「$name」');
  }

  Future<void> _disconnect() async {
    final ok = await showNoraConfirmDialog(
      context,
      title: '断开连接',
      message: '断开后云同步、检查更新、分享与一起听将不可用。',
      okText: '断开连接',
      danger: true,
    );
    if (ok != true || !mounted) return;
    ref.read(cloudServerProvider.notifier).disconnect();
    _showSnack(context, '已断开连接');
  }

  Future<void> _clear() async {
    final ok = await showNoraConfirmDialog(
      context,
      title: '删除配置',
      message: '删除后将清除已保存的服务器地址,云同步、分享与一起听将不可用。',
      okText: '删除',
      danger: true,
    );
    if (ok != true || !mounted) return;
    ref.read(cloudServerProvider.notifier).clear();
    setState(() => _addr.text = '');
    _showSnack(context, '已删除服务器配置');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final server = ref.watch(cloudServerProvider);
    final configured = server.serverUrl != null;
    return SubPageScaffold(
      title: '云服务器配置',
      backFallback: '/account',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '服务器地址',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                _InputField(
                  controller: _addr,
                  icon: Icons.link,
                  hint: 'http(s)://host:port',
                ),
                Row(
                  children: [
                    Expanded(
                      child: _PrimaryButton(
                        label: '测试连接',
                        busyLabel: '测试中…',
                        busy: _testing,
                        onPressed: _test,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _GhostBar(
                        label: '局域网扫描',
                        busyLabel: '扫描中…',
                        busy: _scanning,
                        onPressed: _scan,
                      ),
                    ),
                  ],
                ),
                if (_scanning) ...[
                  const SizedBox(height: 12),
                  _TimedProgress(
                    duration: const Duration(milliseconds: 1600),
                    onEnd: _finishScan,
                  ),
                ],
                const SizedBox(height: 12),
                _PrimaryButton(
                  label: '保存配置',
                  busyLabel: '保存中…',
                  busy: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
          if (_showDevices) ...[
            const SizedBox(height: 24),
            const SectionTitle('发现的设备'),
            const SizedBox(height: 12),
            PanelCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  _deviceRow('NovaHome Server', '192.168.1.8:8080', true),
                  _deviceRow('书房 NAS', '192.168.1.21:8080', false),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          const SectionTitle('连接状态'),
          const SizedBox(height: 12),
          PanelCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StatusDot(
                      color: server.connected
                          ? tokens.colors.success
                          : configured
                          ? tokens.colors.danger
                          : tokens.colors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        !configured
                            ? '未配置云服务器'
                            : server.connected
                            ? '已连接 · ${server.serverName}'
                            : '未连接 · ${server.serverName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ),
                    if (configured)
                      NoraBadge(
                        server.connected ? '正常' : '已断开',
                        kind: server.connected
                            ? NoraBadgeKind.ok
                            : NoraBadgeKind.blocked,
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    configured
                        ? '${server.serverUrl} · 延迟 ${server.latencyMs ?? '--'}ms · ${server.version ?? '--'}'
                        : '不配置也能正常听歌,云同步/分享/一起听不可用',
                    style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                  ),
                ),
                if (server.connected)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: _GhostBar(
                      label: '断开连接',
                      danger: true,
                      onPressed: _disconnect,
                    ),
                  ),
                if (configured)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _GhostBar(
                      label: '删除配置',
                      danger: true,
                      onPressed: _clear,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionTitle('服务器能力'),
          const SizedBox(height: 12),
          Opacity(
            opacity: server.connected ? 1 : 0.5,
            child: PanelCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  for (final cap in const ['账号与登录', '云同步', '分享服务', '一起听房间'])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        children: [
                          Icon(Icons.check, size: 16, color: tokens.colors.success),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              cap,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: tokens.colors.textPrimary,
                              ),
                            ),
                          ),
                          const NoraBadge('支持', kind: NoraBadgeKind.ok),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _deviceRow(String name, String ip, bool current) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return InkWell(
      onTap: () => _pickDevice(name, ip),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            GradientIcon(
              colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
              size: 36,
              child: const Icon(
                Icons.dns_outlined,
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
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    ip,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                  ),
                ],
              ),
            ),
            if (current) const NoraBadge('当前', kind: NoraBadgeKind.ok),
          ],
        ),
      ),
    );
  }
}

class _SyncCat {
  _SyncCat({
    required this.name,
    required this.unit,
    required this.local,
    required this.cloud,
    required this.at,
    required this.colors,
    required this.icon,
    required this.auto,
  });

  final String name;
  final String unit;
  int local;
  int cloud;
  String at;
  final List<Color> colors;
  final IconData icon;
  bool auto;
  bool syncing = false;
}

/// 云同步页(/account/sync):未登录空态;登录但未配置云给出去配置提示。
class CloudSyncPage extends ConsumerStatefulWidget {
  const CloudSyncPage({super.key});

  @override
  ConsumerState<CloudSyncPage> createState() => _CloudSyncPageState();
}

class _CloudSyncPageState extends ConsumerState<CloudSyncPage> {
  String _lastSync = '10 分钟前';
  bool _auto = false;
  bool _syncingAll = false;
  String _backup = '每日';

  final List<_SyncCat> _cats = [
    _SyncCat(
      name: '我喜欢的歌曲',
      unit: '首',
      local: 128,
      cloud: 128,
      at: '10 分钟前',
      colors: const [Color(0xFFF472B6), Color(0xFFEF4444)],
      icon: Icons.favorite,
      auto: true,
    ),
    _SyncCat(
      name: '收藏的歌单',
      unit: '个',
      local: 6,
      cloud: 6,
      at: '10 分钟前',
      colors: const [Color(0xFF1D4ED8), Color(0xFF22D3EE)],
      icon: Icons.queue_music,
      auto: true,
    ),
    _SyncCat(
      name: '最近播放',
      unit: '首',
      local: 86,
      cloud: 64,
      at: '昨天 21:30',
      colors: const [Color(0xFF0EA5E9), Color(0xFF34D399)],
      icon: Icons.history,
      auto: false,
    ),
    _SyncCat(
      name: '播放队列',
      unit: '首',
      local: 16,
      cloud: 16,
      at: '10 分钟前',
      colors: const [Color(0xFF8B5CF6), Color(0xFF6366F1)],
      icon: Icons.playlist_play,
      auto: true,
    ),
    _SyncCat(
      name: '应用设置',
      unit: '项',
      local: 12,
      cloud: 12,
      at: '3 天前',
      colors: const [Color(0xFF64748B), Color(0xFF334155)],
      icon: Icons.settings_outlined,
      auto: false,
    ),
  ];

  void _runCat(_SyncCat c, {required bool upload}) {
    if (c.syncing) return;
    setState(() => c.syncing = true);
    _pendingCat = (c, upload);
  }

  (_SyncCat, bool)? _pendingCat;

  void _finishCat() {
    final pending = _pendingCat;
    if (!mounted || pending == null) return;
    final (c, upload) = pending;
    _pendingCat = null;
    setState(() {
      c.syncing = false;
      if (upload) {
        c.cloud = c.local;
      } else {
        c.local = c.cloud;
      }
      c.at = '刚刚';
      _lastSync = '刚刚';
    });
    _showSnack(context, '${upload ? '已上传到云端' : '已同步到本地'}(演示)');
  }

  Future<void> _syncAll() async {
    if (_syncingAll) return;
    setState(() => _syncingAll = true);
    await Future<void>.delayed(const Duration(seconds: 1));
    if (!mounted) return;
    setState(() {
      _syncingAll = false;
      _lastSync = '刚刚';
    });
    _showSnack(context, '同步完成(演示)');
  }

  Future<void> _import() async {
    final ok = await showNoraConfirmDialog(
      context,
      title: '从文件恢复',
      message: '选择 nova-backup.json 备份文件,将覆盖本地对应的同步内容。恢复采用事务导入,失败自动回滚。',
      okText: '选择文件',
    );
    if (ok != true || !mounted) return;
    _showSnack(context, '请选择 nova-backup.json 备份文件(演示)');
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = ref.watch(accountSessionProvider).loggedIn;
    final cloudAvailable = ref.watch(cloudAvailableProvider);
    return SubPageScaffold(
      title: '云同步',
      backFallback: '/account',
      child: !loggedIn
          ? _buildEmpty()
          : !cloudAvailable
          ? _buildNoServer()
          : _buildMain(),
    );
  }

  Widget _buildEmpty() {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 44),
      child: Column(
        children: [
          Opacity(
            opacity: 0.45,
            child: Icon(Icons.sync, size: 42, color: tokens.colors.textSecondary),
          ),
          const SizedBox(height: 12),
          Text(
            '登录后开启云同步',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: tokens.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '登录自建账号后,音乐库里「我喜欢的歌曲」「收藏的歌单」「最近播放」会自动同步到云端;换设备登录也可把云端内容同步回本地。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: tokens.colors.textSecondary,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: 220,
            child: _PrimaryButton(
              label: '去登录',
              onPressed: () => context.push('/account'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoServer() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NoticeBar(
          kind: NoticeBarKind.warn,
          text: '未配置云服务器,同步不可用',
          trailing: MiniPillButton(
            label: '去配置 ›',
            onPressed: () => context.push('/account/server'),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 300,
          child: EmptyState(
            title: '云同步暂不可用',
            description: '配置并连接自建云服务器后,即可同步喜欢的歌曲、歌单与最近播放;不配置也能正常听歌。',
          ),
        ),
      ],
    );
  }

  Widget _buildMain() {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 18),
          child: NoticeBar(
            kind: NoticeBarKind.warn,
            text: '依赖自建云服务,当前为演示数据',
            trailing: NoraBadge('开发中', kind: NoraBadgeKind.dev),
          ),
        ),
        PanelCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              StatusDot(color: tokens.colors.success),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '同步正常',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '上次同步 $_lastSync',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              MiniPillButton(
                label: _syncingAll ? '同步中…' : '立即同步',
                onPressed: _syncingAll ? null : _syncAll,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle('自动同步'),
        const SizedBox(height: 12),
        PanelCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ToggleRow(
                title: '实时自动同步',
                description: _auto ? '内容变化时立即同步到云端' : '关闭时仅手动同步',
                value: _auto,
                onChanged: (v) {
                  setState(() => _auto = v);
                  _showSnack(
                    context,
                    v ? '实时自动同步已开启 · 3 类内容' : '实时自动同步已关闭',
                  );
                },
              ),
              Divider(height: 1, color: tokens.colors.hairline),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '定时备份',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '按频率自动把已选内容备份到云端',
                  style: TextStyle(fontSize: 11.5, color: tokens.colors.textSecondary),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: ChipSelector<String>(
                  options: const [('关闭', '关闭'), ('每日', '每日'), ('每周', '每周')],
                  selected: _backup,
                  onChanged: (v) => setState(() => _backup = v),
                ),
              ),
            ],
          ),
        ),
        if (_auto)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: PanelCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  for (final c in _cats)
                    ToggleRow(
                      title: c.name,
                      description: c.auto ? '变化时实时同步' : '不自动同步,仅手动',
                      value: c.auto,
                      onChanged: (v) => setState(() => c.auto = v),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 24),
        const SectionTitle('同步内容'),
        const SizedBox(height: 12),
        for (final c in _cats) _syncCard(c),
        const SizedBox(height: 12),
        const SectionTitle('本地备份'),
        const SizedBox(height: 12),
        _PrimaryButton(
          label: '导出备份文件',
          icon: Icons.upload_file,
          onPressed: () => _showSnack(
            context,
            '已导出 5 类内容到 Downloads/nova-backup.json(演示)',
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: EntryRow(
            icon: Icons.download_outlined,
            colors: const [Color(0xFF34D399), Color(0xFF0EA5E9)],
            title: '从文件恢复',
            subtitle: '选择 nova-backup.json 备份文件',
            onTap: _import,
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 14),
          child: NoticeBar(
            kind: NoticeBarKind.warn,
            text: '备份仅导出数据与设置,不含已下载的音频文件;恢复采用事务导入,失败自动回滚。',
          ),
        ),
      ],
    );
  }

  Widget _syncCard(_SyncCat c) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final synced = c.local == c.cloud;
    return PanelCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              GradientIcon(
                colors: c.colors,
                child: Icon(c.icon, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: tokens.colors.textPrimary,
                            ),
                          ),
                        ),
                        if (_auto && c.auto) ...[
                          const SizedBox(width: 6),
                          const NoraBadge('实时', kind: NoraBadgeKind.ok),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '本地 ${c.local} ${c.unit} · 云端 ${c.cloud} ${c.unit} · ${c.at}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                synced ? '已同步' : '待同步',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: synced ? tokens.colors.success : tokens.colors.accent,
                ),
              ),
            ],
          ),
          if (c.syncing)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _TimedProgress(
                duration: const Duration(seconds: 1),
                onEnd: _finishCat,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Expanded(
                  child: _GhostBar(
                    label: '上传到云端',
                    onPressed: () => _runCat(c, upload: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PrimaryButton(
                    label: '同步到本地',
                    onPressed: () => _runCat(c, upload: false),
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
