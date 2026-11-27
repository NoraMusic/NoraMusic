import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 原文与翻译时间戳匹配允许的最大偏差。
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

/// 居中滚动歌词列表，播放页小卡与全屏歌词页两处共用。
/// 自动跟随滚动以实测行高为准，包含换行后的当前行文字。
class CenteredLyrics extends StatefulWidget {
  /// 创建居中歌词列表；[offset] 用于校准歌词时间轴。
  const CenteredLyrics({
    super.key,
    required this.lines,
    required this.position,
    required this.fontSize,
    this.translations = const [],
    this.style = const PlayerLyricsSpec(),
    this.offset = Duration.zero,
    this.topPadding = 0,
    this.darkBackdrop,
    this.onTap,
    this.onSeek,
    this.onSwipeBack,
  });

  /// 按时间排序的原文歌词行。
  final List<LyricLine> lines;

  /// 翻译歌词;按时间戳(±500ms)匹配到原文行下方。
  final List<LyricLine> translations;

  /// 主题定义的歌词样式。
  final PlayerLyricsSpec style;
  /// 当前播放位置，用于定位当前歌词行。
  final Duration position;
  /// 歌词基础字号（当前行按样式再放大）。
  final double fontSize;
  /// 歌词整体时间偏移，点击 seek 时会加回。
  final Duration offset;

  /// 全屏歌词的覆盖顶栏高度，自动跟随仍居中于可阅读区域。
  final double topPadding;

  /// 背景是否偏暗；为空时跟随当前主题亮度。
  final bool? darkBackdrop;
  /// 未提供 [onSeek] 时的整行点击回调。
  final VoidCallback? onTap;
  /// 点击歌词行跳转到对应时间点。
  final void Function(Duration)? onSeek;
  /// 向右滑动返回播放页的回调。
  final VoidCallback? onSwipeBack;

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

  /// 歌词列表变化时重置手动浏览标记与布局缓存，重新自动居中。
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

  /// 取消待执行的定时器并释放滚动控制器。
  @override
  void dispose() {
    _resume?.cancel();
    _settle?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// 帧末把当前歌词行滚动到视口中央；手动浏览或已有排队任务时跳过。
  void _scheduleCenter() {
    if (_scheduled || _manual) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || _manual || !_scroll.hasClients) return;
      final target = _active.currentContext?.findRenderObject();
      if (target == null || !target.attached) return;
      final reduced = MediaQuery.disableAnimationsOf(context);
      final alignmentExtent =
          _scroll.position.viewportDimension -
          (target is RenderBox ? target.size.height : 0);
      final alignment = alignmentExtent > 0
          ? (0.5 + widget.topPadding / (2 * alignmentExtent)).clamp(0.5, 1.0)
          : 0.5;
      // Position.ensureVisible 只滚动本视口，不会影响祖先页面。
      unawaited(
        _scroll.position.ensureVisible(
          target,
          alignment: alignment,
          duration: reduced ? Duration.zero : const Duration(milliseconds: 400),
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

  /// 计算当前行索引与翻译匹配，构建上下渐隐、可滚动的歌词列。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    // 用户时间偏移参与定位，保证与 seek 行为一致。
    final shifted = widget.position - widget.offset;
    // 取最后一个开始时间不晚于当前播放位置的歌词行为当前行。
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
          widget.topPadding,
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
        if (_layout != layout) {
          _layout = layout;
          _scheduleCenter();
          if (geometryChanged) _scheduleSettleCenter();
        }
        final height = constraints.maxHeight;
        final center = (height + widget.topPadding.clamp(0.0, height)) / 2;
        return NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: widget.onSwipeBack == null
                ? null
                : (details) {
                    if ((details.primaryVelocity ?? 0) > 300) {
                      widget.onSwipeBack!();
                    }
                  },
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
                  stops: [
                    0.0,
                    fadeEdge,
                    1.0 - fadeEdge,
                    1.0,
                  ],
                ).createShader(bounds);
              },
              blendMode: BlendMode.dstIn,
              child: SingleChildScrollView(
                key: const ValueKey('lyrics-viewport'),
                controller: _scroll,
                padding: EdgeInsets.only(top: center, bottom: height - center),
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
                        darkBackdrop:
                            widget.darkBackdrop ??
                            (tokens.brightness == Brightness.dark),
                        tokens: tokens,
                        onTap: widget.onSeek != null
                            ? () {
                                HapticFeedback.lightImpact();
                                widget.onSeek!(
                                  widget.lines[i].start + widget.offset,
                                );
                              }
                            : widget.onTap,
                      ),
                  ],
                ),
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
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: content,
        ),
      ),
    );
  }
}
