import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

const _translationTolerance = Duration(milliseconds: 500);

/// 为每行原文找到时间戳最接近且在容差内的翻译;两份列表都按时间排序。
@visibleForTesting
List<String?> matchTranslations(
  List<LyricLine> lines,
  List<LyricLine> translations,
) {
  final result = List<String?>.filled(lines.length, null);
  if (translations.isEmpty) return result;
  var j = 0;
  for (var i = 0; i < lines.length; i++) {
    final start = lines[i].start;
    while (j + 1 < translations.length &&
        (translations[j + 1].start - start).abs() <=
            (translations[j].start - start).abs()) {
      j++;
    }
    final candidate = translations[j];
    if ((candidate.start - start).abs() <= _translationTolerance &&
        candidate.text.trim().isNotEmpty) {
      result[i] = candidate.text;
    }
  }
  return result;
}

/// Both player surfaces follow measured rows, including wrapped active text.
class CenteredLyrics extends StatefulWidget {
  const CenteredLyrics({
    super.key,
    required this.lines,
    required this.position,
    required this.fontSize,
    this.translations = const [],
    this.style = const PlayerLyricsSpec(),
    this.offset = Duration.zero,
    this.onTap,
    this.onSeek,
    this.onSwipeBack,
  });

  final List<LyricLine> lines;

  /// 翻译歌词;按时间戳(±500ms)匹配到原文行下方。
  final List<LyricLine> translations;

  /// 主题定义的歌词样式。
  final PlayerLyricsSpec style;
  final Duration position;
  final double fontSize;
  final Duration offset;
  final VoidCallback? onTap;
  final void Function(Duration)? onSeek;
  final VoidCallback? onSwipeBack;

  @override
  State<CenteredLyrics> createState() => _CenteredLyricsState();
}

class _CenteredLyricsState extends State<CenteredLyrics> {
  final _scroll = ScrollController();
  final _active = GlobalKey();
  Timer? _resume;
  Timer? _settle;
  bool _manual = false;
  bool _scheduled = false;
  Object? _layout;
  Object? _geometry;

