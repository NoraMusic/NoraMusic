import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/features/account/presentation/account_state.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

void _demoSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

/// 系统权限页(/settings/permissions),对应原型 SystemAccessScreen。
/// 状态来自 Android 原生权限查询，申请动作会等待系统授权结果后刷新。
class PermissionsPage extends ConsumerStatefulWidget {
  const PermissionsPage({super.key});

  @override
  ConsumerState<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends ConsumerState<PermissionsPage>
    with WidgetsBindingObserver {
  SystemPermissionStatus? _status;
  bool _checking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _check(silent: true);
    }
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking) return;
    setState(() {
      _checking = true;
      if (!silent) _error = null;
    });
    try {
      final status = await ref
          .read(systemRepositoryProvider)
          .permissionStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '无法读取系统权限状态，请重试');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _open(String permission) async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      await ref.read(systemRepositoryProvider).requestPermission(permission);
      if (!mounted) return;
      setState(() => _checking = false);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      await _check(silent: true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = '无法打开系统设置，请手动授予权限';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final status = _status;
    final permissions = [
      (
        '通知与锁屏播放器',
        '通知权限和媒体通知分类都开启后，系统播放器才能显示',
        'notifications',
        status?.mediaNotification,
      ),
      ('麦克风', '听歌识曲需要录音权限', 'microphone', status?.microphone),
      ('悬浮窗', '悬浮歌词需要该权限', 'overlay', status?.overlay),
      ('后台运行', '避免系统在锁屏后暂停播放和下载', 'background', status?.background),
      ('本地音乐', '扫描设备上的本地音乐文件', 'storage', status?.storage),
    ];
    return SubPageScaffold(
      title: '权限与后台运行',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoticeBar(
            kind: _error == null ? NoticeBarKind.info : NoticeBarKind.warn,
            icon: _error == null
                ? Icons.security_outlined
                : Icons.warning_amber,
            text: _error ?? '权限状态来自系统设置，返回应用后会自动刷新。',
          ),
          const SizedBox(height: 12),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < permissions.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: i == permissions.length - 1
                        ? null
                        : BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: tokens.colors.hairline),
                            ),
                          ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                permissions[i].$1,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                permissions[i].$2,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: tokens.colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        NoraBadge(
                          permissions[i].$4 == null
                              ? '检测中…'
                              : permissions[i].$4!
                              ? '已开启'
                              : '需开启',
                          kind: permissions[i].$4 == true
                              ? NoraBadgeKind.ok
                              : NoraBadgeKind.blocked,
                        ),
                        const SizedBox(width: 8),
                        MiniPillButton(
                          label: permissions[i].$4 == true ? '已开启' : '去开启',
                          warn: permissions[i].$4 != true,
                          onPressed: permissions[i].$4 == true || _checking
                              ? null
                              : () => _open(permissions[i].$3),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const NoticeBar(
            kind: NoticeBarKind.ok,
            icon: Icons.bolt_outlined,
            text: '开启后台运行后，系统会尽量保持锁屏播放和下载任务不中断。',
          ),
          const SizedBox(height: 12),
          NoraPrimaryButton(
            label: _checking ? '检测中…' : '刷新权限状态',
            icon: _checking ? null : Icons.verified_user_outlined,
            loading: _checking,
            onPressed: _check,
          ),
        ],
      ),
    );
  }
}

/// 维护与诊断页(/settings/maintenance),对应原型 MaintenanceScreen。
/// 不暴露密钥;日志区 P0 为空态,诊断信息可复制且标注「原型/会话信息」。
class MaintenancePage extends StatelessWidget {
  const MaintenancePage({super.key});

  static const _diagEntries = [
    ('版本', 'NoraMusic 0.1.0 (P0)'),
    ('平台', 'Flutter'),
    ('播放引擎', '未接入'),
    ('来源状态', '内置 5 平台待接入'),
  ];

  static String get _diagText =>
      'NoraMusic 诊断信息(原型/会话信息)\n'
      '版本: NoraMusic 0.1.0 (P0)\n'
      '平台: Flutter\n'
      '播放引擎: 未接入\n'
      '来源状态: 内置 5 平台待接入';

