import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Page header with large title and optional subtitle/trailing.
class PageHead extends StatelessWidget {
  const PageHead(this.title, {super.key, this.sub, this.trailing});

  final String title;
  final String? sub;
  final Widget? trailing;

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

/// Section title with gradient accent bar.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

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

/// Gradient icon container.
class GradientIcon extends StatelessWidget {
  const GradientIcon({
    super.key,
    required this.colors,
    required this.child,
    this.size = 42,
    this.radius = 12,
  });

  final List<Color> colors;
  final Widget child;
  final double size;
  final double radius;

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

/// Stat card for profile page.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.value,
    required this.label,
    required this.trend,
  });

  final String value;
  final String label;
  final String trend;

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

/// Function grid item for profile page.
class FunctionGridItem extends StatelessWidget {
  const FunctionGridItem({
    super.key,
    this.colors,
    required this.icon,
    required this.label,
    this.badge,
    required this.onTap,
  });

  final List<Color>? colors;
  final Widget icon;
  final String label;
  final Widget? badge;
  final VoidCallback onTap;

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

/// Badge widget.
class NoraBadge extends StatelessWidget {
  const NoraBadge(this.text, {super.key, this.kind = NoraBadgeKind.plan});

  final String text;
  final NoraBadgeKind kind;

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
        borderRadius: BorderRadius.circular(999),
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

enum NoraBadgeKind { plan, dev, blocked, ok }
