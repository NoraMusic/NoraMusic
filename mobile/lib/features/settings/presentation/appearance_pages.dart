import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/download_progress.dart'
    show formatDownloadBytes;
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/download_progress_panel.dart';

/// 字体外观设置页:配置全局界面字体,支持跟随主题、服务器字体与本地导入字体。
class FontAppearancePage extends ConsumerStatefulWidget {
  /// 构造字体设置页。
  const FontAppearancePage({super.key});

  @override
  ConsumerState<FontAppearancePage> createState() => _FontAppearancePageState();
}

/// 字体设置页状态:加载并缓存服务器字体,维护搜索关键字,处理选中/下载/卸载操作。
class _FontAppearancePageState extends ConsumerState<FontAppearancePage> {
  List<ServerFontItem> _fonts = const [];
  final _searchController = TextEditingController();
  String _query = '';
  String? _loadError;
  bool _loadingFonts = false;

  @override
  void initState() {
    super.initState();
    _loadFonts();
  }

  /// 从外观控制器拉取服务器字体列表,期间维护加载与错误状态;失败时记录错误文案供重试。
  Future<void> _loadFonts() async {
    setState(() {
      _loadingFonts = true;
      _loadError = null;
    });
    try {
      final values = await ref
          .read(appearanceControllerProvider.notifier)
          .fetchServerFonts();
      if (mounted) setState(() => _fonts = values);
    } catch (_) {
      if (mounted) setState(() => _loadError = '服务器字体读取失败');
    } finally {
      if (mounted) setState(() => _loadingFonts = false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 可见服务器字体:按名称/字体族/格式不区分大小写过滤,已下载的排前,其余按名称排序。
  List<ServerFontItem> get _visibleFonts {
    final query = _query.trim().toLowerCase();
    final values = query.isEmpty
        ? [..._fonts]
        : _fonts
              .where(
                (font) =>
                    font.name.toLowerCase().contains(query) ||
                    font.family.toLowerCase().contains(query) ||
                    font.format.toLowerCase().contains(query),
              )
              .toList();
    values.sort((a, b) {
      if (a.downloaded != b.downloaded) return a.downloaded ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return values;
  }

  /// 二次确认后卸载已下载的服务器字体文件,并重新拉取列表刷新下载状态。
  Future<void> _uninstallServerFont(ServerFontItem font) async {
    final confirmed = await showNoraConfirmDialog(
      context,
      title: '卸载字体',
      message: '卸载后会删除本机字体文件，下次使用时需要重新下载。',
      okText: '卸载',
      danger: true,
    );
    if (confirmed != true || !mounted) return;
    await ref
        .read(appearanceControllerProvider.notifier)
        .uninstallServerFont(font);
    if (mounted) await _loadFonts();
  }

  /// 二次确认后从本机删除指定的本地导入字体。
  Future<void> _uninstallLocalFont(AppearanceFontSelection font) async {
    final confirmed = await showNoraConfirmDialog(
      context,
      title: '删除本地字体',
      message: '将从本机删除「${font.name}」字体文件。',
      okText: '删除',
      danger: true,
    );
    if (confirmed != true || !mounted) return;
    await ref
        .read(appearanceControllerProvider.notifier)
        .uninstallLocalFont(font);
  }

  /// 选中服务器字体并应用(未下载时由控制器先下载),完成后刷新列表。
  Future<void> _selectServerFont(ServerFontItem font) async {
    await ref
        .read(appearanceControllerProvider.notifier)
        .selectServerFont(font);
    if (mounted) await _loadFonts();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final settings = ref.watch(appearanceControllerProvider);
    final controller = ref.read(appearanceControllerProvider.notifier);
    final localFonts = settings.localFonts
        .where((font) => File(font.path).existsSync())
        .toList(growable: false);
    final serverFonts = _visibleFonts;
    return SubPageScaffold(
      title: '字体设置',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SettingsSectionHeader('字体来源'),
          SettingsGroupCard(
            dividerIndent: 16,
            margin: EdgeInsets.zero,
            children: [
              _sourceTile(
                context,
                title: '跟随主题',
                subtitle: '使用当前主题指定的字体',
                selected: settings.fontMode == AppearanceFontMode.theme,
                onTap: () => controller.setFontMode(AppearanceFontMode.theme),
              ),
              _sourceTile(
                context,
                title: '自定义字体',
                subtitle: settings.font?.name ?? '选择服务器字体或导入本地字体',
                selected: settings.fontMode == AppearanceFontMode.custom,
                onTap: () => controller.setFontMode(AppearanceFontMode.custom),
              ),
            ],
          ),
          if (localFonts.isNotEmpty) ...[
            const SettingsSectionHeader('本地字体'),
            SettingsGroupCard(
              dividerIndent: 16,
              margin: EdgeInsets.zero,
              children: [
                for (var i = 0; i < localFonts.length; i++)
                  _fontTile(
                    context,
                    title: localFonts[i].name,
                    subtitle: '${localFonts[i].family} · 本地字体',
                    selected: settings.font?.id == localFonts[i].id,
                    status: '已导入',
                    statusColor: tokens.colors.accent,
                    trailingIcon: Icons.delete_outline_rounded,
                    trailingLabel: '删除本地字体',
                    onTap: settings.loading
                        ? null
                        : () => controller.selectLocalFont(localFonts[i]),
                    onTrailing: settings.loading
                        ? null
                        : () => _uninstallLocalFont(localFonts[i]),
                  ),
              ],
            ),
          ],
          SettingsSectionHeader(
            '服务器字体',
            trailing: NoraGlassPillButton(
              label: '导入本地字体',
              icon: Icons.folder_open_outlined,
              iconSize: 14,
              lite: true,
              accentTinted: true,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              onTap: settings.loading ? null : controller.importLocalFont,
            ),
          ),
          PanelCard(
            padding: EdgeInsets.zero,
            hoverable: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search,
                        size: 16,
                        color: tokens.colors.textSecondary,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (value) => setState(() => _query = value),
                          textInputAction: TextInputAction.search,
                          style: TextStyle(
                            fontSize: 14,
                            color: tokens.colors.textPrimary,
                          ),
                          cursorColor: tokens.colors.accent,
                          decoration: InputDecoration(
                            hintText: '搜索字体名称、字体族或格式',
                            hintStyle: TextStyle(
                              fontSize: 14,
                              color: tokens.colors.textTertiary,
                            ),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 13,
                            ),
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Icon(
                              Icons.close,
                              size: 16,
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_loadingFonts)
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: ProgressLine(),
                  )
                else if (_loadError != null)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: NoticeBar(
                      kind: NoticeBarKind.warn,
                      text: _loadError!,
                      trailing: TextButton(
                        onPressed: _loadFonts,
                        child: const Text('重试'),
                      ),
                    ),
                  )
                else if (_fonts.isEmpty)
                  _emptyHint(context, '当前服务器还没有上传字体')
                else if (serverFonts.isEmpty)
                  _emptyHint(context, '没有匹配的服务器字体')
                else ...[
                  _hairline(context),
                  for (var i = 0; i < serverFonts.length; i++) ...[
                    if (i > 0) _hairline(context),
                    _fontTile(
                      context,
                      title: serverFonts[i].name,
                      subtitle: serverFonts[i].family.trim() ==
                              serverFonts[i].name.trim()
                          ? '${serverFonts[i].format.toUpperCase()} · '
                                '${formatDownloadBytes(serverFonts[i].sizeBytes)}'
                          : '${serverFonts[i].family} · '
                                '${serverFonts[i].format.toUpperCase()} · '
                                '${formatDownloadBytes(serverFonts[i].sizeBytes)}',
                      selected: settings.font?.id == serverFonts[i].id,
                      status: serverFonts[i].downloaded ? '已下载' : null,
                      statusColor: tokens.colors.accent,
                      trailingIcon: serverFonts[i].downloaded
                          ? Icons.delete_outline_rounded
                          : Icons.arrow_downward_rounded,
                      trailingLabel: serverFonts[i].downloaded
                          ? '卸载字体'
                          : '下载字体',
                      onTap: settings.loading
                          ? null
                          : () => _selectServerFont(serverFonts[i]),
                      onTrailing: settings.loading
                          ? null
                          : serverFonts[i].downloaded
                          ? () => _uninstallServerFont(serverFonts[i])
                          : () => _selectServerFont(serverFonts[i]),
                    ),
                  ],
                ],
              ],
            ),
          ),
          if (settings.loading) ...[
            const SizedBox(height: 10),
            const ProgressLine(),
            if (settings.downloadProgress != null) ...[
              const SizedBox(height: 8),
              DownloadProgressPanel(progress: settings.downloadProgress!),
            ],
          ],
          if (settings.error != null) ...[
            const SizedBox(height: 10),
            NoticeBar(kind: NoticeBarKind.warn, text: settings.error!),
          ],
        ],
      ),
    );
  }

  /// 字体条目行:标题/副标题 + 可选状态胶囊 + 选中标记 + 尾部操作按钮(下载或卸载)。
  Widget _fontTile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required bool selected,
    required String? status,
    required Color statusColor,
    required IconData trailingIcon,
    required String trailingLabel,
    required VoidCallback? onTap,
    required VoidCallback? onTrailing,
  }) {
    final tokens = NoraTokens.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: title,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (status != null) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: tokens.shape.rPill,
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
                if (selected) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.check_circle,
                    size: 18,
                    color: tokens.colors.accent,
                  ),
                ],
                const SizedBox(width: 6),
                SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    tooltip: trailingLabel,
                    onPressed: onTrailing,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    color: tokens.colors.textSecondary,
                    icon: Icon(trailingIcon),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 字体来源单选行:"跟随主题 / 自定义字体"两种模式的持久化入口。
  Widget _sourceTile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final tokens = NoraTokens.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: title,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  size: 20,
                  color: selected
                      ? tokens.colors.accent
                      : tokens.colors.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 面板卡片内的细分隔线,左右各留 16 缩进。
  Widget _hairline(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Divider(
      height: 0.6,
      thickness: 0.6,
      indent: 16,
      endIndent: 16,
      color: tokens.colors.hairline,
    );
  }

  /// 列表为空时的居中灰色提示文案。
  Widget _emptyHint(BuildContext context, String text) {
    final tokens = NoraTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          text,
          style: TextStyle(fontSize: 13, color: tokens.colors.textSecondary),
        ),
      ),
    );
  }
}

