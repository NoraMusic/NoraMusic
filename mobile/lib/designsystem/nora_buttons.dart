import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 轻量按压缩放包装器：直接走 GPU 合成层缩放，无 SaveLayer 开销。
class NoraButtonScale extends StatefulWidget {
  const NoraButtonScale({
    super.key,
    required this.enabled,
    required this.pressScale,
    required this.child,
  });

  final bool enabled;
  final double pressScale;
  final Widget child;

  @override
  State<NoraButtonScale> createState() => _NoraButtonScaleState();
}

class _NoraButtonScaleState extends State<NoraButtonScale> {
  bool _pressed = false;

  @override
  void didUpdateWidget(covariant NoraButtonScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _pressed) {
      _pressed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    if (disableMotion) return widget.child;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enabled
          ? (_) {
              if (!_pressed) setState(() => _pressed = true);
            }
          : null,
      onPointerUp: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      onPointerCancel: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed && widget.enabled ? widget.pressScale : 1.0,
        duration: _pressed
            ? const Duration(milliseconds: 95)
            : MotionDurations.micro,
        curve: _pressed ? MotionCurves.micro : MotionSpring.interactiveCurve,
        child: widget.child,
      ),
    );
  }
}

/// Nora 主按钮：Ruby Crystal 液态玻璃胶囊 + 边缘折射高光 + 轻量按压缩放。
/// 所有视觉参数从 token 读取。
class NoraPrimaryButton extends StatefulWidget {
  /// 创建主按钮。
  const NoraPrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.gradientColors,
    this.fullWidth = false,
    this.loading = false,
  });

  /// 按钮文案。
  final String label;

  /// 点击回调，为空表示禁用。
  final VoidCallback? onPressed;

  /// 可选的前置图标。
  final IconData? icon;

  /// 自定义主色调（取首色作为宝石透射底色），缺省为 accent。
  final List<Color>? gradientColors;

  /// 是否撑满父容器宽度。
  final bool fullWidth;

  /// 加载中：显示进度指示器并禁用点击。
  final bool loading;

  /// 创建按压动画状态。
  @override
  State<NoraPrimaryButton> createState() => _NoraPrimaryButtonState();
}

/// 维护主按钮状态。
class _NoraPrimaryButtonState extends State<NoraPrimaryButton> {
  /// 渲染红宝石液态玻璃胶囊与加载/图标内容,并绑定触摸反馈。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;
    final enabled = widget.onPressed != null && !widget.loading;
    final baseColor = widget.gradientColors?.first ?? tokens.colors.accent;
    final buttonTokens = tokens.components.button;
    final fg = enabled ? tokens.colors.textOnAccent : tokens.colors.textSecondary;

    final tint = enabled
        ? baseColor.withValues(alpha: isDark ? 0.80 : 0.86)
        : tokens.colors.surfaceSunken.withValues(alpha: isDark ? 0.55 : 0.75);

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: NoraButtonScale(
        enabled: enabled,
        pressScale: 0.98,
        child: NoraLiquidGlassSurface(
          intensity: GlassIntensity.medium,
          isPill: true,
          lite: !enabled,
          interactiveTouch: false,
          refractionBoost: 0.02,
          width: widget.fullWidth ? double.infinity : null,
          constraints: BoxConstraints(minHeight: buttonTokens.height),
          tint: tint,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              splashFactory: NoSplash.splashFactory,
              splashColor: Colors.transparent,
              highlightColor: Colors.white.withValues(alpha: 0.14),
              hoverColor: Colors.transparent,
              borderRadius: tokens.shape.rPill,
              onTap: enabled
                  ? () {
                      HapticFeedback.lightImpact();
                      widget.onPressed?.call();
                    }
                  : null,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: buttonTokens.paddingH,
                vertical: 10,
              ),
              child: Row(
                mainAxisSize:
                    widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.loading) ...[
                    SizedBox(
                      width: buttonTokens.iconSize - 2,
                      height: buttonTokens.iconSize - 2,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: fg,
                      ),
                    ),
                    SizedBox(width: buttonTokens.iconGap),
                  ] else if (widget.icon != null) ...[
                    Icon(
                      widget.icon,
                      size: buttonTokens.iconSize - 2,
                      color: fg,
                    ),
                    SizedBox(width: buttonTokens.iconGap),
                  ],
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: fg,
                        letterSpacing: 0.3,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// Nora 次按钮：晶莹液态玻璃胶囊 + 软体按压形变 + 危险态着色。
/// 所有视觉参数从 token 读取。
class NoraSecondaryButton extends StatefulWidget {
  /// 创建次按钮。
  const NoraSecondaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.danger = false,
    this.fullWidth = false,
    this.loading = false,
  });

  /// 按钮文案。
  final String label;

  /// 点击回调，为空表示禁用。
  final VoidCallback? onPressed;

  /// 可选的前置图标。
  final IconData? icon;

  /// 危险样式：使用 danger 色替代 accent。
  final bool danger;

  /// 是否撑满父容器宽度。
  final bool fullWidth;

  /// 加载中：显示进度指示器并禁用点击。
  final bool loading;

  /// 创建状态。
  @override
  State<NoraSecondaryButton> createState() => _NoraSecondaryButtonState();
}

