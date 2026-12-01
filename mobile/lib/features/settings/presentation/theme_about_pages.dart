import 'package:flutter/material.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_animations.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/services/theme_file_source.dart';
import 'package:noramusic/domain/services/theme_link_source.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/theme_store/application/theme_store_controller.dart';
import 'package:noramusic/features/theme_store/domain/theme_store_item.dart';
import 'package:noramusic/features/settings/application/about_controller.dart';
import 'package:noramusic/features/settings/presentation/appearance_pages.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/theme_mode_controller.dart';
import 'package:noramusic/theme/theme_repository.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/download_progress_panel.dart';
import 'package:noramusic/core/services/download_progress.dart';

/// 主题设置 —— 形态是**主题商店**,不再是「配色选择器」。
///
/// 旧页面的模式与配色入口随新主题系统下线:本期只有一套浅色 token,
/// 「模式」无从谈起;5 套配色
/// 是调色板换肤,只能改主色与背景渐变,无法表达卡片形态、封面圆角、
/// 导航材质 —— 与「可安装第三方主题」的目标不是同一条路。
///
/// 保留的是这个页面的**位置**与**路由**(`ValueKey('route-themeSettings')`,
/// 路由 `/settings/theme`),替换的是它的内容:
///
/// - 当前主题卡片     —— 现在生效的是哪一套
/// - 已安装主题列表   —— 用户装过的,可激活 / 卸载
/// - 导入主题         —— 本地 `.noratheme` 文件或公开 HTTPS 链接
/// - 在线主题商店     —— 当前后端提供的主题库
/// - 恢复默认外观     —— 回到内置 Nora Light
class ThemeSettingsPage extends ConsumerStatefulWidget {
  /// 创建主题设置页。
  const ThemeSettingsPage({super.key});

  @override
  ConsumerState<ThemeSettingsPage> createState() => _ThemeSettingsPageState();
}

/// 主题设置页的状态：维护导入忙碌/错误标记，并编排安装、卸载、升级、恢复默认操作。
class _ThemeSettingsPageState extends ConsumerState<ThemeSettingsPage> {
  bool _importing = false;
  String? _importError;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;
    final themeState = ref.watch(themeControllerProvider);
    final storeState = ref.watch(themeStoreControllerProvider);
    final settings = ref.watch(settingsProvider);
    final appearance = ref.watch(appearanceControllerProvider);

    // 已安装主题不含内置主题；本地、链接和商店主题都可卸载。
    final installed = themeState.installed.toList();
    final activeId = themeState.active.id;

