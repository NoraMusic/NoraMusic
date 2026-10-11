import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

/// 系统权限页(/settings/permissions),对应原型 SystemAccessScreen。
/// 状态来自 Android 原生权限查询，申请动作会等待系统授权结果后刷新。
class PermissionsPage extends ConsumerStatefulWidget {
  /// 构造系统权限页。
  const PermissionsPage({super.key});

  @override
  ConsumerState<PermissionsPage> createState() => _PermissionsPageState();
}

/// 权限页状态：查询各项系统权限开关，申请授权并在回到前台后自动重新检测。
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

  /// 系统侧授权结果没有回调，回到前台时静默重查一次权限状态以刷新徽标。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _check(silent: true);
    }
  }

  /// 从原生侧读取权限状态；[silent] 用于后台自动重查，期间不清掉已有错误提示。
  /// 查询互斥：_checking 期间直接返回，避免生命周期刷新与手动刷新并发。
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

  /// 跳转系统授权页申请指定权限；授权页关闭后留短暂延迟再静默重查，等待系统状态落定。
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

/// 悬浮歌词页(/settings/floating-lyrics):悬浮窗歌词的显示开关、行为与样式配置,
/// 顶部预览区随选项实时变化;配置目前仅保存在页面内存中,未持久化。
class FloatingLyricsPage extends StatefulWidget {
  /// 构造悬浮歌词页。
  const FloatingLyricsPage({super.key});

  @override
  State<FloatingLyricsPage> createState() => _FloatingLyricsPageState();
}

/// 悬浮歌词页状态:持有字号、颜色、对齐、遮罩等草稿配置,通过 setState 驱动预览。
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
