import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/router.dart';
import '../theme/tokens.dart';
import 'app_svg.dart';

// 毛玻璃容器
class Glass extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final List<BoxShadow>? shadow;
  const Glass({
    super.key,
    required this.child,
    this.radius = kRadiusL,
    this.padding,
    this.shadow,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: C.glass,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: C.glassBorder),
            boxShadow: shadow,
          ),
          child: child,
        ),
      ),
    );
  }
}

// 普通卡片
class CardBox extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final VoidCallback? onTap;
  const CardBox({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = kRadiusM,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      margin: margin,
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Pressable(onTap: onTap!, child: box);
  }
}

// 按压缩放反馈(:active scale .96)
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: const Duration(milliseconds: 150),
        child: widget.child,
      ),
    );
  }
}

// 主按钮(渐变)
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool ghost;
  final bool danger;
  final Widget? icon;
  final EdgeInsetsGeometry? padding;
  final double fontSize;
  const AppButton(
    this.label, {
    super.key,
    this.onTap,
    this.ghost = false,
    this.danger = false,
    this.icon,
    this.padding,
    this.fontSize = 14,
  });

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[icon!, const SizedBox(width: 7)],
        Text(
          label,
          style: ts(
            fontSize,
            w: FontWeight.w600,
            color: ghost ? C.text : Colors.white,
          ),
        ),
      ],
    );
    final box = Container(
      padding:
          padding ?? const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
      decoration: BoxDecoration(
        gradient: ghost
            ? null
            : (danger
                  ? const LinearGradient(
                      colors: [Color(0xFFEF4444), Color(0xFFF87171)],
                    )
                  : C.accentGrad),
        color: ghost ? C.surface2 : null,
        borderRadius: BorderRadius.circular(14),
        boxShadow: ghost
            ? null
            : [
                BoxShadow(
                  color: (danger ? const Color(0xFFEF4444) : C.accent)
                      .withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: content,
    );
    if (onTap == null) return box;
    return Pressable(onTap: onTap!, child: box);
  }
}

// 38×38 图标按钮
class IconBtn extends StatelessWidget {
  final Widget icon;
  final VoidCallback? onTap;
  final double size;
  const IconBtn({super.key, required this.icon, this.onTap, this.size = 38});

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: C.surfaceBorder),
      ),
      alignment: Alignment.center,
      child: icon,
    );
    if (onTap == null) return box;
    return Pressable(onTap: onTap!, child: box);
  }
}

// 开关(44×26,弹簧滑块)
class AppSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  const AppSwitch({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 44,
        height: 26,
        decoration: BoxDecoration(
          color: value ? C.accent : C.surface2,
          borderRadius: BorderRadius.circular(999),
        ),
        padding: const EdgeInsets.all(3),
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedSlide(
          offset: Offset.zero,
          duration: const Duration(milliseconds: 250),
          curve: kEaseSpring,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// 徽章:plan(即将支持) / dev(开发中) / blocked(暂不可用) / ok
class AppBadge extends StatelessWidget {
  final String text;
  final String kind; // plan | dev | blocked | ok
  const AppBadge(this.text, {super.key, this.kind = 'plan'});

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg, Color bd) = switch (kind) {
      'dev' => (C.warn, C.warnBadgeBg, C.warnBadgeBorder),
      'blocked' => (C.danger, C.dangerBadgeBg, C.dangerBadgeBorder),
      'ok' => (C.ok, C.okBadgeBg, C.okBadgeBorder),
      _ => (C.planBadgeText, C.planBadgeBg, C.planBadgeBorder),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: bd),
      ),
      child: Text(
        text,
        style: ts(10, w: FontWeight.w600, color: fg, height: 1.5),
      ),
    );
  }
}

// 分段控件
class SegControl extends StatelessWidget {
  final List<String> items;
  final int index;
  final ValueChanged<int> onChanged;
  const SegControl({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    gradient: i == index ? C.accentGrad : null,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: i == index
                        ? [
                            BoxShadow(
                              color: C.accent.withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    items[i],
                    style: ts(
                      13,
                      w: FontWeight.w600,
                      color: i == index ? Colors.white : C.text2,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// 区块标题(左侧 4×16 渐变刻度)
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            gradient: C.accentGrad,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: ts(17, w: FontWeight.w700)),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

// 列表项 stagger 入场(rise .45s,延迟 .02+.04×index,仅前 10 项有延迟)
class RiseIn extends StatefulWidget {
  final int index;
  final Widget child;
  const RiseIn({super.key, required this.index, required this.child});

  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;

  @override
  void initState() {
    super.initState();
    final delayMs = widget.index >= 10 ? 0 : 20 + widget.index * 40;
    _ctl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 450 + delayMs),
    );
    _ctl.forward();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final delayMs = widget.index >= 10 ? 0 : 20 + widget.index * 40;
    final begin = delayMs / (450 + delayMs);
    final anim = CurvedAnimation(
      parent: _ctl,
      curve: Interval(begin, 1, curve: kEase),
    );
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

// 主 Tab 页大标题(page-head:26px/800 + 可选副标题)
class PageHead extends StatelessWidget {
  final String title;
  final String? sub;
  final Widget? trailing;
  const PageHead(this.title, {super.key, this.sub, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(26, w: FontWeight.w800, ls: 0.5)),
                if (sub != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      sub!,
                      style: ts(12, w: FontWeight.w500, color: C.text2),
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

// 子页顶栏(art-top:返回键 + 居中 15px 标题 + 右侧操作)
class SubPageTop extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final VoidCallback? onBack;
  const SubPageTop(this.title, {super.key, this.trailing, this.onBack});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 16),
      child: Row(
        children: [
          IconBtn(
            icon: AppSvg('<path d="M15 6l-6 6 6 6"/>', size: 18, color: C.text),
            onTap: onBack ?? back,
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: ts(15, w: FontWeight.w700),
            ),
          ),
          SizedBox(width: 38, child: trailing),
        ],
      ),
    );
  }
}

// 渐变图标块(entry-ico)
class EntryIcon extends StatelessWidget {
  final List<Color> colors;
  final Widget child;
  final double size;
  final double radius;
  const EntryIcon({
    super.key,
    required this.colors,
    required this.child,
    this.size = 42,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}