  @override
  void didUpdateWidget(CenteredLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.lines, widget.lines)) {
      _resume?.cancel();
      _settle?.cancel();
      _manual = false;
      _layout = null;
      _geometry = null;
    }
  }

  @override
  void dispose() {
    _resume?.cancel();
    _settle?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _scheduleCenter() {
    if (_scheduled || _manual) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || _manual || !_scroll.hasClients) return;
      final target = _active.currentContext?.findRenderObject();
      if (target == null || !target.attached) return;
      final reduced = MediaQuery.disableAnimationsOf(context);
      // Position.ensureVisible only moves this viewport, not ancestor pages.
      unawaited(
        _scroll.position.ensureVisible(
          target,
          alignment: 0.5,
          duration: reduced ? Duration.zero : const Duration(milliseconds: 400),
          curve: Curves.easeInOutCubic,
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  // Row heights animate for 300ms after a font-size change, so a centering
  // pass taken immediately lands on stale geometry. Re-center once settled.
  void _scheduleSettleCenter() {
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 320), () {
      if (!mounted || _manual) return;
      _scheduleCenter();
    });
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _manual = true;
      _resume?.cancel();
    }
    if (notification is ScrollEndNotification && _manual) {
      _resume?.cancel();
      _resume = Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        _manual = false;
        _scheduleCenter();
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final shifted = widget.position - widget.offset;
    var index = 0;
    for (var i = 0; i < widget.lines.length; i++) {
      if (widget.lines[i].start <= shifted) index = i;
    }
    final translated = matchTranslations(widget.lines, widget.translations);
    final animate = !MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry = (
          constraints.maxWidth,
          constraints.maxHeight,
          widget.fontSize,
          MediaQuery.textScalerOf(context),
          widget.style,
          widget.translations.length,
        );
        final geometryChanged = _geometry != geometry;
        if (geometryChanged) _geometry = geometry;
        final layout = (index, geometry);
        if (_layout != layout) {
          _layout = layout;
          _scheduleCenter();
          if (geometryChanged) _scheduleSettleCenter();
        }
        return NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            // When rows support double-tap seeking, let their delayed tap
            // recognizer own the single-tap decision. Otherwise the parent
            // would return to the cover on the first tap of a double-tap.
            onTap: widget.onSeek == null ? widget.onTap : null,
            onHorizontalDragEnd: widget.onSwipeBack == null
                ? null
                : (details) {
                    if ((details.primaryVelocity ?? 0) > 300) {
                      widget.onSwipeBack!();
                    }
                  },
            child: SingleChildScrollView(
              key: const ValueKey('lyrics-viewport'),
              controller: _scroll,
              padding: EdgeInsets.symmetric(
                vertical: constraints.maxHeight / 2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < widget.lines.length; i++)
                    _LyricLineWidget(
                      key: ValueKey('lyric-line-$i'),
                      lineKey: i == index ? _active : null,
                      line: widget.lines[i],
                      translation: widget.style.showTranslation
                          ? translated[i]
                          : null,
                      isActive: i == index,
                      distance: (i - index).abs(),
                      fontSize: widget.fontSize,
                      style: widget.style,
                      animate: animate,
                      tokens: tokens,
                      onTap: widget.onTap,
                      onDoubleTap: widget.onSeek == null
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              widget.onSeek!(
                                widget.lines[i].start + widget.offset,
                              );
                            },
                      onVerticalDragEnd: widget.onSeek == null
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              widget.onSeek!(
                                widget.lines[i].start + widget.offset,
                              );
                            },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LyricLineWidget extends StatefulWidget {
  const _LyricLineWidget({
    super.key,
    required this.lineKey,
    required this.line,
    required this.isActive,
    required this.distance,
    required this.fontSize,
    required this.style,
    required this.animate,
    required this.tokens,
    this.translation,
    this.onTap,
    this.onDoubleTap,
    this.onVerticalDragEnd,
  });

  final Key? lineKey;
  final LyricLine line;
  final String? translation;
  final bool isActive;
  final int distance;
  final double fontSize;
  final PlayerLyricsSpec style;
  final bool animate;
  final NoraThemeTokens tokens;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onVerticalDragEnd;

  @override
  State<_LyricLineWidget> createState() => _LyricLineWidgetState();
}

class _LyricLineWidgetState extends State<_LyricLineWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  Timer? _tapTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.96,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _tapTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final colors = widget.tokens.colors;
    final active = widget.isActive;
    final opacity = style.opacityAt(widget.distance);
    final align = style.align == PlayerLyricsAlign.left
        ? TextAlign.left
        : TextAlign.center;
    final duration = widget.animate
        ? const Duration(milliseconds: 300)
        : Duration.zero;

    final shadows = !active
        ? null
        : switch (style.highlight) {
            PlayerLyricsHighlight.solid => null,
            PlayerLyricsHighlight.glow => [
              Shadow(
                color: colors.accent.withValues(alpha: 0.8),
                blurRadius: 18,
              ),
              Shadow(
                color: colors.accent.withValues(alpha: 0.4),
                blurRadius: 36,
              ),
            ],
            PlayerLyricsHighlight.gradient => [
              Shadow(
                color: colors.accent.withValues(alpha: 0.5),
                blurRadius: 28,
              ),
            ],
          };
    final activeColor = style.highlight == PlayerLyricsHighlight.gradient
        ? colors.textPrimary
        : colors.accent;

    Widget text = Text(widget.line.text, textAlign: align);
    if (active && style.highlight == PlayerLyricsHighlight.gradient) {
      text = ShaderMask(
        shaderCallback: (bounds) => LinearGradient(
          colors: [colors.accent, colors.accentPress],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(bounds),
        child: Text(
          widget.line.text,
          textAlign: align,
          style: const TextStyle(color: Colors.white),
        ),
      );
    }

    final translation = widget.translation;
    Widget content = Column(
      crossAxisAlignment: align == TextAlign.left
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedDefaultTextStyle(
          duration: duration,
          curve: Curves.easeInOut,
          style: TextStyle(
            fontSize: active
                ? widget.fontSize + style.activeScale
                : widget.fontSize,
            fontWeight: active ? FontWeight.w800 : FontWeight.w400,
            color: active
                ? activeColor
                : colors.textSecondary.withValues(alpha: opacity),
            height: style.lineHeight,
            decoration: TextDecoration.none,
            fontFamily: NoraThemeTokens.of(context).fontFamily,
            shadows: shadows,
          ),
          child: text,
        ),
        if (translation != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              translation,
              textAlign: align,
              style: TextStyle(
                fontSize: widget.fontSize * style.translationScale,
                height: 1.4,
                decoration: TextDecoration.none,
                fontFamily: NoraThemeTokens.of(context).fontFamily,
                color: colors.textSecondary.withValues(
                  alpha: active ? 0.85 : opacity * 0.8,
                ),
              ),
            ),
          ),
      ],
    );

    // 非当前行按距离模糊,上限 3 以控制开销。
    final sigma = active
        ? 0.0
        : (style.blurInactive * widget.distance).clamp(0.0, 3.0);
    if (sigma > 0) {
      content = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: content,
      );
    }

    return GestureDetector(
      key: widget.lineKey,
      onTap: widget.onDoubleTap == null
          ? widget.onTap
          : () {
              _tapTimer?.cancel();
              _tapTimer = Timer(const Duration(milliseconds: 260), () {
                if (mounted) widget.onTap?.call();
              });
            },
      onDoubleTap: widget.onDoubleTap == null
          ? null
          : () {
              _tapTimer?.cancel();
              widget.onDoubleTap!();
            },
      onVerticalDragEnd: widget.onVerticalDragEnd == null
          ? null
          : (_) => widget.onVerticalDragEnd!.call(),
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: content,
        ),
      ),
    );
  }
}
