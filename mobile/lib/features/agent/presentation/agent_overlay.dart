import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/features/agent/application/agent_settings.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent Overlay Host - 全局悬浮按钮
///
/// 悬浮按钮默认在左下角、迷你播放器上方 16dp，可自由拖动，
/// 松手后自动吸附到最近的左右边缘。
/// 点击后跳转到 /agent 路由（全屏页面）
class AgentOverlayHost extends ConsumerStatefulWidget {
  const AgentOverlayHost({
    super.key,
    required this.router,
    required this.child,
  });

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<AgentOverlayHost> createState() => _AgentOverlayHostState();
}

class _AgentOverlayHostState extends ConsumerState<AgentOverlayHost> {
  static const _ballSize = 52.0;
  static const _edgeMargin = 16.0;

  /// 底部预留：迷你播放器高度 72dp + 间距 16dp
  static const _bottomReserve = 72.0 + 16.0;

  /// 悬浮球左上角坐标；null 时使用默认位置（左下角）
  Offset? _offset;
  bool _dragging = false;
  bool _agentPageVisible = false;

  @override
  void initState() {
    super.initState();
    _agentPageVisible = _readOnAgentPage();
    widget.router.routerDelegate.addListener(_scheduleRouteCheck);
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_scheduleRouteCheck);
    super.dispose();
  }

  bool _readOnAgentPage() {
    final config = widget.router.routerDelegate.currentConfiguration;
    if (config.isEmpty) return false;
    // RouteMatchList.uri 只反映声明式路由，不包含 push 上来的页面；
    // 必须沿 matches 走到最顶层的 match，读它的 matchedLocation
    RouteMatchBase? top = config.last;
    while (top is ShellRouteMatch) {
      top = top.matches.isEmpty ? null : top.matches.last;
    }
    return top?.matchedLocation.startsWith('/agent') ?? false;
  }

  /// 路由变化通知到达时 currentConfiguration 可能尚未更新，
  /// 延迟到本帧结束后再读取，避免拿到过期路由
  void _scheduleRouteCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final onAgent = _readOnAgentPage();
      if (onAgent != _agentPageVisible) {
        setState(() => _agentPageVisible = onAgent);
      }
    });
  }

  Offset _defaultOffset(Size size, EdgeInsets padding) {
    return Offset(
      _edgeMargin,
      size.height - padding.bottom - _bottomReserve - _ballSize,
    );
  }

  Offset _clamp(Offset offset, Size size, EdgeInsets padding) {
    return Offset(
      offset.dx.clamp(8.0, size.width - _ballSize - 8.0),
      offset.dy.clamp(
        padding.top + 8.0,
        size.height - padding.bottom - _ballSize - 8.0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(agentSettingsProvider);
    final padding = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);

    final offset = _clamp(
      _offset ?? _defaultOffset(size, padding),
      size,
      padding,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        // Positioned 必须是 Stack 的直接子节点，否则命中区域与视觉位置错位
        AnimatedPositioned(
          // 拖动时零时长动画等价直接跟手，松手后 250ms 动画吸附到边缘
          duration:
              _dragging ? Duration.zero : const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          left: offset.dx,
          top: offset.dy,
          // Agent 全屏页内隐藏，避免遮挡吸底输入栏
          child: _agentPageVisible
              ? const SizedBox.shrink()
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (!settings.ready) {
                      widget.router.push('/settings/agent');
                    } else {
                      widget.router.push('/agent');
                    }
                  },
                  onPanStart: (_) {
                    setState(() => _dragging = true);
                  },
                  onPanUpdate: (details) {
                    // 必须以状态字段 _offset 为基准累加：连续手势事件到达时
                    // build 可能尚未执行，闭包里的 offset 是过期值
                    final base = _offset ?? offset;
                    setState(() {
                      _offset = _clamp(base + details.delta, size, padding);
                    });
                  },
                  onPanEnd: (_) {
                    // 吸附到最近的左右边缘
                    final current = _offset ?? offset;
                    final snapLeft =
                        current.dx + _ballSize / 2 < size.width / 2;
                    setState(() {
                      _dragging = false;
                      _offset = Offset(
                        snapLeft
                            ? _edgeMargin
                            : size.width - _ballSize - _edgeMargin,
                        current.dy,
                      );
                    });
                  },
                  onPanCancel: () => setState(() => _dragging = false),
                  child: _AgentBall(configured: settings.ready),
                ),
        ),
      ],
    );
  }
}

/// Agent 悬浮球 - 纯视觉组件，圆形 + sparkle 图标
class _AgentBall extends StatelessWidget {
  const _AgentBall({required this.configured});

  final bool configured;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);

    return Semantics(
      button: true,
      label: configured ? '打开 Nora Agent' : '配置 Nora Agent',
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tokens.colors.accent,
          boxShadow: [
            BoxShadow(
              color: tokens.colors.shadow.withValues(alpha: 0.2),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Icon(
          configured ? Icons.auto_awesome : Icons.settings_outlined,
          color: Colors.white,
          size: 24,
        ),
      ),
    );
  }
}
