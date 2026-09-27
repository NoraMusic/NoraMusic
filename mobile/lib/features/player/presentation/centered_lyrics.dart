import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/lyrics.dart';

/// Both player surfaces follow measured rows, including wrapped active text.
class CenteredLyrics extends StatefulWidget {
  const CenteredLyrics({
    super.key,
    required this.lines,
    required this.position,
    required this.fontSize,
    this.onTap,
  });

  final List<LyricLine> lines;
  final Duration position;
  final double fontSize;
  final VoidCallback? onTap;

  @override
  State<CenteredLyrics> createState() => _CenteredLyricsState();
}

class _CenteredLyricsState extends State<CenteredLyrics> {
  final _scroll = ScrollController();
  final _active = GlobalKey();
  Timer? _resume;
  bool _manual = false;
  bool _scheduled = false;
  Object? _layout;

  @override
  void didUpdateWidget(CenteredLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.lines, widget.lines)) {
      _resume?.cancel();
      _manual = false;
      _layout = null;
    }
  }

  @override
  void dispose() {
    _resume?.cancel();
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
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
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
    final ext = NoraThemeExtension.of(context);
    var index = 0;
    for (var i = 0; i < widget.lines.length; i++) {
      if (widget.lines[i].start <= widget.position) index = i;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = (
          index,
          constraints.maxWidth,
          constraints.maxHeight,
          widget.fontSize,
          MediaQuery.textScalerOf(context),
        );
        if (_layout != layout) {
          _layout = layout;
          _scheduleCenter();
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
                  GestureDetector(
                    key: i == index ? _active : null,
                    onTap: widget.onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      child: Text(
                        widget.lines[i].text,
                        key: ValueKey('lyric-line-$i'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: i == index
                              ? widget.fontSize + 5
                              : widget.fontSize,
                          fontWeight: i == index
                              ? FontWeight.w800
                              : FontWeight.w400,
                          color: i == index
                              ? ext.textPrimary
                              : ext.textSecondary,
                          height: 1.5,
                          decoration: TextDecoration.none,
                          shadows: i == index
                              ? [
                                  Shadow(
                                    color: ext.accent.withValues(alpha: 0.45),
                                    blurRadius: 24,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
