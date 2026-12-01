import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/presentation/room_pages.dart';
import 'package:noramusic/features/together/presentation/room_ui_components.dart';

/// 通用路由错误页：展示错误标题，并提供返回兜底位置的入口。
class RouteErrorPage extends StatelessWidget {
  /// 创建一个带兜底路径的路由错误页。
  const RouteErrorPage({
    super.key,
    required this.title,
    required this.fallback,
  });

  final String title;
  final String fallback;

  /// 渲染错误提示与返回按钮。
  @override
  Widget build(BuildContext context) => RouteFallbackScope(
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

/// 包裹真实业务页面，为系统返回手势提供稳定的兜底位置约定。
class RouteFallbackScope extends StatelessWidget {
  /// 指定兜底路径 [fallback] 与被包裹的页面 [child]。
  const RouteFallbackScope({
    super.key,
    required this.fallback,
    required this.child,
  });

  final String fallback;
  final Widget child;

  /// 用 PopScope 拦截系统返回：无可弹栈时跳转兜底位置。
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: context.canPop(),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) routeBack(context, fallback);
    },
    child: child,
  );
}

/// 可返回则出栈，否则直接跳转到兜底位置。
void routeBack(BuildContext context, String fallback) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallback);
  }
}

/// 拦截真实的返回动作，避免把切换 tab 误判为离开房间。
/// 返回会退出房间并断开本地 WebSocket，可从最近房间重新加入。
class RoomRoutePage extends ConsumerStatefulWidget {
  /// [stableId] 为房间的稳定 ID，null 时页面退化为普通返回行为。
  const RoomRoutePage({super.key, required this.stableId});

  final String? stableId;

  /// 创建房间路由页 State。
  @override
  ConsumerState<RoomRoutePage> createState() => _RoomRoutePageState();
}

/// 负责深链进入房间时的会话重连、退出确认与不可用状态展示。
class _RoomRoutePageState extends ConsumerState<RoomRoutePage> {
  bool _allowPop = false;
  bool _confirming = false;
  String? _unknownError;

  /// 首帧后按深链携带的房间 ID 尝试恢复会话。
  @override
  void initState() {
    super.initState();
    if (widget.stableId case final id?) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openSession(id));
    }
  }

  /// 校验房间是否在最近房间列表中：已有会话直接复用，已知房间走重连，否则提示不可用。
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

  /// 弹窗确认后退出房间会话并返回「一起听」页；防止重复触发。
  Future<void> _confirmLeave() async {
    if (_confirming) return;
    _confirming = true;
    final bool? leave;
    try {
      leave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => NoraGlassDialog(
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
      await ref.read(roomHubProvider.notifier).exitSession(id);
    }
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) routeBack(context, '/together');
    });
  }

  /// 无会话时展示加载/不可用状态，有会话时挂接房间页并拦截返回。
  @override
  Widget build(BuildContext context) {
    final hub = ref.watch(roomHubProvider);
    final id = widget.stableId;
    final session = id == null ? null : hub.session(id);
    if (session == null) {
      return Scaffold(
        body: NoraPageBackdrop(
          child: ImmersiveGlassAppBar(
            header: NoraGlassToolbar(
              title: '一起听',
              onBack: () => routeBack(context, '/together'),
            ),
            bodyBuilder: (topPadding) => _unknownError == null
                ? RoomLoadingContent(topPadding: topPadding)
                : Padding(
                    padding: EdgeInsets.only(top: topPadding),
                    child: Center(
                      child: Column(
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
            ),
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
