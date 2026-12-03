import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 就近锚点液态玻璃悬浮菜单：
/// 以 [anchorContext] 对应的触发控件为基准自动定位，默认向下展开，
/// 下方空间不足（靠近底栏或安全区）时自动向上翻转，左右自动避让屏幕安全边距。
Future<T?> showNoraAnchoredMenu<T>(
  BuildContext context, {
  required BuildContext anchorContext,
  required WidgetBuilder builder,
  double width = 176,
  Alignment horizontalAlign = Alignment.centerLeft,
  double verticalOffset = 6,
}) {
  final overlay = Navigator.of(context, rootNavigator: true).overlay;
  final anchorBox = anchorContext.findRenderObject() as RenderBox?;
  final overlayBox = overlay?.context.findRenderObject() as RenderBox?;
  if (anchorBox == null || overlayBox == null || !anchorBox.hasSize) {
    return Future.value(null);
  }

  final anchorTopLeft = anchorBox.localToGlobal(
    Offset.zero,
    ancestor: overlayBox,
  );
  final anchorRect = anchorTopLeft & anchorBox.size;
  final disableMotion = MediaQuery.disableAnimationsOf(context);

  return Navigator.of(context, rootNavigator: true).push<T>(
    _NoraAnchoredMenuRoute<T>(
      anchorRect: anchorRect,
      menuWidth: width,
      horizontalAlign: horizontalAlign,
      verticalOffset: verticalOffset,
      disableMotion: disableMotion,
      builder: builder,
    ),
  );
}

class _NoraAnchoredMenuRoute<T> extends PopupRoute<T> {
  _NoraAnchoredMenuRoute({
    required this.anchorRect,
    required this.menuWidth,
    required this.horizontalAlign,
    required this.verticalOffset,
    required this.disableMotion,
    required this.builder,
  });

  final Rect anchorRect;
  final double menuWidth;
  final Alignment horizontalAlign;
  final double verticalOffset;
  final bool disableMotion;
  final WidgetBuilder builder;

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => '关闭菜单';

  @override
  Duration get transitionDuration =>
      disableMotion ? Duration.zero : const Duration(milliseconds: 180);

  @override
  Duration get reverseTransitionDuration =>
      disableMotion ? Duration.zero : const Duration(milliseconds: 130);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final media = MediaQuery.of(context);
    final tokens = NoraThemeTokens.of(context);
    final dark = tokens.brightness == Brightness.dark;
    final padding = media.padding;
    final screenSize = media.size;
    final preferBelow =
        screenSize.height - padding.bottom - anchorRect.bottom >= 168;
    final scaleAlignment = Alignment(
      horizontalAlign == Alignment.centerRight ? 0.85 : -0.85,
      preferBelow ? -1.0 : 1.0,
    );

    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    return SafeArea(
      top: false,
      bottom: false,
      child: CustomSingleChildLayout(
        delegate: _AnchoredMenuLayoutDelegate(
          anchorRect: anchorRect,
          menuWidth: menuWidth,
          horizontalAlign: horizontalAlign,
          verticalOffset: verticalOffset,
          safePadding: padding,
        ),
        child: FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
            alignment: scaleAlignment,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: menuWidth,
                maxWidth: menuWidth,
                maxHeight: math.max(
                  120,
                  screenSize.height - padding.top - padding.bottom - 32,
                ),
              ),
              child: NoraLiquidGlassSurface(
                intensity: GlassIntensity.medium,
                borderRadius: tokens.shape.rMd,
                lite: true,
                floatingShadow: true,
                excludeFromBatch: true,
                padding: EdgeInsets.symmetric(vertical: tokens.space.xs),
                tint: tokens.colors.canvasElevated.withAlpha(
                  dark ? 0xD2 : 0xD8,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: builder(context),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnchoredMenuLayoutDelegate extends SingleChildLayoutDelegate {
  _AnchoredMenuLayoutDelegate({
    required this.anchorRect,
    required this.menuWidth,
    required this.horizontalAlign,
    required this.verticalOffset,
    required this.safePadding,
  });

  final Rect anchorRect;
  final double menuWidth;
  final Alignment horizontalAlign;
  final double verticalOffset;
  final EdgeInsets safePadding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(constraints.biggest);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const edgeMargin = 12.0;
    final minX = safePadding.left + edgeMargin;
    final maxX = math.max(
      minX,
      size.width - safePadding.right - edgeMargin - childSize.width,
    );

    final rawX = horizontalAlign == Alignment.centerRight
        ? anchorRect.right - childSize.width
        : anchorRect.left;
    final x = rawX.clamp(minX, maxX);

    final minY = safePadding.top + edgeMargin;
    final maxY = math.max(
      minY,
      size.height - safePadding.bottom - edgeMargin - childSize.height,
    );

    final belowY = anchorRect.bottom + verticalOffset;
    final aboveY = anchorRect.top - verticalOffset - childSize.height;
    final fitsBelow =
        belowY + childSize.height <= size.height - safePadding.bottom - edgeMargin;
    final fitsAbove = aboveY >= minY;

    final double y;
    if (fitsBelow) {
      y = belowY;
    } else if (fitsAbove) {
      y = aboveY;
    } else {
      y = belowY.clamp(minY, maxY);
    }

    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_AnchoredMenuLayoutDelegate oldDelegate) =>
      anchorRect != oldDelegate.anchorRect ||
      menuWidth != oldDelegate.menuWidth ||
      horizontalAlign != oldDelegate.horizontalAlign ||
      verticalOffset != oldDelegate.verticalOffset ||
      safePadding != oldDelegate.safePadding;
}

/// 锚点菜单内的标准操作行，满足 44dp 最小触控高度与无障碍语义。
class NoraAnchoredMenuItem extends StatelessWidget {
  const NoraAnchoredMenuItem({
    super.key,
    required this.title,
    required this.onTap,
    this.leading,
    this.trailing,
    this.selected = false,
    this.destructive = false,
    this.maxLines = 1,
  });

  final String title;
  final VoidCallback onTap;
  final Widget? leading;
  final Widget? trailing;
  final bool selected;
  final bool destructive;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final textColor = destructive
        ? colors.danger
        : (selected ? colors.accent : colors.textPrimary);

    return Semantics(
      button: true,
      selected: selected,
      label: title,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space.md + 2,
              vertical: tokens.space.sm,
            ),
            child: Row(
              children: [
                if (leading case final widget?) ...[
                  widget,
                  SizedBox(width: tokens.space.sm + 2),
                ],
                Expanded(
                  child: Text(
                    title,
                    maxLines: maxLines,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typo.body.copyWith(
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: textColor,
                    ),
                  ),
                ),
                if (trailing case final widget?) ...[
                  SizedBox(width: tokens.space.sm),
                  widget,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
