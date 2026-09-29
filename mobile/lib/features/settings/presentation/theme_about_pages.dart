import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/designsystem/nora_animations.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/domain/services/theme_file_source.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/application/about_controller.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/theme_repository.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 主题设置 —— 形态是**主题商店**,不再是「配色选择器」。
///
/// 旧页面能改的三样东西(深色/浅色/系统、5 套配色、背景光效)里,前两样
/// 随新主题系统下线:本期只有一套浅色 token,「模式」无从谈起;5 套配色
/// 是调色板换肤,只能改主色与背景渐变,无法表达卡片形态、封面圆角、
/// 导航材质 —— 与「可安装第三方主题」的目标不是同一条路。
///
/// 保留的是这个页面的**位置**与**路由**(`ValueKey('route-themeSettings')`,
/// 路由 `/settings/theme`),替换的是它的内容:
///
/// - 当前主题卡片     —— 现在生效的是哪一套
/// - 已安装主题列表   —— 用户装过的,可激活 / 卸载
/// - 从本地安装       —— `.noratheme` / `.json` 文件
/// - 在线主题商店     —— 占位,后端就绪后接上
/// - 背景光效开关     —— 唯一的旧设置里仍然成立的一项
/// - 恢复默认外观     —— 回到内置 Nora Light
class ThemeSettingsPage extends ConsumerStatefulWidget {
  const ThemeSettingsPage({super.key});

  @override
  ConsumerState<ThemeSettingsPage> createState() => _ThemeSettingsPageState();
}

class _ThemeSettingsPageState extends ConsumerState<ThemeSettingsPage> {
  /// 安装进行中 —— 用于禁用按钮,防止连点装出两份。
  bool _installing = false;

  /// 安装失败的**可展示**原因。成功或重试时清空。
  String? _installError;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;
    final themeState = ref.watch(themeControllerProvider);
    final settings = ref.watch(settingsProvider);

    // 已安装主题(不含内置)—— 卸载列表只该出现用户自己装的东西。
    final installed = themeState.installed;
    final activeId = themeState.active.id;

    return SubPageScaffold(
      key: const ValueKey('route-themeSettings'),
      title: '主题设置',
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle('当前主题'),
            const SizedBox(height: 10),
            _ActiveThemeCard(theme: themeState.active),

            if (themeState.error != null) ...[
              const SizedBox(height: 12),
              NoticeBar(kind: NoticeBarKind.warn, text: themeState.error!),
            ],

            const SizedBox(height: 22),
            const SectionTitle('从本地安装'),
            const SizedBox(height: 10),
            _InstallCard(
              installing: _installing,
              error: _installError,
              onPick: _installFromFile,
            ),

            const SizedBox(height: 22),
            const SectionTitle('在线主题商店'),
            const SizedBox(height: 10),

            // 在线主题商店入口
            PanelCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '浏览、下载社区精选主题，一键应用到你的音乐播放器。'
                    '已下载的主题离线可用，与本地安装主题走同一条校验路径。',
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

            const SizedBox(height: 22),
            SectionTitle(
              '已安装主题',
              trailing: installed.isEmpty
                  ? null
                  : Text(
                      '${installed.length} 套',
                      style: t.typo.numeric.copyWith(color: c.textTertiary),
                    ),
            ),
            const SizedBox(height: 10),
            if (installed.isEmpty)
              _EmptyInstalled(space: t.space.xs)
            else
              for (final theme in installed)
                _InstalledThemeRow(
                  theme: theme,
                  active: theme.id == activeId,
                  onActivate: () =>
                      ref.read(themeControllerProvider.notifier).activate(
                        theme.id,
                      ),
                  onUninstall: () => _uninstall(theme),
                ),

            const SizedBox(height: 22),
            const SectionTitle('外观选项'),
            const SizedBox(height: 10),
            PanelCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              child: ToggleRow(
                title: '背景光效',
                description: '页面背景的氛围层',
                value: settings.ambientEffects,
                onChanged: ref
                    .read(settingsProvider.notifier)
                    .setAmbientEffects,
              ),
            ),

            // 磨玻璃效果开关
            Padding(
              padding: EdgeInsets.only(top: t.space.md),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('磨玻璃效果', style: t.typo.body),
                subtitle: Text(
                  '半透明卡片与背景模糊，关闭可提升低端设备性能',
                  style: t.typo.caption.copyWith(color: c.textTertiary),
                ),
                value: settings.frostedGlass,
                onChanged: ref
                    .read(settingsProvider.notifier)
                    .setFrostedGlass,
              ),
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
              valueListenable: ref
                  .watch(libraryPersistenceProvider)
                  .error,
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

