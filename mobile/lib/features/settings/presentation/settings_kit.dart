import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_animations.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:vector_math/vector_math_64.dart' hide Colors;

/// 设置/账号域共享组件套件,还原 prototype/android-prototype 深色风格。
/// 全部颜色取自 [NoraThemeTokens],明暗主题通用。
///
/// 包含:子页脚手架 [SubPageScaffold]/[SubPageTop]、面板卡片 [PanelCard]、
/// 提示条 [NoticeBar]、开关行 [ToggleRow]、入口行 [EntryRow]、
/// 胶囊选择器 [ChipSelector]、小胶囊按钮 [MiniPillButton]、滑杆 [NoraSlider]、
/// 确认弹窗 [showNoraConfirmDialog]、状态点 [StatusDot]、进度条 [ProgressLine]。

/// 设置/账号域子页脚手架:渐变背景 + SafeArea + 顶栏(圆形返回按钮 + 居中标题)。
///
/// 默认以 ListView 承载内容,padding 为 fromLTRB(18, 8, 18, 190),
/// 190 的底部留白用于避开悬浮导航条/迷你播放器。
/// 传 [slivers] 则改用 CustomScrollView(顶栏自动作为首个 sliver),
/// 供需要 Sliver 布局的页面使用；需要完全自定义滚动的页面可直接组合基础组件。
/// 可直接使用 [SubPageTop]。
///
/// 典型位置:所有设置子页(外观、账号、同步等)的最外层页面组件。
class SubPageScaffold extends StatelessWidget {
  /// ListView 版本构造:页面内容放在 [child]。
  const SubPageScaffold({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.backFallback = '/settings',
    this.bottomPadding = 190,
  }) : slivers = null,
       circularBack = false;

  /// Sliver 版本:顶栏之后追加 [slivers]。
  const SubPageScaffold.slivers({
    super.key,
    required this.title,
    required this.slivers,
    this.trailing,
    this.backFallback = '/settings',
    this.bottomPadding = 190,
  }) : child = null,
       circularBack = false;

  /// 任务型二级页:页面不在底部 Tab 壳层内,因此没有悬浮导航需要避让
  /// (底部留白收小到 40),顶栏改用 40px 白色圆形箭头返回按钮与 18px 加粗标题。
  const SubPageScaffold.task({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.backFallback = '/settings',
    this.bottomPadding = 40,
  }) : slivers = null,
       circularBack = true;

  final String title;

  /// 顶栏返回按钮样式:true 为白色圆形 + 带箭杆左箭头(任务型二级页)。
  final bool circularBack;

  /// 顶栏右侧组件;缺省为 38px 占位以保证标题居中。
  final Widget? trailing;

  /// 无法 pop 时的回退路径,见 [routeBack]。
  final String backFallback;

  /// 内容底部留白,默认 190 以避开悬浮导航条。
  final double bottomPadding;

  /// ListView 版本的页面内容(顶栏之后)。
  final Widget? child;

  /// CustomScrollView 版本的追加 slivers。
  final List<Widget>? slivers;

  @override
  Widget build(BuildContext context) {
    final top = SubPageTop(
      title: title,
      trailing: trailing,
      backFallback: backFallback,
      circular: circularBack,
    );
    final Widget body;
    if (slivers != null) {
      body = CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: top,
            ),
          ),
          ...slivers!,
          SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
        ],
      );
    } else {
      body = ListView(
        padding: EdgeInsets.fromLTRB(18, 8, 18, bottomPadding),
        children: [top, ?child],
      );
    }
    return Scaffold(
      body: NoraPageBackdrop(child: SafeArea(bottom: false, child: body)),
    );
  }
}

/// 子页顶栏:返回按钮 + 居中标题 + 右侧 [trailing] 或 38px 占位。
/// 返回逻辑为 [routeBack](context, [backFallback])。
///
/// 默认磨玻璃方形返回按钮 + 20px w600 标题(设置类子页);
/// [circular] 为 true 时改用 40px 白色圆形 + 带箭杆左箭头与 18px w700 标题,
/// 用于账号与云服务这类任务型二级页,与固定底部主按钮的页面统一。
///
/// 典型位置:设置子页顶栏,通常由 [SubPageScaffold] 内嵌;Sliver 页面可单独组合。
class SubPageTop extends StatefulWidget {
  /// 构造子页顶栏。
  const SubPageTop({
    super.key,
    required this.title,
    this.trailing,
    this.backFallback = '/settings',
    this.circular = false,
  });

