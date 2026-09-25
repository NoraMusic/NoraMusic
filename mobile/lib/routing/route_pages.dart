import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/features/together/application/room_demo.dart';
import 'package:noramusic/features/together/presentation/together_pages.dart';

/// Temporary destination while the feature page groups are built in P0-04.
/// It proves that a route and its stable parameter are available to the page.
class RoutePlaceholderPage extends StatelessWidget {
  const RoutePlaceholderPage({
    super.key,
    required this.name,
    required this.title,
    this.stableId,
    this.fallback,
    this.onBack,
  });

  final String name;
  final String title;
  final String? stableId;
  final String? fallback;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      appBar: AppBar(
        title: Text(title),
        automaticallyImplyLeading: false,
        leading: fallback == null
            ? null
            : IconButton(
                tooltip: '返回',
                icon: const Icon(Icons.arrow_back),
                onPressed: onBack ?? () => routeBack(context, fallback!),
              ),
      ),
      body: Center(
        child: Column(
          key: ValueKey('route-$name'),
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('此页面暂不可用'),
            if (stableId != null) ...[
              const SizedBox(height: 8),
              SelectableText(stableId!),
            ],
          ],
        ),
      ),
    );
    if (fallback == null || onBack != null) return page;
    return _FallbackOnSystemBack(fallback: fallback!, child: page);
  }
}

class RouteErrorPage extends StatelessWidget {
  const RouteErrorPage({
    super.key,
    required this.title,
    required this.fallback,
  });

  final String title;
  final String fallback;

  @override
  Widget build(BuildContext context) => _FallbackOnSystemBack(
    fallback: fallback,
    child: Scaffold(
      appBar: AppBar(title: const Text('NoraMusic')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40),
            const SizedBox(height: 16),
            Text(title, key: const ValueKey('route-error')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => routeBack(context, fallback),
              child: const Text('返回'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Wraps a real feature page with the same system-back fallback contract as
/// [RoutePlaceholderPage]: when the route cannot pop, system back goes to
/// [fallback] instead of leaving the app on a blank stack.
class RouteFallbackScope extends StatelessWidget {
  const RouteFallbackScope({
    super.key,
    required this.fallback,
    required this.child,
  });

  final String fallback;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: context.canPop(),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) routeBack(context, fallback);
    },
    child: child,
  );
}

class _FallbackOnSystemBack extends StatelessWidget {
  const _FallbackOnSystemBack({required this.fallback, required this.child});

  final String fallback;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: context.canPop(),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) routeBack(context, fallback);
    },
    child: child,
  );
}

void routeBack(BuildContext context, String fallback) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallback);
  }
}

/// Intercepts actual back attempts without treating a tab switch as leaving.
class RoomRoutePage extends ConsumerStatefulWidget {
  const RoomRoutePage({super.key, required this.stableId});

  final String? stableId;

  @override
  ConsumerState<RoomRoutePage> createState() => _RoomRoutePageState();
}

class _RoomRoutePageState extends ConsumerState<RoomRoutePage> {
  bool _allowPop = false;
  bool _confirming = false;

  Future<void> _confirmLeave() async {
    if (_confirming) return;
    _confirming = true;
    final bool? leave;
    try {
      leave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('离开房间？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('离开'),
            ),
          ],
        ),
      );
    } finally {
      _confirming = false;
    }
    if (!mounted || leave != true) return;
    if (widget.stableId case final id?) {
      ref.read(roomDemoProvider.notifier).leave(id);
    }
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) routeBack(context, '/together');
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _allowPop,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_confirmLeave());
    },
    child: RoomPage(
      roomId: widget.stableId!,
      onLeave: () => unawaited(_confirmLeave()),
    ),
  );
}