/// 渲染液态玻璃次按钮。
class _NoraSecondaryButtonState extends State<NoraSecondaryButton> {
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;
    final enabled = widget.onPressed != null && !widget.loading;
    final color = widget.danger ? tokens.colors.danger : tokens.colors.accent;
    final fg = enabled ? color : tokens.colors.textTertiary;
    final buttonTokens = tokens.components.button;

    final tint = !enabled
        ? tokens.colors.surfaceSunken.withValues(alpha: isDark ? 0.45 : 0.65)
        : widget.danger
            ? tokens.colors.danger.withValues(alpha: isDark ? 0.18 : 0.11)
            : (isDark ? const Color(0x521E2332) : const Color(0x66FFFFFF));

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: NoraButtonScale(
        enabled: enabled,
        pressScale: 0.98,
        child: NoraLiquidGlassSurface(
          intensity: GlassIntensity.light,
          isPill: true,
          lite: !enabled,
          interactiveTouch: false,
          width: widget.fullWidth ? double.infinity : null,
          constraints: BoxConstraints(minHeight: buttonTokens.tonalHeight),
          tint: tint,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              splashFactory: NoSplash.splashFactory,
              splashColor: Colors.transparent,
              highlightColor: isDark
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.black.withValues(alpha: 0.06),
              hoverColor: Colors.transparent,
              borderRadius: tokens.shape.rPill,
              onTap: enabled
                  ? () {
                      HapticFeedback.lightImpact();
                      widget.onPressed?.call();
                    }
                  : null,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: buttonTokens.paddingH,
                vertical: 10,
              ),
              child: Row(
                mainAxisSize:
                    widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.loading) ...[
                    SizedBox(
                      width: buttonTokens.iconSize - 2,
                      height: buttonTokens.iconSize - 2,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: fg,
                      ),
                    ),
                    SizedBox(width: buttonTokens.iconGap),
                  ] else if (widget.icon != null) ...[
                    Icon(
                      widget.icon,
                      size: buttonTokens.iconSize - 2,
                      color: fg,
                    ),
                    SizedBox(width: buttonTokens.iconGap),
                  ],
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: fg,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// 统一液态玻璃圆形/圆角图标按钮（返回、设置、收藏、传输控制、审批等）。
class NoraGlassIconButton extends StatelessWidget {
  /// 创建液态玻璃图标按钮。
  const NoraGlassIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 40,
    this.iconSize = 19,
    this.minTapSize,
    this.color,
    this.tint,
    this.primary = false,
    this.circular = true,
    this.borderRadius,
    this.tooltip,
    this.semanticLabel,
    this.excludeFromBatch = false,
    this.floating = false,
    this.shadows,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final double? minTapSize;
  final Color? color;
  final Color? tint;
  final bool primary;
  final bool circular;
  final BorderRadius? borderRadius;
  final String? tooltip;
  final String? semanticLabel;
  final bool excludeFromBatch;
  final bool floating;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final enabled = onTap != null;
    final disableMotion = MediaQuery.disableAnimationsOf(context);

    final resolvedTint = primary
        ? (enabled
            ? tokens.colors.accent.withValues(alpha: isDark ? 0.80 : 0.86)
            : tokens.colors.surfaceSunken.withValues(alpha: isDark ? 0.55 : 0.75))
        : (tint ??
              (floating
                  ? (isDark
                        ? Color.lerp(
                            tokens.colors.canvasElevated,
                            Colors.white,
                            0.14,
                          )!.withValues(alpha: 0.34)
                        : Colors.white.withValues(alpha: 0.22))
                  : null));
    final resolvedIconColor = color ??
        (primary
            ? (enabled ? tokens.colors.textOnAccent : tokens.colors.textTertiary)
            : (enabled ? tokens.colors.textPrimary : tokens.colors.textTertiary));
    final radius = circular
        ? BorderRadius.circular(size / 2)
        : (borderRadius ?? BorderRadius.circular(12));

