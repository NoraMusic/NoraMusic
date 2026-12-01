import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 原文与翻译时间戳匹配允许的最大偏差。
const _translationTolerance = Duration(milliseconds: 500);

/// Index of the last line that has started, or -1 before the first line.
int lyricIndexAt(List<LyricLine> lines, Duration position) {
  var lower = 0;
  var upper = lines.length;
  while (lower < upper) {
    final middle = (lower + upper) ~/ 2;
    if (lines[middle].start <= position) {
      lower = middle + 1;
    } else {
      upper = middle;
    }
  }
  return lower - 1;
}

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

/// 播放器内的居中滚动歌词列表。
/// 自动跟随滚动以实测行高为准，包含换行后的当前行文字。
class CenteredLyrics extends StatefulWidget {
  /// 创建居中歌词列表。
  const CenteredLyrics({
    super.key,
    required this.lines,
    required this.activeIndex,
    required this.followPlayback,
    required this.animate,
    required this.fontSize,
    this.translations = const [],
    this.style = const PlayerLyricsSpec(),
    this.darkBackdrop,
    this.onSeek,
  });

  /// 按时间排序的原文歌词行。
  final List<LyricLine> lines;

  /// 翻译歌词;按时间戳(±500ms)匹配到原文行下方。
  final List<LyricLine> translations;

  /// 主题定义的歌词样式。
  final PlayerLyricsSpec style;
  final int activeIndex;
  final bool followPlayback;
  final bool animate;

  /// 歌词基础字号（当前行按样式再放大）。
  final double fontSize;

  /// 背景是否偏暗；为空时跟随当前主题亮度。
  final bool? darkBackdrop;

  /// 点击歌词行跳转到对应时间点。
  final void Function(Duration)? onSeek;

  /// 创建居中歌词状态。
  @override
  State<CenteredLyrics> createState() => _CenteredLyricsState();
}

/// 居中歌词状态：自动把当前行滚动到视口中央，用户手动浏览期间暂停跟随。
class _CenteredLyricsState extends State<CenteredLyrics> {
  final _scroll = ScrollController();
  /// 标记当前歌词行的位置，作为 ensureVisible 的对齐目标。
  final _active = GlobalKey();
  /// 手动滚动结束后恢复自动居中的定时器。
  Timer? _resume;
  /// 行高动画结束后补一次居中的定时器。
  Timer? _settle;
  /// 用户是否正在手动滚动。
  bool _manual = false;
  /// 是否已排入帧末居中任务，避免重复调度。
  bool _scheduled = false;
  /// 上一次的布局指纹（行索引 + 几何），用于去重居中调度。
  Object? _layout;
  /// 上一次的几何指纹（尺寸/字号/文字缩放/样式），变化时需补稳定后居中。
  Object? _geometry;
  late List<String?> _translations = matchTranslations(
    widget.lines,
    widget.translations,
  );

  /// 歌词列表变化时重置手动浏览标记与布局缓存，重新自动居中。
  @override
  void didUpdateWidget(CenteredLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    final linesChanged = !identical(oldWidget.lines, widget.lines);
    final translationsChanged = !identical(
      oldWidget.translations,
      widget.translations,
    );
    if (linesChanged || translationsChanged) {
      _translations = matchTranslations(widget.lines, widget.translations);
    }
    if (linesChanged || translationsChanged || !widget.followPlayback) {
      _resume?.cancel();
      _settle?.cancel();
      _manual = false;
      _layout = null;
      _geometry = null;
    }
  }