  final String title;
  final Widget? trailing;
  final String backFallback;

  /// 白色圆形箭头返回按钮样式,见类注释。
  final bool circular;

  @override
  State<SubPageTop> createState() => _SubPageTopState();
}

/// [SubPageTop] 的状态,仅跟踪返回按钮的悬浮高亮。
class _SubPageTopState extends State<SubPageTop> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    final side = widget.circular ? 40.0 : 36.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: '返回',
            child: Tooltip(
              message: '返回',
              child: MouseRegion(
                onEnter: (_) => setState(() => _isHovered = true),
                onExit: (_) => setState(() => _isHovered = false),
                child: GestureDetector(
                  onTap: () => routeBack(context, widget.backFallback),
                  child: AnimatedContainer(
                    duration: NoraAnimations.standard,
                    curve: NoraAnimations.easeOut,
                    width: side,
                    height: side,
                    transform: Matrix4.identity()
                      ..translateByVector3(
                        Vector3(
                          0.0,
                          _isHovered ? NoraAnimations.hoverLiftSmall : 0.0,
                          0.0,
                        ),
                      ),
                    child: NoraLiquidGlassSurface(
                      intensity: GlassIntensity.medium,
                      // 任务型二级页统一用白色正圆;其余子页保持 12px 圆角方框。
                      borderRadius: widget.circular
                          ? BorderRadius.circular(side / 2)
                          : BorderRadius.circular(12),
                      interactiveTouch: false,
                      child: Center(
                        child: Icon(
                          // 圆形样式用带箭杆的左箭头,与玻璃方框的小尖角区分。
                          widget.circular
                              ? Icons.arrow_back
                              : Icons.arrow_back_ios_new,
                          size: widget.circular ? 20 : 16,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              widget.title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: widget.circular ? 18 : 20,
                fontWeight: widget.circular ? FontWeight.w700 : FontWeight.w600,
                color: tokens.colors.textPrimary,
                letterSpacing: -0.3,
              ),
            ),
          ),
          SizedBox(width: side + 2, child: Center(child: widget.trailing)),
        ],
      ),
    );
  }
}

/// 面板卡片:磨玻璃效果 + 多层阴影 + 悬浮动画。
///
/// [frosted] 启用磨玻璃(半透明底 + 背景模糊),默认 true,会自动响应全局设置。
/// [hoverable] 启用鼠标悬浮上浮动画,默认 true。
///
/// 典型位置:设置页中承载配置分组(开关行、入口行、选择器等)的容器卡片。
class PanelCard extends ConsumerStatefulWidget {
  /// 构造面板卡片。
  const PanelCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.margin,
    this.frosted = true,
    this.hoverable = true,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? margin;
  final bool frosted;
  final bool hoverable;

  @override
  ConsumerState<PanelCard> createState() => _PanelCardState();
}

/// [PanelCard] 的状态:跟踪悬浮,并在构建时读取全局磨玻璃开关。
class _PanelCardState extends ConsumerState<PanelCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final cardTokens = tokens.components.card;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 读取全局磨玻璃开关
    final frostedEnabled = ref.watch(
      settingsProvider.select((s) => s.frostedGlass),
    );
    final useFrosted = widget.frosted && frostedEnabled;

    // 收敛圆角尺度（最大 18dp），保持现代 iOS 分组卡的干练比例。
    final radius = cardTokens.radius.clamp(12.0, 18.0);
    final hasArtworkBackground = tokens.backgroundImage != null;

    final hoverShadows = hasArtworkBackground
        ? const <BoxShadow>[]
        : (_isHovered && widget.hoverable
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.26 : 0.05),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.08),
                    blurRadius: 20,
                    offset: const Offset(0, 7),
                  ),
                ]
              : null);

    // 内边距:使用 token 或回退到默认值
    final effectivePadding =
        widget.padding ?? EdgeInsets.all(cardTokens.padding);

    final Widget innerContent = widget.onTap != null
        ? Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(radius),
              child: Padding(padding: effectivePadding, child: widget.child),
            ),
          )
        : Padding(padding: effectivePadding, child: widget.child);

    // margin 与阴影必须在玻璃层外侧。
    Widget card = useFrosted
        ? NoraLiquidGlassSurface(
            intensity: GlassIntensity.medium,
            borderRadius: BorderRadius.circular(radius),
            margin: widget.margin,
            padding: EdgeInsets.zero,
            shadows: hoverShadows,
            lite: true,
            child: innerContent,
          )
        : Container(
            margin: widget.margin,
            decoration: BoxDecoration(
              color: tokens.colors.surface,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: tokens.colors.hairline, width: 0.7),
              boxShadow: hasArtworkBackground
                  ? const <BoxShadow>[]
                  : (hoverShadows ??
                        [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.20 : 0.04,
                            ),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ]),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: innerContent,
            ),
          );

    // 悬浮动画
    if (widget.hoverable) {
      card = MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: AnimatedContainer(
          duration: NoraAnimations.standard,
          curve: NoraAnimations.easeOut,
          transform: Matrix4.identity()
            ..translateByVector3(
              Vector3(
                0.0,
                _isHovered ? NoraAnimations.hoverLiftMedium : 0.0,
                0.0,
              ),
            ),
          child: card,
        ),
      );
    }

    if (widget.onTap != null) {
      card = Semantics(button: true, child: card);
    }

    return card;
  }
}