  Future<void> _copyDiag(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: _diagText));
    if (!context.mounted) return;
    _demoSnack(context, '诊断信息已复制');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return SubPageScaffold(
      title: '维护与诊断',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('错误日志'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '暂无日志',
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      MiniPillButton(label: '导出(已脱敏)'),
                      SizedBox(width: 8),
                      MiniPillButton(label: '清空日志', danger: true),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '日志仅保留最近 30 天，自动脱敏 URL 查询参数与令牌。',
                    style: TextStyle(
                      fontSize: 11,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('数据迁移'),
          const SizedBox(height: 10),
          PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '数据库迁移',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    const NoraBadge('未接入', kind: NoraBadgeKind.blocked),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Drift 持久化接入后显示迁移记录',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('诊断信息'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              children: [
                for (final (k, v) in _diagEntries)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          k,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            v,
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: tokens.colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => _copyDiag(context),
                      child: const Text('复制诊断信息'),
                    ),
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

/// 检查更新页(/settings/update),对应原型 UpdateScreen。
/// 未配置云服务器时绝不显示「已是最新」,点击检查更新弹确认框引导配置。
class UpdatePage extends ConsumerStatefulWidget {
  const UpdatePage({super.key});

  @override
  ConsumerState<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends ConsumerState<UpdatePage> {
  bool _autoCheck = true;
  bool _checking = false;

  Future<void> _check(bool cloudAvailable) async {
    if (!cloudAvailable) {
      final ok = await showNoraConfirmDialog(
        context,
        title: '需要云服务器',
        message: '检查更新通过你配置的自建云服务器下发。请先连接云服务器后再检查更新。',
      );
      if (!mounted) return;
      if (ok == true) context.push('/account/server');
      return;
    }
    if (_checking) return;
    setState(() => _checking = true);
    await Future<void>.delayed(const Duration(seconds: 1));
    if (!mounted) return;
    setState(() => _checking = false);
    _demoSnack(context, '检查更新演示：服务端元数据 P2 接入');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final cloudAvailable = ref.watch(cloudAvailableProvider);
    final serverName = ref.watch(
      cloudServerProvider.select((c) => c.serverName ?? c.serverUrl),
    );
    return SubPageScaffold(
      title: '检查更新',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoticeBar(
            kind: cloudAvailable ? NoticeBarKind.info : NoticeBarKind.warn,
            icon: cloudAvailable ? Icons.dns_outlined : null,
            text: cloudAvailable
                ? '更新通道：${serverName ?? '云服务器'}'
                : '未配置云服务器，无法检查更新',
            trailing: cloudAvailable
                ? const NoraBadge('已连接', kind: NoraBadgeKind.ok)
                : GestureDetector(
                    onTap: () => context.push('/account/server'),
                    child: Text(
                      '去配置 ›',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: tokens.colors.accent,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: Column(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [tokens.colors.accent, tokens.colors.accent],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.colors.accent.withValues(alpha: 0.4),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'N',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'NoraMusic',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'v0.1.0 · P0 构建',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                NoraPrimaryButton(
                  label: _checking ? '检查中…' : '检查更新',
                  icon: _checking ? null : Icons.system_update_alt,
                  loading: _checking,
                  onPressed: _checking ? null : () => _check(cloudAvailable),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ToggleRow(
                    title: '启动时自动检查更新',
                    value: _autoCheck,
                    onChanged: (v) => setState(() => _autoCheck = v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('更新日志'),
          const SizedBox(height: 10),
          PanelCard(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '暂无更新日志',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('关于'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                _aboutRow(
                  context,
                  '开源协议',
                  trailing: Text(
                    'MIT',
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ),
                _aboutRow(
                  context,
                  '项目地址',
                  trailing: Text(
                    'github.com',
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ),
                _aboutRow(
                  context,
                  '意见反馈',
                  badge: const NoraBadge('即将支持'),
                  trailing: Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: tokens.colors.textSecondary,
                  ),
                  last: true,
                  onTap: () => _demoSnack(context, '意见反馈入口暂未开放'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _aboutRow(
    BuildContext context,
    String title, {
    required Widget trailing,
    Widget? badge,
    VoidCallback? onTap,
    bool last = false,
  }) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: last
            ? null
            : BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: tokens.colors.hairline),
                ),
              ),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                  if (badge != null) ...[const SizedBox(width: 7), badge],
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

/// 悬浮歌词页(/settings/floating-lyrics),对应原型 FloatingLyricsScreen。
/// 实时预览跟随字号/颜色/对齐/遮罩;全部设置均为 P0 本地状态,
/// 未授权不显示成功,权限请求仅演示提示。
class FloatingLyricsPage extends StatefulWidget {
  const FloatingLyricsPage({super.key});

  @override
  State<FloatingLyricsPage> createState() => _FloatingLyricsPageState();
}

class _FloatingLyricsPageState extends State<FloatingLyricsPage> {
  static const _colors = [
    Color(0xFFFFFFFF),
    Color(0xFF3B82F6),
    Color(0xFF22D3EE),
    Color(0xFFFBBF24),
    Color(0xFF34D399),
  ];

  bool _show = true;
  bool _lock = false;
  bool _dual = false;
  bool _anim = true;
  double _size = 15;
  Color _color = Colors.white;
  int _align = 1;
  double _mask = 45;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final align = [TextAlign.left, TextAlign.center, TextAlign.right][_align];
    return SubPageScaffold(
      title: '悬浮歌词',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoticeBar(
            kind: NoticeBarKind.warn,
            text: '悬浮窗权限需系统授权，点击前往开启',
            trailing: Icon(
              Icons.chevron_right,
              size: 15,
              color: tokens.colors.textSecondary,
            ),
            onTap: () => context.push('/settings/permissions'),
          ),
          const SizedBox(height: 16),
          const SectionTitle('实时预览'),
          const SizedBox(height: 10),
          Container(
            height: 110,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.shape.md),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tokens.colors.surfaceVariant, tokens.colors.surface],
              ),
              border: Border.all(color: tokens.colors.hairline),
            ),
            padding: const EdgeInsets.all(18),
            alignment: Alignment.center,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: _mask / 100),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '耳机里的旋律 陪我走过人海',
                textAlign: align,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: _size,
                  fontWeight: FontWeight.w600,
                  color: _color,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('行为'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                ToggleRow(
                  title: '显示悬浮歌词',
                  description: '在桌面悬浮窗显示当前歌词',
                  value: _show,
                  onChanged: (v) => setState(() => _show = v),
                ),
                ToggleRow(
                  title: '锁定位置',
                  description: '锁定后不可拖动，防止误触',
                  value: _lock,
                  onChanged: (v) => setState(() => _lock = v),
                ),
                ToggleRow(
                  title: '双行显示',
                  description: '当前行 + 下一行预告',
                  value: _dual,
                  onChanged: (v) => setState(() => _dual = v),
                ),
                ToggleRow(
                  title: '滚动动画',
                  description: '歌词切换时的平滑滚动效果',
                  value: _anim,
                  onChanged: (v) => setState(() => _anim = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('样式'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NoraSlider(
                  label: '字号',
                  valueText: '${_size.round()}px',
                  value: _size,
                  min: 12,
                  max: 24,
                  onChanged: (v) => setState(() => _size = v),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 8),
                  child: Text(
                    '颜色',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final c in _colors)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: GestureDetector(
                          onTap: () => setState(() => _color = c),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _color == c
                                    ? tokens.colors.accent
                                    : tokens.colors.hairline,
                                width: _color == c ? 3 : 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 8),
                  child: Text(
                    '对齐',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                ),
                ChipSelector<int>(
                  options: const [(0, '左'), (1, '中'), (2, '右')],
                  selected: _align,
                  onChanged: (v) => setState(() => _align = v),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: NoraSlider(
                    label: '背景遮罩',
                    valueText: '${_mask.round()}%',
                    value: _mask,
                    min: 0,
                    max: 90,
                    onChanged: (v) => setState(() => _mask = v),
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

/// 蓝牙歌词页(/settings/bluetooth-lyrics),对应原型 BtLyricsScreen。
/// 不伪造已配对设备,发送测试歌词仅演示提示。
class BluetoothLyricsPage extends StatefulWidget {
  const BluetoothLyricsPage({super.key});

  @override
  State<BluetoothLyricsPage> createState() => _BluetoothLyricsPageState();
}

class _BluetoothLyricsPageState extends State<BluetoothLyricsPage> {
  bool _sendCurrent = true;
  bool _sendFull = false;
  String _format = '歌名 - 歌手';
  bool _sending = false;

  Future<void> _sendTest() async {
    if (_sending) return;
    setState(() => _sending = true);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    setState(() => _sending = false);
    _demoSnack(context, '蓝牙歌词发送 P2 接入');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return SubPageScaffold(
      title: '蓝牙歌词',
      trailing: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const NoticeBar(
            kind: NoticeBarKind.warn,
            text: '车机歌词显示协议各异，待真实车机验收。',
          ),
          const SizedBox(height: 16),
          const SectionTitle('发送内容'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                ToggleRow(
                  title: '发送当前行',
                  description: '仅同步正在播放的一行歌词',
                  value: _sendCurrent,
                  onChanged: (v) => setState(() => _sendCurrent = v),
                ),
                ToggleRow(
                  title: '发送完整歌词',
                  description: '设备支持时同步整首歌词',
                  value: _sendFull,
                  onChanged: (v) => setState(() => _sendFull = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('已配对设备'),
          const SizedBox(height: 10),
          PanelCard(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '暂无已配对设备',
                    style: TextStyle(
                      fontSize: 13,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '蓝牙设备发现 P2 接入',
                  style: TextStyle(
                    fontSize: 11,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('显示格式'),
          const SizedBox(height: 10),
          ChipSelector<String>(
            options: const [('歌名 - 歌手', '歌名 - 歌手'), ('仅歌词', '仅歌词')],
            selected: _format,
            onChanged: (v) => setState(() => _format = v),
          ),
          const SizedBox(height: 16),
          NoraPrimaryButton(
            label: _sending ? '发送中…' : '发送测试歌词',
            icon: _sending ? null : Icons.send_outlined,
            loading: _sending,
            onPressed: _sendTest,
          ),
        ],
      ),
    );
  }
}

/// 音频输出设备页(/settings/output),参考原型 AudioOutputCompareScreen。
/// 外接设备枚举与切换 P2 接入;对比试听分区保留为静态示意并标注演示。
class OutputDevicesPage extends StatelessWidget {
  const OutputDevicesPage({super.key, this.backFallback = '/settings'});

  final String backFallback;

  static const _waveA = [
    42.0,
    70.0,
    55.0,
    88.0,
    64.0,
    96.0,
    58.0,
    78.0,
    50.0,
    66.0,
  ];
  static const _waveB = [
    36.0,
    62.0,
    48.0,
    80.0,
    58.0,
    90.0,
    52.0,
    70.0,
    44.0,
    60.0,
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return SubPageScaffold(
      title: '输出设备',
      backFallback: backFallback,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('输出设备'),
          const SizedBox(height: 10),
          PanelCard(
            child: Column(
              children: [
                Row(
                  children: [
                    GradientIcon(
                      colors: [tokens.colors.accent, tokens.colors.accent],
                      child: const Icon(
                        Icons.volume_up_outlined,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '本机扬声器',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '系统默认输出',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const NoraBadge('当前', kind: NoraBadgeKind.ok),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1, color: tokens.colors.hairline),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Column(
                    children: [
                      Text(
                        '未检测到外接音频设备',
                        style: TextStyle(
                          fontSize: 13,
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '系统音频设备切换 P2 接入',
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const NoticeBar(text: '蓝牙耳机 / A2DP 等外接设备枚举与切换将在 P2 接入系统音频路由。'),
          const SizedBox(height: 18),
          const SectionTitle(
            '对比试听',
            trailing: NoraBadge('演示', kind: NoraBadgeKind.dev),
          ),
          const SizedBox(height: 10),
          _CompareCard(
            tokens: tokens,
            icon: Icons.volume_up_outlined,
            name: 'A · 本机扬声器',
            sub: '立体声 · 48kHz · 系统默认',
            heights: _waveA,
            active: true,
          ),
          _CompareCard(
            tokens: tokens,
            icon: Icons.bluetooth_outlined,
            name: 'B · 蓝牙耳机(示意)',
            sub: 'AAC · 44.1kHz · 延迟约 120ms',
            heights: _waveB,
            active: false,
          ),
          Text(
            '波形为静态示意;A/B 对比试听与真实音频路由切换 P2 接入。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: tokens.colors.textSecondary,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompareCard extends StatelessWidget {
  const _CompareCard({
    required this.tokens,
    required this.icon,
    required this.name,
    required this.sub,
    required this.heights,
    required this.active,
  });

  final NoraThemeTokens tokens;
  final IconData icon;
  final String name;
  final String sub;
  final List<double> heights;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: tokens.shape.rLg,
        border: Border.all(
          color: active ? tokens.colors.accent : tokens.colors.hairline,
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              GradientIcon(
                colors: [tokens.colors.accent, tokens.colors.accent],
                size: 44,
                radius: 13,
                child: Icon(icon, size: 20, color: Colors.white),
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
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: SizedBox(
              height: 44,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < heights.length; i++) ...[
                    if (i > 0) const SizedBox(width: 3),
                    Expanded(
                      child: Container(
                        height: 44.0 * heights[i] / 100,
                        decoration: BoxDecoration(
                          gradient: active
                              ? LinearGradient(
                                  colors: [
                                    tokens.colors.accent,
                                    tokens.colors.accent,
                                  ],
                                )
                              : null,
                          color: active ? null : tokens.colors.surfaceVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
