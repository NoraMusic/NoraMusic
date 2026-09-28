import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/presentation/room_pages.dart';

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
/// 返回只断开本地 WebSocket（服务端成员关系保留），可从最近房间重进。
class RoomRoutePage extends ConsumerStatefulWidget {
  const RoomRoutePage({super.key, required this.stableId});

  final String? stableId;

  @override
  ConsumerState<RoomRoutePage> createState() => _RoomRoutePageState();
}

class _RoomRoutePageState extends ConsumerState<RoomRoutePage> {
  bool _allowPop = false;
  bool _confirming = false;
  String? _unknownError;

  @override
  void initState() {
    super.initState();
    if (widget.stableId case final id?) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openSession(id));
    }
  }

  Future<void> _openSession(String id) async {
    final hub = ref.read(roomHubProvider.notifier);
    // 等待最近房间本地记录加载完成，避免冷启动深链误判 NOT_MEMBER。
    await hub.recentsReady;
    if (!mounted) return;
    final hubState = ref.read(roomHubProvider);
    if (hubState.session(id) != null) return;
    final known = hubState.recentRefs.any((ref) => ref.roomId == id);
    if (!known) {
      setState(() => _unknownError = 'NOT_MEMBER');
      return;
    }
    final error = await hub.rejoinRecent(id);
    if (!mounted) return;
    if (error != null) setState(() => _unknownError = error);
  }

  Future<void> _confirmLeave() async {
    if (_confirming) return;
    _confirming = true;
    final bool? leave;
    try {
      leave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('退出房间页面？'),
          content: const Text('将断开房间实时连接，可随时从最近房间重新进入。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('退出'),
            ),
          ],
        ),
      );
    } finally {
      _confirming = false;
    }
    if (!mounted || leave != true) return;
    if (widget.stableId case final id?) {
      ref.read(roomHubProvider.notifier).closeSession(id);
    }
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) routeBack(context, '/together');
    });
  }

  @override
  Widget build(BuildContext context) {
    final hub = ref.watch(roomHubProvider);
    final id = widget.stableId;
    final session = id == null ? null : hub.session(id);
    if (session == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('一起听'),
          leading: IconButton(
            tooltip: '返回',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => routeBack(context, '/together'),
          ),
        ),
        body: Center(
          child: _unknownError == null
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('房间不可用：请先登录或重新加入'),
                    TextButton(
                      onPressed: () => context.push('/together/join'),
                      child: const Text('加入房间'),
                    ),
                  ],
                ),
        ),
      );
    }
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_confirmLeave());
      },
      child: RoomPage(roomId: id!, onBack: _confirmLeave),
    );
  }
}
