import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'common.dart';

// 底部弹层:弹簧滑入 .38s,遮罩 rgba(4,6,10,.5),玻璃容器,顶部圆角 22,grabber 38×4
Future<T?> showAppSheet<T>(
  BuildContext context, {
  String? title,
  required Widget child,
  double maxHeightFrac = 0.72,
  bool fillMax = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x8004060A),
    isScrollControlled: true,
    sheetAnimationStyle: AnimationStyle(
      duration: const Duration(milliseconds: 380),
      reverseDuration: const Duration(milliseconds: 280),
      curve: kEaseSpring,
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(ctx).size.height * maxHeightFrac,
      ),
      child: SizedBox(
        height: fillMax ? MediaQuery.of(ctx).size.height * maxHeightFrac : null,
        child: Container(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.vertical(top: Radius.circular(kRadiusL)),
            boxShadow: [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 30,
                offset: Offset(0, -8),
              ),
            ],
          ),
          child: Glass(
        radius: kRadiusL,
        child: Container(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.vertical(top: Radius.circular(kRadiusL)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 34),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: C.text2.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(title, style: ts(16, w: FontWeight.w700)),
                  ),
                child,
              ],
            ),
          ),
        ),
          ),
        ),
      ),
      ),
    ),
  );
}

// 弹层列表项
class SheetItem extends StatelessWidget {
  final Widget? icon;
  final String label;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? color;
  const SheetItem({
    super.key,
    this.icon,
    required this.label,
    this.trailing,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap ?? () {},
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
        child: Row(
          children: [
            if (icon != null) ...[
              IconTheme(
                data: IconThemeData(color: C.text2),
                child: icon!,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                label,
                style: ts(15, w: FontWeight.w500, color: color ?? C.text),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}
