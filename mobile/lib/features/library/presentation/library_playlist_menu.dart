import 'dart:math' as math;

import 'package:flutter/cupertino.dart'
    show CupertinoColors, CupertinoDynamicColor, CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

enum LibraryPlaylistMenuAction {
  sync('手动同步', CupertinoIcons.arrow_2_circlepath),
  select('批量选择', CupertinoIcons.text_badge_checkmark),
  delete('删除歌单', CupertinoIcons.trash);

  const LibraryPlaylistMenuAction(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// 在歌单工具栏的更多按钮下展开，并在菜单收起后返回所选操作。
Future<LibraryPlaylistMenuAction?> showLibraryPlaylistMenu(
  BuildContext context, {
  required GlobalKey anchorKey,
  required bool canSync,
  required bool syncing,
  required bool hasTracks,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final anchor = _anchorBounds(anchorKey, navigator);
  if (anchor == null) return null;

  final route = _LibraryPlaylistMenuRoute(
    anchorKey: anchorKey,
    initialAnchor: anchor,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    reduceMotion: MediaQuery.disableAnimationsOf(context),
    menu: _LibraryPlaylistMenu(
      canSync: canSync,
      syncing: syncing,
      hasTracks: hasTracks,
    ),
  );
  final action = await navigator.push(route);
  await route.completed;
  return action;
}

Rect? _anchorBounds(GlobalKey key, NavigatorState navigator) {
  final anchor = key.currentContext?.findRenderObject();
  final overlay = navigator.overlay?.context.findRenderObject();
  if (anchor is! RenderBox ||
      !anchor.attached ||
      !anchor.hasSize ||
      overlay is! RenderBox ||
      !overlay.attached) {
    return null;
  }
  final bounds = MatrixUtils.transformRect(
    anchor.getTransformTo(overlay),
    Offset.zero & anchor.size,
  );
  return bounds.isFinite ? bounds : null;
}

class _LibraryPlaylistMenuRoute extends PopupRoute<LibraryPlaylistMenuAction> {
  _LibraryPlaylistMenuRoute({
    required this.anchorKey,
    required this.initialAnchor,
    required this.themes,
    required this.barrierLabel,
    required this.reduceMotion,
    required this.menu,
  }) : super(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);

  final GlobalKey anchorKey;
  final Rect initialAnchor;
  final CapturedThemes themes;
  @override
  final String barrierLabel;
  final bool reduceMotion;
  final Widget menu;

  @override
  Color get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : MotionDurations.contentFade;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final reveal = animation.drive(CurveTween(curve: MotionCurves.contentFade));
    final content = reduceMotion
        ? menu
        : FadeTransition(
            opacity: reveal,
            child: ScaleTransition(
              alignment: Alignment.topRight,
              scale: reveal.drive(Tween<double>(begin: 0.94, end: 1)),
              child: menu,
            ),
          );
    return themes.wrap(
      LayoutBuilder(
        builder: (context, constraints) {
          final tokens = NoraTokens.of(context);
          final gap = tokens.space.sm;
          final safeArea = MediaQuery.paddingOf(context);
          final viewport = EdgeInsets.fromLTRB(
            math.max(safeArea.left, gap),
            math.max(safeArea.top, gap),
            math.max(safeArea.right, gap),
            math.max(safeArea.bottom, gap),
          ).deflateRect(Offset.zero & constraints.biggest);
          if (viewport.isEmpty) return const SizedBox.shrink();
          final anchor = _anchorBounds(anchorKey, navigator!) ?? initialAnchor;
          final width = math.min(
            NoraPlaylistDetailTokens.libraryMenuWidth,
            viewport.width,
          );
          final left = math.max(
            viewport.left,
            math.min(anchor.right, viewport.right) - width,
          );
          final top = math.max(
            viewport.top,
            math.min(
              anchor.bottom + gap,
              viewport.bottom - tokens.heights.touchTarget,
            ),
          );
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: left,
                top: top,
                width: width,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: viewport.bottom - top),
                  child: content,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LibraryPlaylistMenu extends StatelessWidget {
  const _LibraryPlaylistMenu({
    required this.canSync,
    required this.syncing,
    required this.hasTracks,
  });

  final bool canSync;
  final bool syncing;
  final bool hasTracks;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final dark = tokens.brightness == Brightness.dark;
    const radius = NoraPlaylistDetailTokens.libraryMenuRadius;
    const hairline = NoraPlaylistDetailTokens.libraryMenuHairline;
    return Semantics(
      namesRoute: true,
      label: '更多操作',
      explicitChildNodes: true,
      child: NoraLiquidGlassSurface(
        intensity: GlassIntensity.medium,
        lite: true,
        floatingShadow: true,
        borderRadius: radius,
        tint: tokens.colors.canvasElevated.withValues(
          alpha: NoraPlaylistDetailTokens.libraryMenuTintOpacity,
        ),
        border: Border.all(
          width: hairline,
          color: tokens.colors.textOnAccent.withValues(
            alpha: dark
                ? tokens.glass.borderOpacityDark
                : tokens.glass.borderOpacityLight,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const RoundedRectangleBorder(borderRadius: radius),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (canSync)
                  _LibraryPlaylistMenuItem(
                    action: LibraryPlaylistMenuAction.sync,
                    syncing: syncing,
                  ),
                if (canSync && hasTracks)
                  Divider(
                    height: hairline,
                    thickness: hairline,
                    color: tokens.colors.hairlineStrong,
                  ),
                if (hasTracks)
                  const _LibraryPlaylistMenuItem(
                    action: LibraryPlaylistMenuAction.select,
                  ),
                if (canSync || hasTracks)
                  SizedBox(
                    height: tokens.space.sm,
                    child: ColoredBox(
                      color: tokens.colors.textPrimary.withValues(
                        alpha: NoraPlaylistDetailTokens
                            .libraryMenuHighlightOpacity,
                      ),
                    ),
                  ),
                const _LibraryPlaylistMenuItem(
                  action: LibraryPlaylistMenuAction.delete,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryPlaylistMenuItem extends StatelessWidget {
  const _LibraryPlaylistMenuItem({required this.action, this.syncing = false});

  final LibraryPlaylistMenuAction action;
  final bool syncing;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final enabled = !syncing;
    final color = action == LibraryPlaylistMenuAction.delete
        ? CupertinoDynamicColor.resolve(CupertinoColors.destructiveRed, context)
        : enabled
        ? tokens.colors.textPrimary
        : tokens.colors.textSecondary;
    final highlight = tokens.colors.textPrimary.withValues(
      alpha: NoraPlaylistDetailTokens.libraryMenuHighlightOpacity,
    );
    return Semantics(
      button: true,
      enabled: enabled,
      child: InkWell(
        splashFactory: NoSplash.splashFactory,
        highlightColor: highlight,
        hoverColor: highlight,
        focusColor: tokens.colors.hairlineStrong,
        onTap: enabled
            ? () {
                if (ModalRoute.isCurrentOf(context) == true) {
                  Navigator.of(context).pop(action);
                }
              }
            : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: tokens.heights.touchTarget),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space.lg,
              vertical: tokens.space.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        action.label,
                        style: tokens.typo.body.copyWith(color: color),
                      ),
                      if (syncing)
                        Text(
                          '正在同步歌单…',
                          style: tokens.typo.caption.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(width: tokens.space.md),
                Icon(action.icon, size: tokens.heights.iconMd, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
