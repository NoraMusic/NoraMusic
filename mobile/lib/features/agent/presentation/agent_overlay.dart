import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_animations.dart';
import 'package:noramusic/features/agent/application/agent_settings.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 悬浮层宿主 - 全局悬浮按钮
///
/// 仅当设置中的「Agent 助手」开关打开时显示。
/// 悬浮按钮默认在左下角、迷你播放器上方 16dp，可自由拖动，
/// 松手后自动吸附到最近的左右边缘。
/// 点击后跳转到 /agent 路由（全屏页面）
class AgentOverlayHost extends ConsumerStatefulWidget {
  /// 创建全局悬浮按钮宿主，[router] 用于监听路由并跳转助手页，[child] 为被包裹的应用主体。
  const AgentOverlayHost({
    super.key,
    required this.router,
    required this.child,
  });

  /// 用于感知当前路由（在助手全屏页时隐藏悬浮球）并跳转到 /agent 的路由器。
  final GoRouter router;
  /// 被宿主包裹的原始页面子树。
  final Widget child;

  /// 创建悬浮按钮宿主的状态。
  @override
  ConsumerState<AgentOverlayHost> createState() => _AgentOverlayHostState();
}

/// 悬浮按钮宿主状态：管理悬浮球位置、拖动跟随与边缘吸附，并根据设置开关和当前路由控制显隐。
class _AgentOverlayHostState extends ConsumerState<AgentOverlayHost> {
  static const _ballSize = 52.0;
  static const _edgeMargin = 16.0;

  /// 底部预留：迷你播放器高度 72dp + 间距 16dp
  static const _bottomReserve = 72.0 + 16.0;

  /// 悬浮球左上角坐标；null 时使用默认位置（左下角）
  Offset? _offset;
  bool _dragging = false;
  bool _pressed = false;
  bool _agentPageVisible = false;

  /// 注册路由器监听，用于在进出 Agent 全屏页时切换悬浮球显隐。
  @override
  void initState() {
    super.initState();
    _agentPageVisible = _readOnAgentPage();
    widget.router.routerDelegate.addListener(_scheduleRouteCheck);
  }

  /// 移除路由器监听，避免状态销毁后仍被回调。
  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_scheduleRouteCheck);
    super.dispose();
  }

  /// 沿路由匹配树取最顶层 match 的位置，判断当前是否停留在 Agent 全屏页。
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

  /// 未拖动过时悬浮球的默认位置：左下角、迷你播放器上方。
  Offset _defaultOffset(Size size, EdgeInsets padding) {
    return Offset(
      _edgeMargin,
      size.height - padding.bottom - _bottomReserve - _ballSize,
    );
  }

  /// 把悬浮球坐标限制在屏幕安全区内，防止拖出边界。
  Offset _clamp(Offset offset, Size size, EdgeInsets padding) {
    return Offset(
      offset.dx.clamp(8.0, size.width - _ballSize - 8.0),
      offset.dy.clamp(
        padding.top + 8.0,
        size.height - padding.bottom - _ballSize - 8.0,
      ),
    );
  }

  /// 在应用主体之上叠加可拖动的悬浮球，并根据设置开关与当前路由控制其显隐与吸附动画。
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

    // 「Agent 助手」开关关闭或处于 Agent 全屏页时隐藏悬浮球
    final ballVisible = settings.settings.enabled && !_agentPageVisible;

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        // Positioned 必须是 Stack 的直接子节点，否则命中区域与视觉位置错位
        AnimatedPositioned(
          // 拖动时零时长动画等价直接跟手，松手后采用交互物理弹簧吸附到边缘
          duration: _dragging
              ? Duration.zero
              : MotionDurations.resolve(context, MotionDurations.pageEnter),
          curve: MotionSpring.interactiveCurve,
          left: offset.dx,
          top: offset.dy,
          // 开关切换时淡入缩放，而不是硬切
          child: ExcludeSemantics(
            excluding: !ballVisible,
            child: IgnorePointer(
              ignoring: !ballVisible,
              child: AnimatedOpacity(
                opacity: ballVisible ? 1.0 : 0.0,
                duration: MotionDurations.resolve(
                  context,
                  MotionDurations.contentFade,
                ),
                child: AnimatedScale(
                  scale: ballVisible ? 1.0 : 0.5,
                  duration: MotionDurations.resolve(
                    context,
                    MotionDurations.contentFade,
                  ),
                  curve: MotionCurves.modalEnter,
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (_) {
                      if (!_pressed) setState(() => _pressed = true);
                    },
                    onPointerUp: (_) {
                      if (_pressed) setState(() => _pressed = false);
                    },
                    onPointerCancel: (_) {
                      if (_pressed) setState(() => _pressed = false);
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (!settings.ready) {
                          widget.router.push('/settings/agent');
                        } else {
                          widget.router.push('/agent');
                        }
                      },
                      onPanStart: (_) {
                        setState(() {
                          _dragging = true;
                          _pressed = false;
                        });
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
                      child: _AgentBall(
                        configured: settings.ready,
                        dragging: _dragging,
                        pressed: _pressed,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Agent 悬浮球 - 渐变球体 + 玻璃高光 + 环境辉光。
///
/// 未配置时右上角显示待配置提示点，点击仍进入配置页；
/// [dragging] 时球体放大、辉光增强，给拖动明确的视觉反馈。
class _AgentBall extends StatelessWidget {
  /// 创建悬浮球，[configured] 表示模型是否已配置完成，[dragging] 表示是否正在拖动。
  const _AgentBall({
    required this.configured,
    required this.dragging,
    this.pressed = false,
  });

  /// 是否已完成 Agent 配置；未配置时显示待配置提示点。
  final bool configured;
  /// 是否处于拖动中；拖动时球体放大、辉光增强。
  final bool dragging;
  /// 是否处于按压态；提供轻柔弹性缩放反馈。
  final bool pressed;

  /// 渲染渐变球体、玻璃高光与无障碍标签。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final accent = tokens.colors.accent;

    return Semantics(
      button: true,
      label: configured ? '打开 Nora Agent' : '配置 Nora Agent',
      child: AnimatedScale(
        scale: dragging ? 1.10 : (pressed ? 0.93 : 1.0),
        duration: MotionDurations.resolve(context, MotionDurations.micro),
        curve: MotionSpring.interactiveCurve,
        child: AnimatedContainer(
          duration: NoraAnimations.standard,
          curve: NoraAnimations.easeOut,
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(accent, Colors.white, 0.15)!,
                Color.lerp(accent, Colors.black, 0.12)!,
              ],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: dragging ? 0.55 : 0.35),
                blurRadius: dragging ? 26 : 16,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: tokens.colors.shadow.withValues(alpha: 0.18),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Stack(
            children: [
              // 顶部玻璃高光，营造球面立体感
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.center,
                      colors: [
                        Colors.white.withValues(alpha: 0.35),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              const Center(
                child: Icon(Icons.auto_awesome, color: Colors.white, size: 24),
              ),
              if (!configured)
                Positioned(
                  right: 1,
                  top: 1,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.colors.warning,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