    return SubPageScaffold(
      key: const ValueKey('route-themeSettings'),
      title: '主题设置',
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SettingsSectionHeader('外观模式'),
            _ThemeModeSelector(),

            const SettingsSectionHeader('当前主题'),
            _ActiveThemeCard(theme: themeState.active),

            if (themeState.error != null) ...[
              const SizedBox(height: 12),
              NoticeBar(kind: NoticeBarKind.warn, text: themeState.error!),
            ],

            const SettingsSectionHeader('导入主题'),
            _ThemeImportCard(
              importing: _importing,
              error: _importError,
              onLocal: _installFromFile,
              onLink: _installFromLink,
            ),

            const SettingsSectionHeader('个性化'),
            SettingsGroupCard(
              children: [
                EntryRow(
                  inGroup: true,
                  icon: Icons.font_download_outlined,
                  title: '字体设置',
                  subtitle: appearance.fontMode == AppearanceFontMode.theme
                      ? '跟随主题'
                      : '自定义：${appearance.font?.name ?? '加载中'}',
                  onTap: () => context.push('/settings/theme/font'),
                ),
                EntryRow(
                  inGroup: true,
                  icon: Icons.album_outlined,
                  title: '播放模式',
                  subtitle: switch (appearance.playbackMode) {
                    AppearancePlaybackMode.theme => '跟随主题',
                    AppearancePlaybackMode.immersive => '沉浸模式',
                    AppearancePlaybackMode.vinyl => '黑胶模式',
                    AppearancePlaybackMode.coverFocus => '封面渐变',
                    AppearancePlaybackMode.coverOnly => '纯封面',
                  },
                  onTap: () => context.push('/settings/theme/playback'),
                ),
                EntryRow(
                  inGroup: true,
                  icon: Icons.play_circle_outline_rounded,
                  title: '播放控件',
                  subtitle: appearance.playbackControlsStyle.label,
                  onTap: () => context.push('/settings/theme/playback-controls'),
                ),
                EntryRow(
                  inGroup: true,
                  icon: Icons.wallpaper_outlined,
                  title: '背景图片',
                  subtitle:
                      appearance.backgroundMode == AppearanceBackgroundMode.theme
                      ? '跟随主题'
                      : '自定义背景',
                  onTap: () => context.push('/settings/theme/background'),
                ),
              ],
            ),

            const SettingsSectionHeader('在线主题商店'),

            // 在线主题商店入口
            PanelCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '连接自己的后端，浏览管理员上传和发布的主题。'
                    '已下载主题是否离线可用，由后端安全策略决定。',
                    style: t.typo.caption.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  NoraPrimaryButton(
                    onPressed: () => context.push('/settings/theme/store'),
                    icon: Icons.storefront_outlined,
                    label: '进入主题商店',
                    fullWidth: true,
                  ),
                ],
              ),
            ),

            SettingsSectionHeader(
              '已安装主题',
              trailing: installed.isEmpty
                  ? null
                  : Text(
                      '${installed.length} 套',
                      style: t.typo.numeric.copyWith(color: c.textTertiary),
                    ),
            ),
            if (storeState.isCheckingUpdates) ...[
              const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: 8),
            ],
            if (storeState.updateCheckError != null) ...[
              NoticeBar(
                kind: NoticeBarKind.warn,
                text: '主题版本检查失败，当前主题仍可正常使用。',
                trailing: TextButton(
                  onPressed: () =>
                      ref.read(themeStoreControllerProvider.notifier).refresh(),
                  child: const Text('重试'),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (installed.isEmpty)
              _EmptyInstalled(space: t.space.xs)
            else
              for (final theme in installed)
                _InstalledThemeRow(
                  theme: theme,
                  active: theme.id == activeId,
                  update: storeState.updateFor(theme.id),
                  updating: storeState.upgradingThemeId == theme.id,
                  progress: storeState.upgradingThemeId == theme.id
                      ? storeState.downloadProgress
                      : null,
                  onActivate: () => ref
                      .read(themeControllerProvider.notifier)
                      .activate(theme.id),
                  onUninstall: () => _uninstall(theme),
                  onUpgrade: (latest) => _upgrade(theme, latest),
                ),

            // 磨玻璃效果开关
            const SizedBox(height: 14),
            SettingsGroupCard(
              children: [
                ToggleRow(
                  title: '磨玻璃效果',
                  description: '半透明卡片与背景模糊，关闭可提升低端设备性能',
                  value: settings.frostedGlass,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  onChanged: ref.read(settingsProvider.notifier).setFrostedGlass,
                ),
              ],
            ),

            const SizedBox(height: 22),
            NoraSecondaryButton(
              onPressed: themeState.isDefault ? null : _restoreDefaults,
              icon: Icons.restore_rounded,
              label: '恢复默认外观',
              fullWidth: true,
            ),

            // 主题写盘失败(磁盘满、权限等)时的统一出口 —— 与设置页其它
            // 持久化共用同一个错误通道。
            ValueListenableBuilder<String?>(
              valueListenable: ref.watch(libraryPersistenceProvider).error,
              builder: (context, error, _) => error == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            error,
                            style: t.typo.caption.copyWith(color: c.danger),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  /// 从本地文件挑选并导入 `.noratheme` 主题包;导入进行中时忽略重复触发。
  Future<void> _installFromFile() async {
    if (_importing) return;
    await _runImport(() => ref.read(themeFileSourceProvider).pick());
  }

  /// 弹窗索取 HTTPS 主题链接并导入。
  /// 先在前端校验链接可解析,避免把明显非法的输入交给网络层。
  Future<void> _installFromLink() async {
    if (_importing) return;
    var input = '';
    final address = await showDialog<String>(
      context: context,
      builder: (dialogContext) => NoraGlassDialog(
        title: const Text('从在线链接导入'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'HTTPS 主题链接',
            hintText: 'https://example.com/theme.noratheme',
          ),
          onChanged: (value) => input = value,
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(input.trim()),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (!mounted || address == null || address.isEmpty) return;
    final uri = Uri.tryParse(address);
    if (uri == null) {
      setState(() => _importError = '请输入有效的 HTTPS 主题链接');
      return;
    }
    await _runImport(
      () => ref.read(themeLinkSourceProvider).fetch(uri),
      source: AppThemeSource.onlineLink,
    );
  }

  /// 导入的公共流程:置忙碌态 → 拉取主题包字节 → 交给主题控制器安装。
  /// 分类捕获包结构 / 链接下载 / 未知异常,统一转成页面内可见的错误文案;
  /// 异步回调前都检查 mounted,防止页面销毁后 setState。
  Future<void> _runImport(
    Future<PickedThemeFile?> Function() fetch, {
    AppThemeSource source = AppThemeSource.local,
  }) async {
    if (_importing) return;
    setState(() {
      _importing = true;
      _importError = null;
    });
    try {
      final picked = await fetch();
      if (picked == null) return;
      final theme = await ref
          .read(themeControllerProvider.notifier)
          .installPackage(picked.bytes, source: source);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text('已安装「${theme.name}」')));
    } on NoraThemeBundleException catch (error) {
      if (mounted) setState(() => _importError = error.message);
    } on ThemeLinkException catch (error) {
      if (mounted) setState(() => _importError = error.message);
    } on Object catch (error) {
      if (mounted) setState(() => _importError = '主题导入失败：$error');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  /// 卸载前先弹确认框;若卸载的是当前生效主题,提示会说明卸载后回到默认外观。
  Future<void> _uninstall(AppTheme theme) async {
    final confirmed = await showNoraConfirmDialog(
      context,
      title: '卸载「${theme.name}」？',
      message: theme.id == ref.read(themeControllerProvider).active.id
          ? '这是当前正在使用的主题，卸载后将回到默认外观。'
          : '卸载后需要重新安装才能再次使用。',
    );
    if (confirmed != true || !mounted) return;
    await ref.read(themeControllerProvider.notifier).uninstall(theme.id);
  }

  /// 走主题商店控制器把已安装主题升级到商店最新版本;
  /// 升级失败不抛出到 UI 层,只提示原主题仍然保留,避免用户以为主题丢了。
  Future<void> _upgrade(AppTheme theme, ThemeStoreItem latest) async {
    try {
      await ref
          .read(themeStoreControllerProvider.notifier)
          .upgradeInstalledTheme(theme, latest);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('「${latest.name}」已升级到 v${latest.version}')),
      );
    } on Object catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: Text('主题升级失败，原主题仍然保留')));
    }
  }

  /// 确认后将当前主题切回内置 Nora Light;只切回默认,不删除已安装主题。
  Future<void> _restoreDefaults() async {
    final confirmed = await showNoraConfirmDialog(
      context,
      title: '恢复默认外观？',
      message: '回到内置主题 Nora Light。已安装的主题会保留。',
    );
    if (confirmed != true || !mounted) return;
    await ref.read(themeControllerProvider.notifier).resetToDefault();
  }
}

