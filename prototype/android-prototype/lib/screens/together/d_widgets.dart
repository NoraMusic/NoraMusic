import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/common.dart';

// 批次 D 内部共享小组件

// rise .3s 入场(聊天消息 / 房间预览卡)
class RiseOnce extends StatefulWidget {
  final Widget child;
  final Duration duration;
  const RiseOnce({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 300),
  });

  @override
  State<RiseOnce> createState() => _RiseOnceState();
}

class _RiseOnceState extends State<RiseOnce>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..forward();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anim = CurvedAnimation(parent: _ctl, curve: kEase);
    return AnimatedBuilder(
      animation: anim,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: anim.value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - anim.value)),
          child: child,
        ),
      ),
    );
  }
}

// 白色旋转 loading 环(acc-spin:15px,border 2,.8s linear infinite)
class BtnSpinner extends StatefulWidget {
  final double size;
  const BtnSpinner({super.key, this.size = 15});

  @override
  State<BtnSpinner> createState() => _BtnSpinnerState();
}

class _BtnSpinnerState extends State<BtnSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctl,
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _SpinPainter(),
      ),
      builder: (context, child) =>
          Transform.rotate(angle: _ctl.value * 2 * math.pi, child: child),
    );
  }
}

class _SpinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bg = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawArc(rect.deflate(1), 0, 2 * math.pi, false, bg);
    final fg = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect.deflate(1), -math.pi / 2, math.pi * 0.9, false, fg);
  }

  @override
  bool shouldRepaint(_SpinPainter old) => false;
}

// entry-row:42 渐变图标 + 标题/副标题 + 箭头
class EntryRow extends StatelessWidget {
  final Widget icon;
  final List<Color> grad;
  final String title;
  final String sub;
  final bool numSub;
  final Widget? titleExtra;
  final bool arrow;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double opacity;

  const EntryRow({
    super.key,
    required this.icon,
    required this.grad,
    required this.title,
    required this.sub,
    this.numSub = false,
    this.titleExtra,
    this.arrow = false,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.opacity = 1,
  });

  @override
  Widget build(BuildContext context) {
    final box = Opacity(
      opacity: opacity,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: grad,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: IconTheme(
                data: const IconThemeData(color: Colors.white),
                child: icon,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(15, w: FontWeight.w600),
                        ),
                      ),
                      if (titleExtra != null) ...[
                        const SizedBox(width: 7),
                        titleExtra!,
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: numSub
                        ? numTs(12, color: C.text2)
                        : ts(12, color: C.text2),
                  ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
            if (arrow)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: IconTheme(
                  data: IconThemeData(color: C.text2),
                  child: const Icon(Icons.chevron_right, size: 18),
                ),
              ),
          ],
        ),
      ),
    );
    if (onTap == null && onLongPress == null) return box;
    return Pressable(
      onTap: onTap ?? () {},
      onLongPress: onLongPress,
      child: box,
    );
  }
}

// dsp-row:标题 + 描述 + trailing(开关等)
class DspRow extends StatelessWidget {
  final String title;
  final String desc;
  final Widget? titleExtra;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  final double opacity;

  const DspRow({
    super.key,
    required this.title,
    required this.desc,
    this.titleExtra,
    this.trailing,
    this.onTap,
    this.titleColor,
    this.opacity = 1,
  });

  @override
  Widget build(BuildContext context) {
    final row = Opacity(
      opacity: opacity,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(
                            14.5,
                            w: FontWeight.w600,
                            color: titleColor,
                          ),
                        ),
                      ),
                      if (titleExtra != null) ...[
                        const SizedBox(width: 7),
                        titleExtra!,
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(desc, style: ts(11.5, color: C.text2, height: 1.4)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return Pressable(onTap: onTap!, child: row);
  }
}

// 提示条:lt-planbar(accent 蓝) / art-notice(warn 黄)
class NoticeBar extends StatelessWidget {
  final Widget icon;
  final List<Widget> children;
  final bool warn;
  final EdgeInsetsGeometry margin;

  const NoticeBar({
    super.key,
    required this.icon,
    required this.children,
    this.warn = false,
    this.margin = const EdgeInsets.only(bottom: 14),
  });

  @override
  Widget build(BuildContext context) {
    final tint = warn ? C.warn : C.accent;
    return Container(
      margin: margin,
      padding: warn
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 10)
          : const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: warn ? 0.08 : 0.09),
        borderRadius: BorderRadius.circular(kRadiusS),
        border: Border.all(color: tint.withValues(alpha: warn ? 0.25 : 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          IconTheme(
            data: IconThemeData(color: tint),
            child: icon,
          ),
          const SizedBox(width: 8),
          ...children,
        ],
      ),
    );
  }
}

// acc-field:图标 + 输入框(圆角 14, surface)
class AccField extends StatelessWidget {
  final Widget icon;
  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final int? maxLength;
  final EdgeInsetsGeometry margin;

  const AccField({
    super.key,
    required this.icon,
    required this.controller,
    this.hint = '',
    this.obscure = false,
    this.trailing,
    this.onChanged,
    this.maxLength,
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Row(
        children: [
          IconTheme(
            data: IconThemeData(color: C.text2),
            child: icon,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: obscure,
              maxLength: maxLength,
              onChanged: onChanged,
              style: ts(14),
              cursorColor: C.accent,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: ts(14, color: C.text2),
                border: InputBorder.none,
                counterText: '',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
