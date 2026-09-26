import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';

/// An in-app overlay; it never requests Android's draw-over-other-apps permission.
class DebugOverlay extends StatefulWidget {
  const DebugOverlay({
    super.key,
    required this.child,
    required this.logger,
    required this.router,
  });

  final Widget child;
  final AppLogger logger;
  final GoRouter router;

  @override
  State<DebugOverlay> createState() => _DebugOverlayState();
}

class _DebugOverlayState extends State<DebugOverlay> {
  Offset? _position;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final padding = MediaQuery.paddingOf(context);
        final width = math.min(320.0, math.max(0.0, constraints.maxWidth - 24));
        final height = math.min(
          340.0,
          math.max(0.0, constraints.maxHeight - padding.vertical - 24),
        );
        final boxWidth = _expanded ? width : 48.0;
        final boxHeight = _expanded ? height : 48.0;
        final maxX = math.max(0.0, constraints.maxWidth - boxWidth - 12);
        final minY = padding.top + 12;
        final maxY = math.max(
          minY,
          constraints.maxHeight - padding.bottom - boxHeight - 12,
        );
        final initialPosition = Offset(maxX, minY + 48);
        final left = (_position?.dx ?? initialPosition.dx).clamp(12.0, maxX);
        final top = (_position?.dy ?? initialPosition.dy).clamp(minY, maxY);

        return Stack(
          children: [
            widget.child,
            Positioned(
              left: left,
              top: top,
              width: boxWidth,
              height: boxHeight,
              child: Material(
                elevation: 8,
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF192330)
                    : const Color(0xFFFFFFFF),
                child: _expanded
                    ? _panel(left, top)
                    : GestureDetector(
                        onPanUpdate: (details) =>
                            _move(details.delta, left, top),
                        child: Semantics(
                          label: '打开调试窗口（可拖动）',
                          child: IconButton(
                            key: const ValueKey('debug-overlay-toggle'),
                            onPressed: () => setState(() => _expanded = true),
                            icon: const Icon(Icons.bug_report_outlined),
                          ),
                        ),
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _move(Offset delta, double left, double top) {
    setState(() => _position = Offset(left + delta.dx, top + delta.dy));
  }

  Widget _panel(double left, double top) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (details) => _move(details.delta, left, top),
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                const SizedBox(width: 12),
                const Icon(Icons.drag_indicator, size: 18),
                const SizedBox(width: 4),
                const Expanded(
                  child: Text(
                    '调试',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  onPressed: widget.logger.clearDebugEntries,
                  icon: const Icon(
                    Icons.delete_outline,
                    semanticLabel: '清空调试记录',
                  ),
                ),
                IconButton(
                  key: const ValueKey('debug-overlay-collapse'),
                  onPressed: () => setState(() => _expanded = false),
                  icon: const Icon(Icons.close, semanticLabel: '收起调试窗口'),
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: scheme.outlineVariant),
        Expanded(
          child: ListenableBuilder(
            listenable: Listenable.merge([
              widget.logger.debugEntries,
              widget.router.routeInformationProvider,
            ]),
            builder: (context, _) {
              final entries = widget.logger.debugEntries.value;
              final route =
                  widget.router.routeInformationProvider.value.uri.path;
              return ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Text(
                    '路由  $route',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '错误记录 (${entries.length})',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 8),
                  if (entries.isEmpty)
                    const Text('暂无错误记录')
                  else
                    ...entries.reversed.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SelectableText(
                          entry,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