/// 设置分组小标题：克制的 13px 次级粗体，与 iOS Inset Grouped 风格一致。
class SettingsSectionHeader extends StatelessWidget {
  /// 创建设置分组小标题。
  const SettingsSectionHeader(this.text, {super.key, this.trailing});

  /// 分组标题文案。
  final String text;

  /// 可选右侧操作组件。
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: tokens.typo.caption.copyWith(
                fontWeight: FontWeight.w700,
                color: tokens.colors.textSecondary,
                letterSpacing: 0.3,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 设置分组容器卡片：将多个条目收拢在同一张液态玻璃卡片内，组内以细分隔线区隔。
class SettingsGroupCard extends StatelessWidget {
  /// 创建设置分组容器卡片。
  const SettingsGroupCard({
    super.key,
    required this.children,
    this.margin,
    this.dividerIndent = 64,
  });

  /// 组内条目列表。
  final List<Widget> children;

  /// 卡片外边距。
  final EdgeInsetsGeometry? margin;

  /// 组内分隔线左侧缩进（默认对齐图标右侧文字起点）。
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return PanelCard(
      margin: margin ?? const EdgeInsets.only(bottom: 4),
      padding: EdgeInsets.zero,
      hoverable: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 0.6,
                thickness: 0.6,
                indent: dividerIndent,
                endIndent: 14,
                color: tokens.colors.hairline,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// 提示条语义类型,决定主色:info=accent、warn=warning、ok=success。
enum NoticeBarKind { info, warn, ok }

/// 提示条:圆角 10,主色 8% 底 + 25% 边框,13px 文字。
///
/// 典型位置:面板下方或页面底部的状态/错误提示条,可带重试等操作。
class NoticeBar extends StatelessWidget {
  /// 构造提示条。
  const NoticeBar({
    super.key,
    required this.text,
    this.kind = NoticeBarKind.info,
    this.icon,
    this.trailing,
    this.onTap,
  });

  final NoticeBarKind kind;
  final IconData? icon;
  final String text;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final color = switch (kind) {
      NoticeBarKind.info => tokens.colors.accent,
      NoticeBarKind.warn => tokens.colors.warning,
      NoticeBarKind.ok => tokens.colors.success,
    };
    final defaultIcon = switch (kind) {
      NoticeBarKind.info => Icons.info_outline,
      NoticeBarKind.warn => Icons.warning_amber_rounded,
      NoticeBarKind.ok => Icons.check_circle_outline,
    };
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon ?? defaultIcon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: tokens.colors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: content,
      ),
    );
  }
}

/// 开关行:bodyStrong 标题 + caption 描述 + 右侧 Switch(accent 高亮)。
///
/// 典型位置:面板卡片内的开关型设置行(如磨玻璃开关)。
class ToggleRow extends StatelessWidget {
  /// 构造开关行。
  const ToggleRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.description,
    this.enabled = true,
    this.contentPadding = const EdgeInsets.symmetric(vertical: 10),
  });

  final String title;
  final String? description;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  /// 行内边距，置于 [SettingsGroupCard] 内时可传水平内边距。
  final EdgeInsetsGeometry contentPadding;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: contentPadding,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: tokens.typo.bodyStrong.copyWith(
                    color: enabled
                        ? tokens.colors.textPrimary
                        : tokens.colors.textSecondary,
                  ),
                ),
                if (description != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    description!,
                    style: tokens.typo.caption.copyWith(
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(
            value: value,
            onChanged: enabled ? onChanged : null,
            activeThumbColor: Colors.white,
            activeTrackColor: tokens.colors.accent,
          ),
        ],
      ),
    );
  }
}

