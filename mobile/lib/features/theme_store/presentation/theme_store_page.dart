import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_animations.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/theme_store/application/theme_store_controller.dart';
import 'package:noramusic/features/theme_store/domain/theme_store_item.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/download_progress_panel.dart';

/// 在线主题商店页面。
///
/// 展示可下载的主题，支持预览、下载、安装和激活。
/// 已安装的主题显示"已安装"标记，未安装的显示"下载"按钮。
class ThemeStorePage extends ConsumerStatefulWidget {
  /// 创建在线主题商店页面。
  const ThemeStorePage({super.key});

  @override
  ConsumerState<ThemeStorePage> createState() => _ThemeStorePageState();
}

/// 主题商店页面状态：持有搜索与筛选输入，并在定时器和回到前台时刷新列表。
class _ThemeStorePageState extends ConsumerState<ThemeStorePage>
    with WidgetsBindingObserver {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedBrightnessFilter;
  String? _selectedCategoryFilter;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && _searchQuery.isEmpty) _refreshThemes();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// 应用回到前台时刷新一次列表，保证后台期间后端地址或主题变化能及时反映。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshThemes();
    }
  }

  /// 触发控制器强制刷新；控制器内部已有缓存与并发去重，这里不等待结果。
  void _refreshThemes() {
    unawaited(ref.read(themeStoreControllerProvider.notifier).refresh());
  }

  /// 在控制器搜索过滤结果之上，再按本地选择的外观模式与分类筛选。
  List<ThemeStoreItem> _filteredThemes(List<ThemeStoreItem> themes) {
    return themes.where((theme) {
      // 按外观模式筛选
      if (_selectedBrightnessFilter != null &&
          theme.brightnessSupport != _selectedBrightnessFilter) {
        return false;
      }
      // 按分类筛选
      if (_selectedCategoryFilter != null &&
          theme.category != _selectedCategoryFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  /// 收集列表中实际出现的主题分类，用于动态生成分类筛选 chip。
  Set<String> _extractCategories(List<ThemeStoreItem> themes) {
    return themes
        .where((theme) => theme.category != null)
        .map((theme) => theme.category!)
        .toSet();
  }

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;
    final storeState = ref.watch(themeStoreControllerProvider);
    final filteredThemes = _filteredThemes(storeState.themes);
    final availableCategories = _extractCategories(storeState.themes);

    return SubPageScaffold(
      key: const ValueKey('route-themeStore'),
      title: '主题商店',
      trailing: NoraGlassIconButton(
        key: const ValueKey('theme-store-refresh'),
        tooltip: '刷新主题',
        onTap: _refreshThemes,
        icon: Icons.refresh,
        minTapSize: kMinInteractiveDimension,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NoticeBar(
              kind: NoticeBarKind.info,
              text: '主题由当前连接的后端提供，上传和发布请前往管理控制台。',
              trailing: TextButton(
                onPressed: () => context.push('/account/server'),
                child: const Text('后端设置'),
              ),
            ),
            const SizedBox(height: 16),
            // 搜索框
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: '搜索主题...',
                prefixIcon: Icon(Icons.search, color: c.textTertiary),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear, color: c.textTertiary),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                          unawaited(
                            ref
                                .read(themeStoreControllerProvider.notifier)
                                .search(''),
                          );
                        },
                      )
                    : null,
              ),
              onChanged: (value) {
                setState(() => _searchQuery = value);
                unawaited(
                  ref.read(themeStoreControllerProvider.notifier).search(value),
                );
              },
            ),

            const SizedBox(height: 20),

            // 筛选器
            _FilterChips(
              selectedBrightness: _selectedBrightnessFilter,
              selectedCategory: _selectedCategoryFilter,
              availableCategories: availableCategories,
              onBrightnessChanged: (value) {
                setState(() => _selectedBrightnessFilter = value);
              },
              onCategoryChanged: (value) {
                setState(() => _selectedCategoryFilter = value);
              },
            ),

            const SizedBox(height: 16),

            // 错误提示
            if (storeState.error != null) ...[
              NoticeBar(
                kind: NoticeBarKind.warn,
                text: storeState.error!,
                trailing: TextButton(
                  onPressed: _refreshThemes,
                  child: const Text('重试'),
                ),
              ),
              const SizedBox(height: 16),
            ],

            NoraSkeletonTransition(
              loading: storeState.isLoading && storeState.themes.isEmpty,
              skeleton: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: t.space.sm + t.space.xxs,
                children: [
                  const SectionTitle('服务器主题'),
                  CardListSkeleton(
                    leadingSize: t.heights.rowCompact,
                    widthFactors: const [0.68, 0.88, 0.48],
                    actionCount: 1,
                  ),
                ],
              ),
              child: filteredThemes.isEmpty
                  ? storeState.error != null
                        ? const SizedBox.shrink()
                        : _EmptyState(
                            searchQuery: _searchQuery,
                            onRetry: _refreshThemes,
                          )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SectionTitle(
                          '服务器主题',
                          trailing: Text(
                            '${filteredThemes.length} 套',
                            style: t.typo.numeric.copyWith(
                              color: c.textTertiary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (final theme in filteredThemes)
                          _ThemeStoreCard(
                            theme: theme,
                            key: ValueKey(theme.id),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 主题商店卡片。
class _ThemeStoreCard extends ConsumerStatefulWidget {
  const _ThemeStoreCard({required this.theme, super.key});

  final ThemeStoreItem theme;

  @override
  ConsumerState<_ThemeStoreCard> createState() => _ThemeStoreCardState();
}

/// 主题卡片状态：仅维护悬停高亮，下载/安装/激活状态一律来自控制器状态。
class _ThemeStoreCardState extends ConsumerState<_ThemeStoreCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;
    final storeState = ref.watch(themeStoreControllerProvider);
    final isInstalled = ref.watch(isThemeInstalledProvider(widget.theme.id));
    final activeThemeId = ref.watch(themeControllerProvider).active.id;
    final isActive = activeThemeId == widget.theme.id;

    final isBusy = storeState.isBusy(widget.theme.id);
    final isDownloading = storeState.isDownloading(widget.theme.id);
    final isInstalling = storeState.isInstalling(widget.theme.id);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Padding(
        padding: EdgeInsets.only(bottom: t.space.sm),
        child: AnimatedContainer(
          duration: NoraAnimations.standard,
          curve: NoraAnimations.easeOut,
          transform: Matrix4.translationValues(
            _isHovered ? NoraAnimations.hoverSlideRight : 0.0,
            0.0,
            0.0,
          ),
          child: PanelCard(
            padding: EdgeInsets.all(t.space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // 主题预览色块
                    _ThemePreview(colors: widget.theme.previewColors),
                    SizedBox(width: t.space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.theme.name,
                                  style: t.typo.heading.copyWith(
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                              if (isActive)
                                NoraBadge('使用中', kind: NoraBadgeKind.ok)
                              else if (isInstalled)
                                NoraBadge('已安装', kind: NoraBadgeKind.dev),
                            ],
                          ),
                          SizedBox(height: t.space.xs),
                          Text(
                            widget.theme.description,
                            style: t.typo.caption.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                          SizedBox(height: t.space.xs),
                          Wrap(
                            spacing: t.space.md,
                            runSpacing: t.space.xs,
                            children: [
                              // 外观模式标记
                              _ThemeMeta(
                                icon: widget.theme.brightnessIcon,
                                label: widget.theme.brightnessLabel,
                                color: c.accent,
                              ),
                              if (widget.theme.author.trim().isNotEmpty)
                                _ThemeMeta(
                                  icon: Icons.person_outline,
                                  label: widget.theme.author,
                                ),
                              if (widget.theme.packageSize != null)
                                _ThemeMeta(
                                  icon: Icons.archive_outlined,
                                  label: widget.theme.packageSize!,
                                ),
                              if (widget.theme.rating > 0)
                                _ThemeMeta(
                                  icon: Icons.star,
                                  label: widget.theme.rating.toStringAsFixed(1),
                                  color: c.warning,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (widget.theme.tags.isNotEmpty) ...[
                  SizedBox(height: t.space.md),
                  Wrap(
                    spacing: t.space.xs,
                    runSpacing: t.space.xs,
                    children: [
                      for (final tag in widget.theme.tags)
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: t.space.sm,
                            vertical: t.space.xs / 2,
                          ),
                          decoration: BoxDecoration(
                            color: c.surfaceSunken,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            tag,
                            style: t.typo.label.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                SizedBox(height: t.space.md),
                if (isDownloading && storeState.downloadProgress != null) ...[
                  DownloadProgressPanel(progress: storeState.downloadProgress!),
                  SizedBox(height: t.space.md),
                ],
                // 操作按钮
                Row(
                  children: [
                    if (isActive)
                      Expanded(
                        child: NoraSecondaryButton(
                          onPressed: null,
                          icon: Icons.check_circle,
                          label: '当前使用',
                          fullWidth: true,
                        ),
                      )
                    else if (isInstalled)
                      Expanded(
                        child: NoraPrimaryButton(
                          onPressed: () => _activateTheme(widget.theme.id),
                          icon: Icons.palette_outlined,
                          label: '应用',
                          fullWidth: true,
                        ),
                      )
                    else
                      Expanded(
                        child: NoraPrimaryButton(
                          onPressed: isBusy
                              ? null
                              : () => _downloadAndInstall(),
                          icon: isBusy ? null : Icons.download_outlined,
                          label: isDownloading
                              ? '下载中...'
                              : isInstalling
                              ? '安装中...'
                              : '下载',
                          fullWidth: true,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 下载并安装主题；先缓存 messenger 以防异步间隙销毁 context，
  /// 安装成功后询问用户是否立即应用，失败时用 SnackBar 提示。
  Future<void> _downloadAndInstall() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final theme = await ref
          .read(themeStoreControllerProvider.notifier)
          .downloadAndInstall(widget.theme);

      if (!mounted) return;

      // 安装成功，询问是否立即应用
      final shouldActivate = await showNoraConfirmDialog(
        context,
        title: '安装成功',
        message: '「${theme.name}」已安装完成，是否立即应用？',
        okText: '应用',
        cancelText: '稍后',
      );

      if (shouldActivate == true && mounted) {
        await ref.read(themeControllerProvider.notifier).activate(theme.id);
        messenger?.showSnackBar(
          SnackBar(content: Text('已应用主题「${theme.name}」')),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger?.showSnackBar(SnackBar(content: Text('安装失败: $e')));
      }
    }
  }

  /// 激活已安装的主题，并用 SnackBar 反馈结果（控制器有错误时优先展示错误文案）。
  Future<void> _activateTheme(String themeId) async {
    await ref.read(themeControllerProvider.notifier).activate(themeId);
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            ref.read(themeControllerProvider).error ??
                '已应用主题「${widget.theme.name}」',
          ),
        ),
      );
    }
  }
}

/// 筛选器组件。
class _FilterChips extends StatelessWidget {
  const _FilterChips({
    required this.selectedBrightness,
    required this.selectedCategory,
    required this.availableCategories,
    required this.onBrightnessChanged,
    required this.onCategoryChanged,
  });

  final String? selectedBrightness;
  final String? selectedCategory;
  final Set<String> availableCategories;
  final ValueChanged<String?> onBrightnessChanged;
  final ValueChanged<String?> onCategoryChanged;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;

    return Wrap(
      spacing: t.space.sm,
      runSpacing: t.space.sm,
      children: [
        // 外观模式筛选
        _buildFilterChip(
          context: context,
          label: '浅色主题',
          icon: Icons.light_mode_rounded,
          isSelected: selectedBrightness == 'light',
          onTap: () => onBrightnessChanged(
            selectedBrightness == 'light' ? null : 'light',
          ),
        ),
        _buildFilterChip(
          context: context,
          label: '深色主题',
          icon: Icons.dark_mode_rounded,
          isSelected: selectedBrightness == 'dark',
          onTap: () =>
              onBrightnessChanged(selectedBrightness == 'dark' ? null : 'dark'),
        ),
        _buildFilterChip(
          context: context,
          label: '双色主题',
          icon: Icons.brightness_auto_rounded,
          isSelected: selectedBrightness == 'dual',
          onTap: () =>
              onBrightnessChanged(selectedBrightness == 'dual' ? null : 'dual'),
        ),

        // 分类筛选
        if (availableCategories.isNotEmpty) ...[
          Container(
            width: 1,
            height: 28,
            margin: EdgeInsets.symmetric(horizontal: t.space.xs),
            color: c.hairline,
          ),
          for (final category in availableCategories.toList()..sort())
            _buildFilterChip(
              context: context,
              label: _getCategoryLabel(category),
              isSelected: selectedCategory == category,
              onTap: () => onCategoryChanged(
                selectedCategory == category ? null : category,
              ),
            ),
        ],
      ],
    );
  }

  /// 构建单个筛选 chip；点击已选中项即取消该维度筛选（回传 null）。
  Widget _buildFilterChip({
    required BuildContext context,
    required String label,
    IconData? icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final t = NoraTokens.of(context);
    final c = t.colors;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(
          horizontal: t.space.md,
          vertical: t.space.sm,
        ),
        decoration: BoxDecoration(
          color: isSelected ? c.accentSubtle : c.surfaceSunken,
          border: Border.all(
            color: isSelected ? c.accent : Colors.transparent,
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(t.shape.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 16,
                color: isSelected ? c.accent : c.textSecondary,
              ),
              SizedBox(width: t.space.xs),
            ],
            Text(
              label,
              style: t.typo.label.copyWith(
                color: isSelected ? c.accent : c.textSecondary,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 把分类标识翻译成中文展示名，未知分类原样返回。
  String _getCategoryLabel(String category) {
    return switch (category) {
      'anime' => '二次元',
      'chinese' => '国风',
      'minimal' => '极简',
      'gradient' => '渐变',
      'retro' => '复古',
      'nature' => '自然',
      _ => category,
    };
  }
}

/// 主题元信息条目：小图标 + 单行标签，用于卡片内展示外观模式、作者、包大小等。
class _ThemeMeta extends StatelessWidget {
  const _ThemeMeta({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final foreground = color ?? t.colors.textTertiary;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foreground),
          SizedBox(width: t.space.xs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.typo.label.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

/// 主题预览色块。
class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.colors});

  final List<int> colors;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;

    // 取前4个颜色作为预览
    final previewColors = colors.take(4).map((c) => Color(c)).toList();
    if (previewColors.isEmpty) {
      previewColors.addAll([c.canvas, c.accent, c.textPrimary]);
    }

    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.hairline, width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Row(
          children: [
            for (int i = 0; i < previewColors.length && i < 2; i++)
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        color: previewColors[i * 2 % previewColors.length],
                      ),
                    ),
                    if (i * 2 + 1 < previewColors.length)
                      Expanded(
                        child: Container(color: previewColors[i * 2 + 1]),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 空状态。
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.searchQuery, required this.onRetry});

  final String searchQuery;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final c = t.colors;

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.space.huge),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              searchQuery.isEmpty
                  ? Icons.storefront_outlined
                  : Icons.search_off,
              size: 64,
              color: c.textTertiary,
            ),
            SizedBox(height: t.space.md),
            Text(
              searchQuery.isEmpty ? '暂无主题' : '未找到相关主题',
              style: t.typo.heading.copyWith(color: c.textSecondary),
            ),
            SizedBox(height: t.space.sm),
            Text(
              searchQuery.isEmpty ? '管理员还没有发布主题，请在后端上传并发布。' : '试试其他关键词',
              style: t.typo.caption.copyWith(color: c.textTertiary),
            ),
            if (searchQuery.isEmpty) ...[
              SizedBox(height: t.space.lg),
              NoraSecondaryButton(
                onPressed: onRetry,
                icon: Icons.refresh,
                label: '重新加载',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
