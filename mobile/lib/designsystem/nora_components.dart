import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// Page header with large title and optional subtitle/trailing.
class PageHead extends StatelessWidget {
  const PageHead(this.title, {super.key, this.sub, this.trailing});

  final String title;
  final String? sub;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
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
                    color: ext.textPrimary,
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
                        color: ext.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: NoraSpacing.s8),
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
    final ext = NoraThemeExtension.of(context);
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [ext.accent, ext.accentSecondary],
            ),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: NoraSpacing.s8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: ext.textPrimary,
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: NoraSpacing.s8),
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
    final ext = NoraThemeExtension.of(context);
    return Container(
      width: 150,
      margin: const EdgeInsets.only(right: NoraSpacing.s12),
      padding: const EdgeInsets.all(NoraSpacing.s16),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
        boxShadow: NoraColors.cardShadow,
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
              color: ext.textPrimary,
            ),
          ),
          const SizedBox(height: NoraSpacing.s4),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: ext.textSecondary),
          ),
          const SizedBox(height: NoraSpacing.s4),
          Text(
            trend,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: ext.accent,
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
    final ext = NoraThemeExtension.of(context);
    final iconColors = colors ?? [ext.accent, ext.accentSecondary];
    return InkWell(
      onTap: onTap,
      borderRadius: NoraRadii.medium,
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(8, 13, 8, 10),
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(color: ext.border),
              boxShadow: NoraColors.cardShadow,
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
                const SizedBox(height: NoraSpacing.s8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ext.textPrimary,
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
    final ext = NoraThemeExtension.of(context);
    final (fg, bg, bd) = switch (kind) {
      NoraBadgeKind.dev => (
        ext.warning,
        ext.warning.withValues(alpha: 0.12),
        ext.warning.withValues(alpha: 0.3),
      ),
      NoraBadgeKind.blocked => (
        ext.error,
        ext.error.withValues(alpha: 0.12),
        ext.error.withValues(alpha: 0.3),
      ),
      NoraBadgeKind.ok => (
        ext.success,
        ext.success.withValues(alpha: 0.12),
        ext.success.withValues(alpha: 0.3),
      ),
      _ => (
        ext.accent,
        ext.accent.withValues(alpha: 0.14),
        ext.accent.withValues(alpha: 0.3),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: NoraRadii.full,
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