  /// 取消待执行的定时器并释放滚动控制器。
  @override
  void dispose() {
    _resume?.cancel();
    _settle?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// 帧末把当前歌词行滚动到视口中央；手动浏览或已有排队任务时跳过。
  void _scheduleCenter({bool immediate = false}) {
    if (_scheduled || _manual || !widget.followPlayback) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted ||
          _manual ||
          !widget.followPlayback ||
          !_scroll.hasClients) {
        return;
      }
      final target = _active.currentContext?.findRenderObject();
      if (target == null || !target.attached) return;
      // Position.ensureVisible 只滚动本视口，不会影响祖先页面。
      unawaited(
        _scroll.position.ensureVisible(
          target,
          alignment: 0.5,
          duration: immediate || !widget.animate
              ? Duration.zero
              : const Duration(milliseconds: 400),
          curve: Curves.easeInOutCubic,
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// 字号变化后行高仍有 300ms 动画，立即居中会落在旧几何上，
  /// 因此动画结束后再补一次居中。
  void _scheduleSettleCenter() {
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 320), () {
      if (!mounted || _manual) return;
      _scheduleCenter();
    });
  }

  /// 跟踪手动滚动：拖拽时暂停自动居中，滚动结束 2 秒后恢复并回中。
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

  /// 构建上下渐隐、可滚动的歌词列。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final index = widget.activeIndex;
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
        // 仅在行索引或几何变化时重新调度居中，避免每次重建都滚动；
        // 几何变化后行高动画未结束，还要补一次稳定后居中。
        final layout = (index, geometry);
        if (widget.followPlayback && _layout != layout) {
          final firstLayout = _layout == null;
          _layout = layout;
          _scheduleCenter(immediate: firstLayout);
          if (geometryChanged && !firstLayout && widget.animate) {
            _scheduleSettleCenter();
          }
        }
        return NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ShaderMask(
            shaderCallback: (Rect bounds) {
              final fadeEdge = widget.style.fadeEdge.clamp(0.06, 0.14);
              return LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0.0, fadeEdge, 1.0 - fadeEdge, 1.0],
              ).createShader(bounds);
            },
            blendMode: BlendMode.dstIn,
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
                          ? _translations[i]
                          : null,
                      isActive: i == index,
                      distance: (i - index).abs(),
                      fontSize: widget.fontSize,
                      style: widget.style,
                      animate: widget.animate,
                      darkBackdrop:
                          widget.darkBackdrop ??
                          (tokens.brightness == Brightness.dark),
                      tokens: tokens,
                      onTap: widget.onSeek != null
                          ? () {
                              HapticFeedback.lightImpact();
                              widget.onSeek!(widget.lines[i].start);
                            }
                          : null,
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

/// 单行歌词组件：当前行高亮放大，其余行按距离降低透明度并模糊。
class _LyricLineWidget extends StatefulWidget {
  /// 创建一个歌词行；[lineKey] 挂到当前行供居中定位。
  const _LyricLineWidget({
    super.key,
    required this.lineKey,
    required this.line,
    required this.isActive,
    required this.distance,
    required this.fontSize,
    required this.style,
    required this.animate,
    required this.darkBackdrop,
    required this.tokens,
    this.translation,
    this.onTap,
  });

  final Key? lineKey;
  final LyricLine line;
  final String? translation;
  final bool isActive;
  final int distance;
  final double fontSize;
  final PlayerLyricsSpec style;
  final bool animate;
  final bool darkBackdrop;
  final NoraThemeTokens tokens;
  final VoidCallback? onTap;

  /// 创建歌词行状态。
  @override
  State<_LyricLineWidget> createState() => _LyricLineWidgetState();
}

/// 歌词行状态：用显式动画实现按下缩小、抬起回弹的触感反馈。
class _LyricLineWidgetState extends State<_LyricLineWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  /// 初始化按下回弹的缩放动画。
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

  /// 释放缩放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 按当前行/非当前行组合文字样式、高亮、翻译行与模糊效果。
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

    final shadows = (!active || !widget.darkBackdrop)
        ? null
        : switch (style.highlight) {
            PlayerLyricsHighlight.solid => null,
            PlayerLyricsHighlight.glow => [
              Shadow(
                color: colors.accent.withValues(alpha: 0.48),
                blurRadius: 14,
              ),
            ],
            PlayerLyricsHighlight.gradient => [
              Shadow(
                color: colors.accent.withValues(alpha: 0.35),
                blurRadius: 18,
              ),
            ],
          };
    final activeColor = style.highlight == PlayerLyricsHighlight.gradient
        ? colors.textPrimary
        : colors.accent;
    final minFloor = switch (widget.distance) {
      1 => 0.58,
      2 => 0.44,
      _ => 0.30,
    };
    final effectiveOpacity = math.max(opacity, minFloor);
    final inactiveInk = widget.darkBackdrop
        ? const Color(0xFFE6E9F0)
        : Color.lerp(colors.textPrimary, colors.textSecondary, 0.45)!;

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
                : inactiveInk.withValues(alpha: effectiveOpacity),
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
                color: inactiveInk.withValues(
                  alpha: active ? 0.85 : effectiveOpacity * 0.85,
                ),
              ),
            ),
          ),
      ],
    );

    // 非当前行按距离轻度虚化，上限 0.85 避免中远行糊成一团。
    final sigma = active
        ? 0.0
        : (style.blurInactive * 0.35 * widget.distance).clamp(0.0, 0.85);
    if (sigma > 0) {
      content = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: content,
      );
    }

    return GestureDetector(
      key: widget.lineKey,
      onTap: widget.onTap,
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.tokens.space.xs,
            vertical: MediaQuery.sizeOf(context).height < 480
                ? widget.tokens.space.xs
                : widget.tokens.space.md,
          ),
          child: content,
        ),
      ),
    );
  }
}