    Widget button = NoraButtonScale(
      enabled: enabled && !floating,
      pressScale: 0.94,
      child: NoraLiquidGlassSurface(
        intensity: floating ? GlassIntensity.medium : GlassIntensity.light,
        isPill: circular,
        borderRadius: circular ? null : radius,
        width: size,
        height: size,
        lite: !enabled,
        interactiveTouch: floating && enabled && !disableMotion,
        floatingShadow: floating,
        excludeFromBatch: excludeFromBatch || floating,
        tint: resolvedTint,
        shadows: shadows,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            splashFactory: NoSplash.splashFactory,
            splashColor: Colors.transparent,
            highlightColor: isDark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.06),
            hoverColor: Colors.transparent,
            customBorder: circular ? const CircleBorder() : null,
            borderRadius: circular ? null : radius,
            onTap: enabled
                ? () {
                    HapticFeedback.lightImpact();
                    onTap?.call();
                  }
                : null,
            child: Center(
              child: Icon(icon, size: iconSize, color: resolvedIconColor),
            ),
          ),
        ),
      ),
    );

    if (minTapSize != null && minTapSize! > size) {
      button = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                HapticFeedback.lightImpact();
                onTap?.call();
              }
            : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: minTapSize!,
            minHeight: minTapSize!,
          ),
          child: Center(widthFactor: 1, heightFactor: 1, child: button),
        ),
      );
    }

    final label = semanticLabel ?? tooltip;
    if (label != null && label.isNotEmpty) {
      button = Semantics(
        button: true,
        enabled: enabled,
        label: label,
        child: button,
      );
    }

    if (tooltip != null && tooltip!.isNotEmpty) {
      button = Tooltip(message: tooltip!, child: button);
    }

    return button;
  }
}

/// 统一液态玻璃紧凑胶囊按钮（筛选项、次级操作、分页条、微胶囊操作）。
class NoraGlassPillButton extends StatelessWidget {
  /// 创建液态玻璃胶囊按钮。
  const NoraGlassPillButton({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.trailingIcon,
    this.iconSize = 16,
    this.height,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    this.selected = false,
    this.accentTinted = false,
    this.danger = false,
    this.warn = false,
    this.fullWidth = false,
    this.lite = false,
    this.enableBlur = true,
    this.textStyle,
    this.fitLabel = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final IconData? trailingIcon;
  final double iconSize;
  final double? height;
  final EdgeInsetsGeometry padding;
  final bool selected;
  final bool accentTinted;
  final bool danger;
  final bool warn;
  final bool fullWidth;
  final bool lite;

  /// 是否模糊背景，关闭时可与页面中的轻玻璃卡片共用材质。
  final bool enableBlur;

  final TextStyle? textStyle;

  /// 在固定尺寸胶囊内按可用空间缩放单行标签。
  final bool fitLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final enabled = onTap != null;

    final Color? resolvedTint;
    final Color fg;
    if (selected) {
      resolvedTint = enabled
          ? tokens.colors.accent.withValues(alpha: isDark ? 0.82 : 0.88)
          : tokens.colors.surfaceSunken.withValues(alpha: isDark ? 0.55 : 0.75);
      fg = enabled ? tokens.colors.textOnAccent : tokens.colors.textTertiary;
    } else if (danger) {
      resolvedTint = tokens.colors.danger.withValues(alpha: isDark ? 0.18 : 0.12);
      fg = enabled
          ? tokens.colors.danger
          : tokens.colors.danger.withValues(alpha: 0.45);
    } else if (warn) {
      resolvedTint = tokens.colors.warning.withValues(alpha: isDark ? 0.18 : 0.12);
      fg = enabled
          ? tokens.colors.warning
          : tokens.colors.warning.withValues(alpha: 0.45);
    } else if (accentTinted) {
      resolvedTint = tokens.colors.accent.withValues(alpha: isDark ? 0.16 : 0.10);
      fg = enabled
          ? tokens.colors.accent
          : tokens.colors.accent.withValues(alpha: 0.45);
    } else {
      resolvedTint = null;
      fg = enabled ? tokens.colors.textPrimary : tokens.colors.textTertiary;
    }

    final resolvedStyle = (textStyle ??
            tokens.typo.caption.copyWith(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ))
        .copyWith(color: fg, decoration: TextDecoration.none);
    final text = Text(
      label,
      maxLines: 1,
      softWrap: fitLabel ? false : null,
      overflow: TextOverflow.ellipsis,
      style: resolvedStyle,
    );

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      child: NoraButtonScale(
        enabled: enabled,
        pressScale: 0.975,
        child: NoraLiquidGlassSurface(
          intensity: GlassIntensity.light,
          isPill: true,
          height: height,
          width: fullWidth ? double.infinity : null,
          lite: lite || !enabled,
          enableBlur: enableBlur,
          interactiveTouch: false,
          tint: resolvedTint,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              splashFactory: NoSplash.splashFactory,
              splashColor: Colors.transparent,
              highlightColor: selected
                  ? Colors.white.withValues(alpha: 0.14)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.black.withValues(alpha: 0.05)),
              hoverColor: Colors.transparent,
              borderRadius: tokens.shape.rPill,
              onTap: enabled
                  ? () {
                      HapticFeedback.lightImpact();
                      onTap?.call();
                    }
                  : null,
            child: Padding(
              padding: padding,
              child: Row(
                mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: iconSize, color: fg),
                    const SizedBox(width: 5),
                  ],
                  Flexible(
                    child: fitLabel
                        ? FittedBox(fit: BoxFit.scaleDown, child: text)
                        : text,
                  ),
                  if (trailingIcon != null) ...[
                    const SizedBox(width: 3),
                    Icon(trailingIcon, size: iconSize, color: fg),
                  ],
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}