/// 功能入口行:36px 轻透色徽章 + 标题(可带 [NoraBadge]) + 副标题 + chevron_right。
///
/// 支持独立 [PanelCard] 模式与 [inGroup] 分组模式（用于 [SettingsGroupCard] 内部）。
class EntryRow extends StatefulWidget {
  /// 构造功能入口行。
  const EntryRow({
    super.key,
    required this.icon,
    required this.title,
    this.colors,
    this.subtitle,
    this.badge,
    this.onTap,
    this.showChevron = true,
    this.trailing,
    this.inGroup = false,
  });

  /// 图标配色,缺省为 accent。
  final List<Color>? colors;
  final IconData icon;
  final String title;
  final String? subtitle;

  /// 标题右侧徽章,通常为 [NoraBadge]。
  final Widget? badge;
  final VoidCallback? onTap;
  final bool showChevron;

  /// 行尾自定义组件（如操作按钮），优先于 chevron。
  final Widget? trailing;

  /// 是否嵌入 [SettingsGroupCard] 内：为 true 时不额外包一层 [PanelCard]。
  final bool inGroup;

  @override
  State<EntryRow> createState() => _EntryRowState();
}

/// [EntryRow] 的状态,仅跟踪悬浮右移动画。
class _EntryRowState extends State<EntryRow> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;
    final palette = widget.colors ?? [tokens.colors.accent, tokens.colors.accent];
    final primary = palette.first;
    final secondary = palette.last;

    final rowContent = Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                primary.withValues(alpha: isDark ? 0.24 : 0.14),
                secondary.withValues(alpha: isDark ? 0.14 : 0.08),
              ],
            ),
            border: Border.all(
              color: primary.withValues(alpha: isDark ? 0.32 : 0.20),
              width: 0.7,
            ),
          ),
          alignment: Alignment.center,
          child: Icon(widget.icon, size: 19, color: primary),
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
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.bodyStrong.copyWith(
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                  ),
                  if (widget.badge != null) ...[
                    const SizedBox(width: 6),
                    widget.badge!,
                  ],
                ],
              ),
              if (widget.subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  widget.subtitle!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (widget.trailing != null)
          widget.trailing!
        else if (widget.showChevron)
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: tokens.colors.textTertiary,
          ),
      ],
    );

    if (widget.inGroup) {
      return Semantics(
        button: widget.onTap != null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: rowContent,
            ),
          ),
        ),
      );
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: NoraAnimations.standard,
        curve: NoraAnimations.easeOut,
        transform: Matrix4.identity()
          ..translateByVector3(
            Vector3(
              _isHovered ? NoraAnimations.hoverSlideRight : 0.0,
              0.0,
              0.0,
            ),
          ),
        child: PanelCard(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          onTap: widget.onTap,
          child: rowContent,
        ),
      ),
    );
  }
}

/// 胶囊选择器:选中项为 accent 渐变底 + 白字 + 阴影,
/// 未选项为 surfaceVariant 底 + text2 字。
///
/// 典型位置:面板卡片内的枚举值/档位胶囊选择行。
class ChipSelector<T> extends StatelessWidget {
  /// 构造胶囊选择器。
  const ChipSelector({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
  });

  /// 选项列表,record 为 (值, 文案)。
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in options)
          _Chip(
            label: label,
            active: value == selected,
            onTap: enabled ? () => onChanged(value) : null,
            tokens: tokens,
          ),
      ],
    );
  }
}

