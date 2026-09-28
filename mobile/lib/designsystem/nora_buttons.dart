import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_animations.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:vector_math/vector_math_64.dart' hide Colors;

/// Nora 主按钮：渐变背景 + 悬浮阴影 + 按压动画。
class NoraPrimaryButton extends StatefulWidget {
  const NoraPrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.gradientColors,
    this.fullWidth = false,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// 自定义渐变色，缺省为 accent → accentSecondary。
  final List<Color>? gradientColors;

  /// 是否撑满父容器宽度。
  final bool fullWidth;

  /// 加载中：显示进度指示器并禁用点击。
  final bool loading;

  @override
  State<NoraPrimaryButton> createState() => _NoraPrimaryButtonState();
}

class _NoraPrimaryButtonState extends State<NoraPrimaryButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 100),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final enabled = widget.onPressed != null && !widget.loading;
    final gradient = widget.gradientColors ??
        [
          ext.accent,
          Color.lerp(ext.accent, ext.accentSecondary, 0.7)!,
        ];

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      decoration: BoxDecoration(
        gradient: enabled
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradient,
              )
            : null,
        color: enabled ? null : ext.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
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
        Vector3(0.0, _isPressed ? NoraAnimations.pressDownOffset : 0.0, 0.0),
      ),
      child: Row(
        mainAxisSize: widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.loading) ...[
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
          ] else if (widget.icon != null) ...[
            Icon(
              widget.icon,
              size: 18,
              color: enabled ? Colors.white : ext.textSecondary,
            ),
            const SizedBox(width: 8),
          ],
          Text(
            widget.label,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: enabled ? Colors.white : ext.textSecondary,
              letterSpacing: 0.3,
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
class NoraSecondaryButton extends StatefulWidget {
  const NoraSecondaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.danger = false,
    this.fullWidth = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool danger;
  final bool fullWidth;

  @override
  State<NoraSecondaryButton> createState() => _NoraSecondaryButtonState();
}

class _NoraSecondaryButtonState extends State<NoraSecondaryButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final enabled = widget.onPressed != null;
    final color = widget.danger ? ext.error : ext.accent;

    return MouseRegion(
      onEnter: enabled ? (_) => setState(() => _isHovered = true) : null,
      onExit: enabled ? (_) => setState(() => _isHovered = false) : null,
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          decoration: BoxDecoration(
            color: enabled
                ? (_isHovered
                    ? color.withValues(alpha: 0.1)
                    : color.withValues(alpha: 0.04))
                : ext.surfaceVariant.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: enabled
                  ? (_isHovered
                      ? color.withValues(alpha: 0.5)
                      : color.withValues(alpha: 0.3))
                  : ext.border,
              width: 1.5,
            ),
          ),
          transform: Matrix4.identity()
            ..translateByVector3(Vector3(
              0.0,
              _isHovered && enabled ? NoraAnimations.hoverLiftSmall : 0.0,
              0.0,
            )),
          child: Row(
            mainAxisSize: widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: 18,
                  color: enabled ? color : ext.textSecondary,
                ),
                const SizedBox(width: 8),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: enabled ? color : ext.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