  /// 选文件 → 解析校验 → 落盘。校验失败抛 [NoraThemeBundleException],
  /// 由这里转成一条可读提示;当前主题保持不变(绝不半应用)。
  Future<void> _installFromFile() async {
    if (_installing) return;
    setState(() {
      _installing = true;
      _installError = null;
    });

    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final picked = await _pickFile();
      // 用户在系统选择器里点了取消 —— 不是错误,静默返回。
      if (picked == null) return;

      final theme = await ref
          .read(themeControllerProvider.notifier)
          .install(picked.text);

      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(content: Text('已安装「${theme.name}」')),
      );
    } on NoraThemeBundleException catch (e) {
      if (mounted) setState(() => _installError = e.message);
    } on Object catch (e) {
      // 选择器自身失败(权限、文件被删)也走同一条展示通道。
      if (mounted) setState(() => _installError = '无法读取主题文件：$e');
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<PickedThemeFile?> _pickFile() =>
      ref.read(themeFileSourceProvider).pick();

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

  Future<void> _restoreDefaults() async {
    final confirmed = await showNoraConfirmDialog(
      context,
      title: '恢复默认外观？',
      message: '回到内置主题 Nora Light，并重新开启背景光效。已安装的主题会保留。',
    );
    if (confirmed != true || !mounted) return;
    await ref.read(themeControllerProvider.notifier).resetToDefault();
    ref.read(settingsProvider.notifier).setAmbientEffects(true);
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

/// 「从本地安装」卡片:说明 + 按钮 + 失败原因。
class _InstallCard extends StatelessWidget {
  const _InstallCard({
    required this.installing,
    required this.error,
    required this.onPick,
  });

  final bool installing;
  final String? error;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;

    return PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '选择 .noratheme 或 .json 主题文件。主题包只提供样式值，'
            '不会改变页面结构与你的数据。',
            style: t.typo.caption.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          NoraPrimaryButton(
            onPressed: installing ? null : onPick,
            icon: installing ? null : Icons.folder_open_outlined,
            label: installing ? '正在安装…' : '从文件安装',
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

/// 已安装主题的一行:名字 + 描述 + 激活 / 卸载。
class _InstalledThemeRow extends StatefulWidget {
  const _InstalledThemeRow({
    required this.theme,
    required this.active,
    required this.onActivate,
    required this.onUninstall,
  });

  final AppTheme theme;
  final bool active;
  final VoidCallback onActivate;
  final VoidCallback onUninstall;

  @override
  State<_InstalledThemeRow> createState() => _InstalledThemeRowState();
}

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
            ..translate(
              _isHovered ? NoraAnimations.hoverSlideRight : 0.0,
              0.0,
              0.0,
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
                        color: widget.theme.tokens.colors.accent.withOpacity(0.3),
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
                          fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.active ? '使用中' : _sourceLabel(widget.theme.source),
                        style: t.typo.label.copyWith(
                          color: widget.active ? c.accent : c.textTertiary,
                          fontWeight: widget.active ? FontWeight.w600 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                // 卸载按钮，悬浮时更明显（但始终可点击，无障碍考虑）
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

String _sourceLabel(AppThemeSource source) => switch (source) {
  AppThemeSource.builtin => '内置',
  AppThemeSource.local => '本地安装',
  AppThemeSource.remote => '在线下载',
};

class AboutPage extends ConsumerStatefulWidget {
  const AboutPage({super.key});
  @override
  ConsumerState<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends ConsumerState<AboutPage> {
  ServiceCall? active;
  String? error;
  @override
  void dispose() {
    active?.cancel();
    super.dispose();
  }

  Future<void> open(bool feedback) async {
    if (active != null) return;
    final call = ServiceCall(timeout: const Duration(seconds: 5));
    setState(() {
      active = call;
      error = null;
    });
    try {
      await ref.read(aboutRepositoryProvider).openProject(feedback, call);
    } catch (_) {
      if (mounted) setState(() => error = '无法打开浏览器，请重试');
    } finally {
      call.finish();
      if (mounted) setState(() => active = null);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            Icon(
              Icons.music_note_rounded,
              size: 56,
              color: c.accent,
            ),
            SizedBox(height: t.space.md),
            Text(
              'NoraMusic',
              textAlign: TextAlign.center,
              style: t.typo.display.copyWith(color: c.textPrimary),
            ),
            SizedBox(height: t.space.sm),
            version.when(
              data: (info) => Text(
                'v${info.version} · 构建 ${info.buildNumber}',
                textAlign: TextAlign.center,
                style: t.typo.caption.copyWith(color: c.textSecondary),
              ),
              loading: () => Center(
                child: SizedBox.square(
                  dimension: t.heights.iconMd,
                  child: const CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              error: (_, _) => TextButton.icon(
                onPressed: () => ref.invalidate(appVersionProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('版本信息读取失败，重试'),
              ),
            ),
            SizedBox(height: t.space.huge),
            ListTile(
              leading: const Icon(Icons.system_update_alt),
              title: const Text('检查更新'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/update'),
            ),
            ListTile(
              leading: const Icon(Icons.code),
              title: const Text('项目地址'),
              subtitle: const Text('mynora-dot / NoraMusic'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: active == null ? () => open(false) : null,
            ),
            ListTile(
              leading: const Icon(Icons.feedback_outlined),
              title: const Text('意见反馈'),
              subtitle: const Text('GitHub Issues'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: active == null ? () => open(true) : null,
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('开源依赖许可证'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'NoraMusic',
                applicationVersion: version.value?.version,
              ),
            ),
            if (error != null)
              Text(error!, style: t.typo.caption.copyWith(color: c.danger)),
          ],
        ),
      ),
    );
  }
}
