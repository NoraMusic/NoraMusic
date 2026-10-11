import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 页头：大标题 + 可选副标题与尾部操作。
class PageHead extends StatelessWidget {
  /// 创建页头。
  const PageHead(this.title, {super.key, this.sub, this.trailing});

  /// 主标题文案。
  final String title;
  /// 可选副标题。
  final String? sub;
  /// 可选尾部操作组件。
  final Widget? trailing;

  /// 渲染标题、副标题与尾部操作。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: tokens.colors.textPrimary,
                    letterSpacing: 0.5,
                  ),
                ),
                if (sub != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      sub!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[
            SizedBox(width: tokens.space.xs),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// 分节标题：左侧渐变强调条 + 文字 + 可选尾部。
class SectionTitle extends StatelessWidget {
  /// 创建分节标题。
  const SectionTitle(this.text, {super.key, this.trailing});

  /// 标题文案。
  final String text;
  /// 可选尾部操作组件。
  final Widget? trailing;

  /// 渲染强调条与标题行。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [tokens.colors.accent, tokens.colors.accent],
            ),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        SizedBox(width: tokens.space.xs),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: tokens.colors.textPrimary,
            ),
          ),
        ),
        if (trailing != null) ...[
          SizedBox(width: tokens.space.xs),
          trailing!,
        ],
      ],
    );
  }
}

/// 渐变底色的图标容器。
class GradientIcon extends StatelessWidget {
  /// 创建渐变图标容器。
  const GradientIcon({
    super.key,
    required this.colors,
    required this.child,
    this.size = 42,
    this.radius = 12,
  });

  /// 渐变色列表。
  final List<Color> colors;
  /// 容器内的图标内容。
  final Widget child;
  /// 容器边长。
  final double size;
  /// 圆角半径。
  final double radius;

  /// 渲染左上到右下的渐变圆角底并居中内容。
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

/// 个人主页使用的统计卡片。
class StatCard extends StatelessWidget {
  /// 创建统计卡片。
  const StatCard({
    super.key,
    required this.value,
    required this.label,
    required this.trend,
  });

  /// 数值文案。
  final String value;
  /// 指标名称。
  final String label;
  /// 趋势说明文案。
  final String trend;

  /// 渲染数值、名称与趋势的纵向卡片。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      width: 150,
      margin: EdgeInsets.only(right: tokens.space.sm),
      padding: EdgeInsets.all(tokens.space.md),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: BorderRadius.circular(tokens.shape.md),
        border: Border.all(color: tokens.colors.hairline),
        boxShadow: [
          BoxShadow(
            color: tokens.colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: tokens.colors.textPrimary,
            ),
          ),
          SizedBox(height: tokens.space.xxs),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
          ),
          SizedBox(height: tokens.space.xxs),
          Text(
            trend,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: tokens.colors.accent,
            ),
          ),
        ],
      ),
    );
  }
}

/// 个人主页功能宫格项。
class FunctionGridItem extends StatelessWidget {
  /// 创建功能宫格项。
  const FunctionGridItem({
    super.key,
    this.colors,
    required this.icon,
    required this.label,
    this.badge,
    required this.onTap,
  });

  /// 图标容器的渐变色，缺省使用 accent。
  final List<Color>? colors;
  /// 图标内容。
  final Widget icon;
  /// 功能名称。
  final String label;
  /// 可选右上角角标。
  final Widget? badge;
  /// 点击回调。
  final VoidCallback onTap;

  /// 渲染渐变图标 + 名称的卡片,并叠放可选角标。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final iconColors = colors ?? [tokens.colors.accent, tokens.colors.accent];
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.shape.md),
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(8, 13, 8, 10),
            decoration: BoxDecoration(
              color: tokens.colors.surface,
              borderRadius: BorderRadius.circular(tokens.shape.md),
              border: Border.all(color: tokens.colors.hairline),
              boxShadow: [
                BoxShadow(
                  color: tokens.colors.shadow,
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                GradientIcon(
                  colors: iconColors,
                  size: 40,
                  radius: 13,
                  child: icon,
                ),
                SizedBox(height: tokens.space.xs),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          if (badge != null)
            Positioned(top: 7, right: 7, child: badge!),
        ],
      ),
    );
  }
}

/// 胶囊形状态徽章。
class NoraBadge extends StatelessWidget {
  /// 创建徽章。
  const NoraBadge(this.text, {super.key, this.kind = NoraBadgeKind.plan});

  /// 徽章文案。
  final String text;
  /// 徽章配色类型。
  final NoraBadgeKind kind;

  /// 按类型取前景/背景/描边色渲染胶囊徽章。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final (fg, bg, bd) = switch (kind) {
      NoraBadgeKind.dev => (
        tokens.colors.warning,
        tokens.colors.warning.withValues(alpha: 0.12),
        tokens.colors.warning.withValues(alpha: 0.3),
      ),
      NoraBadgeKind.blocked => (
        tokens.colors.danger,
        tokens.colors.danger.withValues(alpha: 0.12),
        tokens.colors.danger.withValues(alpha: 0.3),
      ),
      NoraBadgeKind.ok => (
        tokens.colors.success,
        tokens.colors.success.withValues(alpha: 0.12),
        tokens.colors.success.withValues(alpha: 0.3),
      ),
      _ => (
        tokens.colors.accent,
        tokens.colors.accent.withValues(alpha: 0.14),
        tokens.colors.accent.withValues(alpha: 0.3),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: tokens.shape.rPill,
        border: Border.all(color: bd),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: fg,
          height: 1.5,
        ),
      ),
    );
  }
}

/// 徽章配色类型：套餐/开发/封禁/正常，分别对应 accent/warning/danger/success 色。
enum NoraBadgeKind { plan, dev, blocked, ok }