/// 播放模式外观设置页:选择播放页使用的场景模式(跟随主题/沉浸/黑胶/封面)。
class PlaybackAppearancePage extends ConsumerWidget {
  /// 构造播放模式设置页。
  const PlaybackAppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appearanceControllerProvider);
    final controller = ref.read(appearanceControllerProvider.notifier);
    return SubPageScaffold(
      title: '播放模式',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SettingsSectionHeader('播放页外观'),
          SettingsGroupCard(
            dividerIndent: 16,
            margin: EdgeInsets.zero,
            children: [
              for (final (title, subtitle, value) in const [
                ('跟随主题', '使用当前主题的播放器场景', AppearancePlaybackMode.theme),
                ('沉浸模式', '封面融入背景，歌词突出显示', AppearancePlaybackMode.immersive),
                ('黑胶模式', '使用黑胶唱片封面和旋转效果', AppearancePlaybackMode.vinyl),
                ('封面渐变', '清晰展示歌曲封面，边缘渐隐融入背景', AppearancePlaybackMode.coverFocus),
                (
                  '纯封面',
                  '播放页和歌词页使用清晰封面背景，无封面时跟随主题',
                  AppearancePlaybackMode.coverOnly,
                ),
              ])
                _AppearanceChoiceRow(
                  title: title,
                  subtitle: subtitle,
                  selected: settings.playbackMode == value,
                  onTap: () => controller.setPlaybackMode(value),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

extension PlaybackControlsStyleLabel on PlaybackControlsStyle {
  String get label => switch (this) {
    PlaybackControlsStyle.minimal => '简洁',
    PlaybackControlsStyle.classic => '经典',
  };
}

/// 选择全屏播放页底部控件的样式。
class PlaybackControlsAppearancePage extends ConsumerWidget {
  const PlaybackControlsAppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final settings = ref.watch(appearanceControllerProvider);
    final controller = ref.read(appearanceControllerProvider.notifier);

    return SubPageScaffold(
      title: '播放控件',
      backFallback: '/settings/theme',
      child: Column(
        spacing: tokens.space.sm,
        children: [
          SettingsGroupCard(
            margin: EdgeInsets.only(top: tokens.space.md),
            dividerIndent: tokens.space.lg,
            children: [
              for (final style in PlaybackControlsStyle.values)
                _AppearanceChoiceRow(
                  title: style.label,
                  subtitle: switch (style) {
                    PlaybackControlsStyle.minimal => '无框图标与居中的实心播放键',
                    PlaybackControlsStyle.classic => '圆形玻璃按钮与原有播控布局',
                  },
                  selected: settings.playbackControlsStyle == style,
                  onTap: () => controller.setPlaybackControlsStyle(style),
                ),
            ],
          ),
          if (settings.error case final error?)
            NoticeBar(kind: NoticeBarKind.warn, text: error),
        ],
      ),
    );
  }
}

/// 背景图片设置页:切换跟随主题或自定义背景,支持导入图片、预览与移除。
class BackgroundAppearancePage extends ConsumerWidget {
  /// 构造背景图片设置页。
  const BackgroundAppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final settings = ref.watch(appearanceControllerProvider);
    final controller = ref.read(appearanceControllerProvider.notifier);
    final path = settings.backgroundPath;
    return SubPageScaffold(
      title: '背景图片',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SettingsSectionHeader('页面背景'),
          SettingsGroupCard(
            dividerIndent: 16,
            margin: EdgeInsets.zero,
            children: [
              _AppearanceChoiceRow(
                title: '跟随主题',
                subtitle: '使用当前主题的背景图片',
                selected: settings.backgroundMode == AppearanceBackgroundMode.theme,
                onTap: () =>
                    controller.setBackgroundMode(AppearanceBackgroundMode.theme),
              ),
              _AppearanceChoiceRow(
                title: '自定义背景',
                subtitle: '支持 JPG、JPEG 和动态 WebP',
                selected:
                    settings.backgroundMode == AppearanceBackgroundMode.custom,
                onTap: () => controller.setBackgroundMode(
                  AppearanceBackgroundMode.custom,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '选择背景图片时，系统相册只会授权当前选中的图片。',
              style: TextStyle(
                fontSize: 12,
                color: tokens.colors.textSecondary,
              ),
            ),
          ),
          if (settings.backgroundMode == AppearanceBackgroundMode.custom &&
              path != null &&
              File(path).existsSync()) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ColoredBox(
                    color: tokens.colors.surfaceVariant,
                    child: const Center(child: Text('背景图片无法预览')),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          NoraPrimaryButton(
            onPressed: controller.importBackground,
            icon: Icons.image_outlined,
            label: '选择背景图片',
            fullWidth: true,
          ),
          if (path != null) ...[
            const SizedBox(height: 8),
            NoraSecondaryButton(
              onPressed: controller.clearBackground,
              icon: Icons.delete_outline,
              label: '移除自定义背景',
              fullWidth: true,
            ),
          ],
          if (settings.error != null) ...[
            const SizedBox(height: 10),
            NoticeBar(kind: NoticeBarKind.warn, text: settings.error!),
          ],
        ],
      ),
    );
  }
}

/// 外观子页共用的单选行：与 [SettingsGroupCard] 配合使用，保持无底色高亮的干净勾选态。
class _AppearanceChoiceRow extends StatelessWidget {
  const _AppearanceChoiceRow({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: title,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: tokens.typo.bodyStrong.copyWith(
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: tokens.typo.caption.copyWith(
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  size: 20,
                  color: selected
                      ? tokens.colors.accent
                      : tokens.colors.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
