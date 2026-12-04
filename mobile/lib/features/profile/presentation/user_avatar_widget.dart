import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/profile/application/user_avatar_presets.dart';
import 'package:noramusic/features/profile/application/user_avatar_provider.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 个人页角标和头像选择面板共用的同步状态提示。
({IconData icon, Color color, String label}) userAvatarSyncStatus(
  UserAvatarSyncState state,
  NoraThemeTokens tokens, {
  required bool loggedIn,
}) {
  final colors = tokens.colors;
  if (!loggedIn) {
    return (
      icon: Icons.cloud_off_outlined,
      color: colors.textSecondary,
      label: '仅本机保存，登录后可同步',
    );
  }
  return switch (state) {
    UserAvatarSyncState.synced => (
      icon: Icons.cloud_done_outlined,
      color: colors.success,
      label: '已同步至云端',
    ),
    UserAvatarSyncState.syncing => (
      icon: Icons.cloud_upload_outlined,
      color: colors.accent,
      label: '正在同步…',
    ),
    UserAvatarSyncState.pendingUpload => (
      icon: Icons.cloud_queue_outlined,
      color: colors.warning,
      label: '头像待同步',
    ),
    UserAvatarSyncState.error => (
      icon: Icons.cloud_off_outlined,
      color: colors.danger,
      label: '头像同步失败',
    ),
    UserAvatarSyncState.localOnly => (
      icon: Icons.auto_awesome_outlined,
      color: colors.textSecondary,
      label: '使用默认头像',
    ),
  };
}

/// 展示当前用户的圆形头像：优先渲染已上传的自定义图片，
/// 否则渲染已选或系统随机分配的内置矢量头像。
class UserAvatarWidget extends ConsumerWidget {
  const UserAvatarWidget({
    super.key,
    required this.size,
    this.showBorder = true,
  });

  final double size;
  final bool showBorder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatar = ref.watch(userAvatarProvider);
    final tokens = NoraThemeTokens.of(context);
    final dark = tokens.brightness == Brightness.dark;
    final borderColor = showBorder
        ? (dark
            ? Colors.white.withValues(alpha: 0.16)
            : Colors.black.withValues(alpha: 0.08))
        : Colors.transparent;

    Widget content;
    if (avatar.isCustom && avatar.customBytes != null) {
      content = Image.memory(
        avatar.customBytes!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => UserAvatarPresetGraphic(
          preset: avatar.resolvedPreset,
          size: size,
        ),
      );
    } else {
      content = UserAvatarPresetGraphic(
        preset: avatar.resolvedPreset,
        size: size,
      );
    }

    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: showBorder ? Border.all(color: borderColor, width: 1) : null,
        ),
        child: ClipOval(child: content),
      ),
    );
  }
}

/// 单个内置矢量头像的渲染组件（渐变底 + 几何音乐底纹 + 居中矢量图标）。
class UserAvatarPresetGraphic extends StatelessWidget {
  const UserAvatarPresetGraphic({
    super.key,
    required this.preset,
    required this.size,
  });

  final UserAvatarPreset preset;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [preset.startColor, preset.endColor],
          ),
        ),
        child: CustomPaint(
          painter: _AvatarPatternPainter(preset.pattern),
          child: Center(
            child: Icon(
              preset.icon,
              size: (size * 0.48).clamp(16.0, 44.0),
              color: Colors.white.withValues(alpha: 0.96),
              applyTextScaling: false,
            ),
          ),
        ),
      ),
    );
  }
}

class _AvatarPatternPainter extends CustomPainter {
  const _AvatarPatternPainter(this.pattern);

  final UserAvatarPattern pattern;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (size.shortestSide * 0.032).clamp(1.0, 2.2)
      ..color = Colors.white.withValues(alpha: 0.16);
    final fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = Colors.white.withValues(alpha: 0.14);

    switch (pattern) {
      case UserAvatarPattern.vinyl:
        canvas.drawCircle(center, radius * 0.84, strokePaint);
        canvas.drawCircle(center, radius * 0.64, strokePaint);
        canvas.drawCircle(
          Offset(size.width * 0.22, size.height * 0.22),
          radius * 0.26,
          fillPaint,
        );
      case UserAvatarPattern.waves:
        for (var i = 0; i < 2; i++) {
          final path = Path();
          final yBase = size.height * (0.68 + i * 0.14);
          final amp = size.height * 0.07;
          path.moveTo(0, yBase);
          path.quadraticBezierTo(
            size.width * 0.25,
            yBase - amp,
            size.width * 0.5,
            yBase,
          );
          path.quadraticBezierTo(
            size.width * 0.75,
            yBase + amp,
            size.width,
            yBase,
          );
          canvas.drawPath(path, strokePaint);
        }
      case UserAvatarPattern.rings:
        canvas.drawCircle(
          Offset(size.width * 0.82, size.height * 0.2),
          radius * 0.45,
          strokePaint,
        );
        canvas.drawCircle(
          Offset(size.width * 0.16, size.height * 0.84),
          radius * 0.36,
          fillPaint,
        );
      case UserAvatarPattern.dots:
        const offsets = [
          Offset(0.22, 0.24),
          Offset(0.78, 0.22),
          Offset(0.82, 0.76),
          Offset(0.20, 0.78),
        ];
        for (final pos in offsets) {
          canvas.drawCircle(
            Offset(size.width * pos.dx, size.height * pos.dy),
            radius * 0.08,
            fillPaint,
          );
        }
      case UserAvatarPattern.aurora:
        final blobRect = Rect.fromCenter(
          center: Offset(size.width * 0.75, size.height * 0.24),
          width: size.width * 0.72,
          height: size.height * 0.54,
        );
        canvas.drawOval(blobRect, fillPaint);
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius * 0.82),
          math.pi * 0.15,
          math.pi * 0.7,
          false,
          strokePaint,
        );
      case UserAvatarPattern.bars:
        final barWidth = size.width * 0.08;
        final heights = [0.24, 0.40, 0.30, 0.44];
        for (var i = 0; i < heights.length; i++) {
          final x = size.width * (0.16 + i * 0.20);
          final h = size.height * heights[i];
          final rect = RRect.fromRectAndRadius(
            Rect.fromLTWH(x, size.height - h * 0.85, barWidth, h),
            Radius.circular(barWidth / 2),
          );
          canvas.drawRRect(rect, fillPaint);
        }
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarPatternPainter oldDelegate) =>
      oldDelegate.pattern != pattern;
}
