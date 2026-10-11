import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:vector_math/vector_math_64.dart' hide Colors;

/// Nora 主按钮：渐变背景 + 悬浮阴影 + 按压动画。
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

  /// 自定义渐变色，缺省为 accent → accentSecondary。
  final List<Color>? gradientColors;

  /// 是否撑满父容器宽度。
  final bool fullWidth;

  /// 加载中：显示进度指示器并禁用点击。
  final bool loading;

  /// 创建按压动画状态。
  @override
  State<NoraPrimaryButton> createState() => _NoraPrimaryButtonState();
}

/// 维护按压状态,驱动按钮下沉与阴影变化。
class _NoraPrimaryButtonState extends State<NoraPrimaryButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _isPressed = false;

  /// 初始化按压动画控制器。
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 100),
      vsync: this,
    );
  }

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 渲染渐变背景、按压阴影与加载/图标内容,并绑定触摸反馈。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final enabled = widget.onPressed != null && !widget.loading;
    final gradient = widget.gradientColors ??
        [
          tokens.colors.accent,
          Color.lerp(tokens.colors.accent, tokens.colors.accent, 0.7)!,
        ];

    final buttonTokens = tokens.components.button;

    final content = AnimatedContainer(
      duration: Duration(milliseconds: tokens.motion.fast.inMilliseconds),
      curve: tokens.motion.enter,
      padding: EdgeInsets.symmetric(
        horizontal: buttonTokens.paddingH,
        vertical: buttonTokens.height / 2 - buttonTokens.iconSize / 2 - 2,
      ),
      decoration: BoxDecoration(
        gradient: enabled
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradient,
              )
            : null,
        color: enabled ? null : tokens.colors.surfaceSunken,
        borderRadius: BorderRadius.circular(tokens.shape.md),
        boxShadow: enabled
            ? (_isPressed
                ? [
                    BoxShadow(
                      color: gradient[0].withValues(alpha: 0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: gradient[0].withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                    BoxShadow(
                      color: gradient[0].withValues(alpha: 0.15),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ])
            : null,
      ),
      transform: Matrix4.identity()..translateByVector3(
        Vector3(0.0, _isPressed ? tokens.motion.enterOffset : 0.0, 0.0),
      ),
      child: Row(
        mainAxisSize: widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.loading) ...[
            SizedBox(
              width: buttonTokens.iconSize - 2,
              height: buttonTokens.iconSize - 2,
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
            SizedBox(width: buttonTokens.iconGap),
          ] else if (widget.icon != null) ...[
            Icon(
              widget.icon,
              size: buttonTokens.iconSize - 2,
              color: enabled ? tokens.colors.textOnAccent : tokens.colors.textSecondary,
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
                color: enabled ? tokens.colors.textOnAccent : tokens.colors.textSecondary,
                letterSpacing: 0.3,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );

    if (!enabled) return content;

    return GestureDetector(
      onTapDown: (_) {
        setState(() => _isPressed = true);
        _controller.forward();
      },
      onTapUp: (_) {
        setState(() => _isPressed = false);
        _controller.reverse();
        widget.onPressed?.call();
      },
      onTapCancel: () {
        setState(() => _isPressed = false);
        _controller.reverse();
      },
      child: Semantics(
        button: true,
        label: widget.label,
        child: content,
      ),
    );
  }
}

/// Nora 次按钮：半透明底 + 柔和边框 + 悬浮动画。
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

  /// 创建悬浮态状态。
  @override
  State<NoraSecondaryButton> createState() => _NoraSecondaryButtonState();
}

/// 跟踪鼠标悬浮,驱动次按钮上浮与配色变化。
class _NoraSecondaryButtonState extends State<NoraSecondaryButton> {
  bool _isHovered = false;

  /// 渲染半透明底 + 柔和边框,悬浮时加深配色并上浮。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final enabled = widget.onPressed != null && !widget.loading;
    final color = widget.danger ? tokens.colors.danger : tokens.colors.accent;
    final buttonTokens = tokens.components.button;

    return MouseRegion(
      onEnter: enabled ? (_) => setState(() => _isHovered = true) : null,
      onExit: enabled ? (_) => setState(() => _isHovered = false) : null,
      child: GestureDetector(
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedContainer(
          duration: Duration(milliseconds: tokens.motion.normal.inMilliseconds),
          curve: tokens.motion.enter,
          padding: EdgeInsets.symmetric(
            horizontal: buttonTokens.paddingH,
            vertical: buttonTokens.height / 2 - buttonTokens.iconSize / 2 - 2,
          ),
          decoration: BoxDecoration(
            color: enabled
                ? (_isHovered
                    ? color.withValues(alpha: 0.1)
                    : color.withValues(alpha: 0.04))
                : tokens.colors.surfaceSunken.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(tokens.shape.md),
            border: Border.all(
              color: enabled
                  ? (_isHovered
                      ? color.withValues(alpha: 0.5)
                      : color.withValues(alpha: 0.3))
                  : tokens.colors.hairline,
              width: buttonTokens.borderWidth,
            ),
          ),
          transform: Matrix4.identity()
            ..translateByVector3(Vector3(
              0.0,
              _isHovered && enabled ? -2.0 : 0.0,
              0.0,
            )),
          child: Row(
            mainAxisSize: widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.loading) ...[
                SizedBox(
                  width: buttonTokens.iconSize - 2,
                  height: buttonTokens.iconSize - 2,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                ),
                SizedBox(width: buttonTokens.iconGap),
              ] else if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: buttonTokens.iconSize - 2,
                  color: enabled ? color : tokens.colors.textSecondary,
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
                    color: enabled ? color : tokens.colors.textSecondary,
                    decoration: TextDecoration.none,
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