/// [ChipSelector] 渲染的单个胶囊,仅内部使用。
class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.active,
    required this.onTap,
    required this.tokens,
  });

  final String label;
  final bool active;
  final VoidCallback? onTap;
  final NoraThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(
                    colors: [tokens.colors.accent, tokens.colors.accent],
                  )
                : null,
            color: active ? null : tokens.colors.surfaceVariant,
            borderRadius: tokens.shape.rPill,
            boxShadow: active
                ? [
                    BoxShadow(
                      color: tokens.colors.accent.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : tokens.colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 小胶囊按钮:surfaceVariant 底,11px w700 文字;
/// [danger] 时 error 色文字,[warn] 时 warning 色文字。
///
/// 典型位置:卡片或行尾部的小型操作按钮(如重试、清除)。
class MiniPillButton extends StatelessWidget {
  /// 构造小胶囊按钮。
  const MiniPillButton({
    super.key,
    required this.label,
    this.onPressed,
    this.danger = false,
    this.warn = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool danger;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final fg = danger
        ? tokens.colors.danger
        : warn
        ? tokens.colors.warning
        : tokens.colors.textPrimary;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: InkWell(
        onTap: onPressed,
        borderRadius: tokens.shape.rPill,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: tokens.colors.surfaceVariant,
            borderRadius: tokens.shape.rPill,
            border: Border.all(color: tokens.colors.hairline),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

/// 标签滑杆:可选标签行(左标题右值) + Slider
///(track 高 4、active accent、inactive surfaceVariant、白色 thumb)。
///
/// 典型位置:面板卡片内的连续值设置行(如缩放、透明度类滑杆)。
class NoraSlider extends StatelessWidget {
  /// 构造标签滑杆。
  const NoraSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.label,
    this.valueText,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String? label;

  /// 右侧值文案,缺省显示 [value] 的原始字符串。
  final String? valueText;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                Text(
                  valueText ?? value.toStringAsFixed(2),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.accent,
                  ),
                ),
              ],
            ),
          ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: tokens.colors.accent,
            inactiveTrackColor: tokens.colors.surfaceVariant,
            thumbColor: Colors.white,
            overlayColor: tokens.colors.accent.withValues(alpha: 0.12),
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// 确认弹窗:磨玻璃背景、模糊遮罩、淡入+缩放动画。
/// 返回 true=确认,false=取消,null=点击外部关闭。
///
/// 典型位置:设置页危险操作(删除、卸载、退出等)前的统一二次确认。
Future<bool?> showNoraConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String okText = '确定',
  String cancelText = '取消',
  bool danger = false,
}) {
  final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
  final isDark = Theme.of(context).brightness == Brightness.dark;

  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.4),
    transitionDuration: const Duration(milliseconds: 250),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      // 淡入 + 弹性缩放动画
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutBack,
          ).drive(Tween<double>(begin: 0.9, end: 1.0)),
          child: child,
        ),
      );
    },
    pageBuilder: (context, animation, secondaryAnimation) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: NoraLiquidGlassSurface(
            intensity: GlassIntensity.heavy,
            borderRadius: BorderRadius.circular(22),
            constraints: const BoxConstraints(maxWidth: 340),
            padding: const EdgeInsets.all(24),
            tint: isDark
                ? Colors.black.withValues(alpha: 0.78)
                : tokens.colors.surface.withValues(alpha: 0.82),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.white.withValues(alpha: 0.2),
              width: 1,
            ),
            shadows: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 40,
                offset: const Offset(0, 20),
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 标题
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: tokens.colors.textPrimary,
                    letterSpacing: -0.2,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 12),
                // 内容
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 14,
                    color: tokens.colors.textSecondary,
                    height: 1.5,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 24),
                // 按钮组
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    NoraSecondaryButton(
                      label: cancelText,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                    const SizedBox(width: 12),
                    NoraPrimaryButton(
                      label: okText,
                      onPressed: () => Navigator.of(context).pop(true),
                      gradientColors: danger
                          ? [
                              tokens.colors.danger,
                              Color.lerp(
                                tokens.colors.danger,
                                Colors.red,
                                0.3,
                              )!,
                            ]
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// 状态点:9px 圆点,[glow] 时带同色辉光。
///
/// 典型位置:行内或面板中的连接/账号状态指示点。
class StatusDot extends StatelessWidget {
  /// 构造状态点。
  const StatusDot({super.key, required this.color, this.glow = true});

  final Color color;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: glow
            ? [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 6)]
            : null,
      ),
    );
  }
}

/// 进度条:4px 高 accent 渐变,两端圆角;[value] 为 null 时 indeterminate。
///
/// 典型位置:下载、同步等耗时操作的进度指示。
class ProgressLine extends StatelessWidget {
  /// 构造进度条;[value] 传 null 显示不确定进度。
  const ProgressLine({super.key, this.value});

  /// 0..1;null 表示不确定进度。
  final double? value;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final v = value;
    if (v == null) {
      return LinearProgressIndicator(
        minHeight: 4,
        borderRadius: tokens.shape.rPill,
        color: tokens.colors.accent,
        backgroundColor: tokens.colors.surfaceVariant,
      );
    }
    return Semantics(
      label: '进度',
      value: '${(v.clamp(0.0, 1.0) * 100).round()}%',
      child: ClipRRect(
        borderRadius: tokens.shape.rPill,
        child: Container(
          height: 4,
          color: tokens.colors.surfaceVariant,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: v.clamp(0.0, 1.0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [tokens.colors.accent, tokens.colors.accent],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
