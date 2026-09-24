import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'common.dart';

// 确认对话框:遮罩 .55,玻璃卡,scale .9→1 弹簧 .3s
Future<bool?> showAppDialog(
  BuildContext context, {
  required String title,
  required String message,
  String okText = '确定',
  String cancelText = '取消',
  bool danger = false,
}) {
  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: const Color(0x8C04060A),
    transitionDuration: const Duration(milliseconds: 300),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: kEaseSpring);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween(begin: 0.9, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (ctx, _, __) => Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Glass(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(16, w: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(message, style: ts(13, color: C.text2, height: 1.6)),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AppButton(
                      cancelText,
                      ghost: true,
                      fontSize: 13,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 9,
                      ),
                      onTap: () => Navigator.of(ctx).pop(false),
                    ),
                    const SizedBox(width: 10),
                    AppButton(
                      okText,
                      danger: danger,
                      fontSize: 13,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 9,
                      ),
                      onTap: () => Navigator.of(ctx).pop(true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