/// 当前生效主题的卡片。用主题自己的颜色渲染色板 —— 卡片本身就是
/// 「这套主题长什么样」的预览,比一行名字有信息量得多。
class _ActiveThemeCard extends StatelessWidget {
  const _ActiveThemeCard({required this.theme});

  final AppTheme theme;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;
    final tc = theme.tokens.colors;

    return PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  theme.name,
                  style: t.typo.heading.copyWith(color: c.textPrimary),
                ),
              ),
              NoraBadge(_sourceLabel(theme.source), kind: NoraBadgeKind.ok),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            theme.description,
            style: t.typo.caption.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 14),
          // 色板:底色 / 卡片 / 强调 / 主文字。四个点足以让人认出是哪一套。
          Row(
            children: [
              for (final swatch in [
                tc.canvas,
                tc.surfaceSunken,
                tc.accent,
                tc.textPrimary,
              ])
                Padding(
                  padding: EdgeInsets.only(right: t.space.sm),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: swatch,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.hairline, width: 1),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 主题导入卡片：本地文件和在线链接共用忙碌/错误状态。
class _ThemeImportCard extends StatelessWidget {
  const _ThemeImportCard({
    required this.importing,
    required this.error,
    required this.onLocal,
    required this.onLink,
  });

  final bool importing;
  final String? error;
  final VoidCallback onLocal;
  final VoidCallback onLink;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;
    return PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '仅支持包含 manifest.json 和 theme.json 的 .noratheme ZIP 主题包。'
            '导入后会保存在本机，不会自动切换当前主题。',
            style: t.typo.caption.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          NoraPrimaryButton(
            onPressed: importing ? null : onLocal,
            loading: importing,
            icon: importing ? null : Icons.folder_open_outlined,
            label: importing ? '正在导入…' : '从本地文件导入',
            fullWidth: true,
          ),
          const SizedBox(height: 10),
          NoraSecondaryButton(
            onPressed: importing ? null : onLink,
            icon: Icons.link_outlined,
            label: '从在线链接导入',
            fullWidth: true,
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            NoticeBar(kind: NoticeBarKind.warn, text: error!),
          ],
        ],
      ),
    );
  }
}

