import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Both player surfaces follow measured rows, including wrapped active text.
class CenteredLyrics extends StatefulWidget {
  const CenteredLyrics({
    super.key,
    required this.lines,
    required this.position,
    required this.fontSize,
    this.offset = Duration.zero,
    this.onTap,
    this.onSeek,
  });

  final List<LyricLine> lines;
  final Duration position;
  final double fontSize;
  final Duration offset;
  final VoidCallback? onTap;
  final void Function(Duration)? onSeek;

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
      // Position.ensureVisible only moves this viewport, not ancestor pages.
      unawaited(
        _scroll.position.ensureVisible(
          target,
          alignment: 0.5,
          duration: const Duration(milliseconds: 400),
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry = (
          constraints.maxWidth,
          constraints.maxHeight,
          widget.fontSize,
          MediaQuery.textScalerOf(context),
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
          child: SingleChildScrollView(
            key: const ValueKey('lyrics-viewport'),
            controller: _scroll,
            padding: EdgeInsets.symmetric(vertical: constraints.maxHeight / 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < widget.lines.length; i++)
                  _LyricLineWidget(
                    key: ValueKey('lyric-line-$i'),
                    lineKey: i == index ? _active : null,
                    line: widget.lines[i],
                    isActive: i == index,
                    distance: (i - index).abs(),
                    fontSize: widget.fontSize,
                    tokens: tokens,
                    onTap: widget.onSeek != null
                        ? () {
                            HapticFeedback.lightImpact();
                            widget.onSeek!(widget.lines[i].start + widget.offset);
                          }
                        : widget.onTap,
                  ),
              ],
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
    required this.tokens,
    this.onTap,
  });

  final Key? lineKey;
  final LyricLine line;
  final bool isActive;
  final int distance;
  final double fontSize;
  final NoraThemeTokens tokens;
  final VoidCallback? onTap;

  @override
  State<_LyricLineWidget> createState() => _LyricLineWidgetState();
}

class _LyricLineWidgetState extends State<_LyricLineWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Calculate opacity based on distance from active line
    double opacity = 1.0;
    if (!widget.isActive) {
      if (widget.distance == 1) {
        opacity = 0.6;
      } else if (widget.distance == 2) {
        opacity = 0.4;
      } else if (widget.distance >= 3) {
        opacity = 0.25;
      }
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
          padding: const EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 8,
          ),
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            style: TextStyle(
              fontSize: widget.isActive
                  ? widget.fontSize + 5
                  : widget.fontSize,
              fontWeight: widget.isActive
                  ? FontWeight.w800
                  : FontWeight.w400,
              color: widget.isActive
                  ? widget.tokens.colors.textPrimary
                  : widget.tokens.colors.textSecondary.withValues(alpha: opacity),
              height: 1.5,
              decoration: TextDecoration.none,
              fontFamily: NoraThemeTokens.of(context).fontFamily,
              shadows: widget.isActive
                  ? [
                      Shadow(
                        color: widget.tokens.colors.accent.withValues(alpha: 0.5),
                        blurRadius: 28,
                      ),
                    ]
                  : null,
            ),
            child: widget.isActive
                ? ShaderMask(
                    shaderCallback: (bounds) => LinearGradient(
                      colors: [widget.tokens.colors.accent, widget.tokens.colors.accentPress],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ).createShader(bounds),
                    child: Text(
                      widget.line.text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
                  )
                : Text(
                    widget.line.text,
                    textAlign: TextAlign.center,
                  ),
          ),
        ),
      ),
    );
  }
}