/// 已安装主题的列表行：预览色块 + 激活/卸载/升级入口，升级中展示下载进度。
class _InstalledThemeRow extends StatefulWidget {
  const _InstalledThemeRow({
    required this.theme,
    required this.active,
    required this.onActivate,
    required this.onUninstall,
    required this.update,
    required this.updating,
    this.progress,
    required this.onUpgrade,
  });

  final AppTheme theme;
  final bool active;
  final VoidCallback onActivate;
  final VoidCallback onUninstall;
  final ThemeStoreItem? update;
  final bool updating;
  final DownloadProgress? progress;
  final ValueChanged<ThemeStoreItem> onUpgrade;

  @override
  State<_InstalledThemeRow> createState() => _InstalledThemeRowState();
}

/// 已安装主题行的状态：仅持有悬停标记，用于右移微动效和卸载按钮显隐。
class _InstalledThemeRowState extends State<_InstalledThemeRow> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Padding(
        padding: EdgeInsets.only(bottom: t.space.sm),
        child: AnimatedContainer(
          duration: NoraAnimations.standard,
          curve: NoraAnimations.easeOut,
          transform: Matrix4.identity()
            ..translateByDouble(
              _isHovered ? NoraAnimations.hoverSlideRight : 0.0,
              0.0,
              0.0,
              1.0,
            ),
          child: PanelCard(
            padding: EdgeInsets.symmetric(
              horizontal: t.space.lg,
              vertical: t.space.md,
            ),
            onTap: widget.active ? null : widget.onActivate,
            child: Row(
              children: [
                // 主题预览色块
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        widget.theme.tokens.colors.accent,
                        widget.theme.tokens.colors.accentPress,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: widget.theme.tokens.colors.accent.withValues(
                          alpha: 0.3,
                        ),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      widget.theme.name.substring(0, 1).toUpperCase(),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: t.space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.theme.name,
                        style: t.typo.body.copyWith(
                          color: c.textPrimary,
                          fontWeight: widget.active
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                      if (widget.progress != null) ...[
                        const SizedBox(height: 6),
                        DownloadProgressPanel(progress: widget.progress!),
                      ],
                      const SizedBox(height: 2),
                      Text(
                        widget.active
                            ? '使用中'
                            : _sourceLabel(widget.theme.source),
                        style: t.typo.label.copyWith(
                          color: widget.active ? c.accent : c.textTertiary,
                          fontWeight: widget.active ? FontWeight.w600 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.update != null)
                  TextButton.icon(
                    onPressed: widget.updating
                        ? null
                        : () => widget.onUpgrade(widget.update!),
                    icon: widget.updating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(
                            Icons.system_update_alt_outlined,
                            size: 18,
                          ),
                    label: Text(widget.updating ? '升级中…' : '升级'),
                  )
                else
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: _isHovered ? 1.0 : 0.6,
                    child: IconButton(
                      onPressed: widget.onUninstall,
                      tooltip: '卸载',
                      icon: Icon(
                        Icons.delete_outline,
                        size: t.heights.iconMd,
                        color: c.danger,
                      ),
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

/// 已安装列表为空时的占位。**不引 designsystem 的空状态组件** ——
/// 这里只是设置页里的一小块,不需要整页空状态的视觉重量。
class _EmptyInstalled extends StatelessWidget {
  const _EmptyInstalled({required this.space});

  final double space;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: space * 2),
      child: Text(
        '还没有安装第三方主题。内置主题已包含在内，无需安装。',
        style: t.typo.caption.copyWith(color: t.colors.textTertiary),
      ),
    );
  }
}

/// 主题来源的中文标签，供当前主题卡片与已安装列表共用，保证措辞一致。
String _sourceLabel(AppThemeSource source) => switch (source) {
  AppThemeSource.builtin => '内置',
  AppThemeSource.local => '本地安装',
  AppThemeSource.remote => '在线下载',
  AppThemeSource.onlineLink => '在线链接',
};

/// 主题模式选择器 —— Apple iOS 分段滑动轨道（浅色 / 深色 / 跟随系统）
class _ThemeModeSelector extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = NoraTokens.of(context);
    final c = t.colors;
    final isDark = t.brightness == Brightness.dark;
    final currentMode = ref.watch(themeModeControllerProvider);
    const segments = [
      (ThemeMode.system, '跟随系统', Icons.brightness_auto_rounded),
      (ThemeMode.light, '浅色', Icons.light_mode_rounded),
      (ThemeMode.dark, '深色', Icons.dark_mode_rounded),
    ];

    return PanelCard(
      hoverable: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '选择应用的外观模式',
            style: t.typo.caption.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.black.withValues(alpha: 0.045),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                for (final (mode, label, icon) in segments)
                  Expanded(
                    child: _ModeSegment(
                      label: label,
                      icon: icon,
                      selected: currentMode == mode,
                      isDark: isDark,
                      onTap: () => ref
                          .read(themeModeControllerProvider.notifier)
                          .setMode(mode),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            currentMode == ThemeMode.system
                ? '跟随系统深浅色设置自动切换'
                : currentMode == ThemeMode.light
                ? '始终使用浅色主题'
                : '始终使用深色主题',
            style: t.typo.caption.copyWith(color: c.textTertiary),
          ),
        ],
      ),
    );
  }
}

class _ModeSegment extends StatelessWidget {
  const _ModeSegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? c.surfaceVariant : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9.5),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.06),
                      blurRadius: 6,
                      offset: const Offset(0, 1.5),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? c.accent : c.textSecondary,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? c.textPrimary : c.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 关于页 —— 展示应用名与版本信息,并提供检查更新入口。
/// 版本读取失败时给出可重试按钮,而不是整页报错。
class AboutPage extends ConsumerWidget {
  /// 创建关于页。
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider);
    final t = NoraTokens.of(context);
    final c = t.colors;
    return SubPageScaffold(
      key: const ValueKey('route-about'),
      title: '关于',
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: t.space.xl),
            Icon(Icons.music_note_rounded, size: 56, color: c.accent),
            SizedBox(height: t.space.md),
            Text(
              'NoraMusic',
              textAlign: TextAlign.center,
              style: t.typo.display.copyWith(color: c.textPrimary),
            ),
            SizedBox(height: t.space.sm),
            NoraSkeletonTransition(
              loading: version.isLoading && !version.hasValue,
              skeleton: NoraSkeletonGroup(
                label: '加载版本信息',
                child: NoraSkeletonLine(
                  style: t.typo.caption,
                  alignment: Alignment.center,
                  widthFactors: const [0.28],
                ),
              ),
              child: version.when(
                skipLoadingOnReload: true,
                data: (info) => Text(
                  'v${info.version} · 构建 ${info.buildNumber}',
                  textAlign: TextAlign.center,
                  style: t.typo.caption.copyWith(color: c.textSecondary),
                ),
                loading: () => const SizedBox.shrink(),
                error: (_, _) => TextButton.icon(
                  onPressed: () => ref.invalidate(appVersionProvider),
                  icon: const Icon(Icons.refresh),
                  label: const Text('版本信息读取失败，重试'),
                ),
              ),
            ),
            if (!isIOS) ...[
              SizedBox(height: t.space.huge),
              ListTile(
                leading: const Icon(Icons.system_update_alt),
                title: const Text('检查更新'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/settings/update'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
