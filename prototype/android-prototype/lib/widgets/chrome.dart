import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/router.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import 'app_svg.dart';
import 'common.dart';
import 'cover.dart';
import 'icons.dart';

// 底部导航:玻璃,h66,圆角 22,激活 tab 图标上浮放大 + 14×3 渐变指示
class BottomNav extends StatelessWidget {
  const BottomNav({super.key});

  static const _tabs = [
    ('discover', AppIconPaths.discover, '发现'),
    ('library', AppIconPaths.library, '音乐库'),
    ('together', AppIconPaths.together, '一起听'),
    ('profile', AppIconPaths.profile, '我的'),
  ];

  @override
  Widget build(BuildContext context) {
    final active = router.activeTab;
    return Glass(
      radius: kRadiusL,
      shadow: C.shadow,
      child: SizedBox(
        height: 66,
        child: Row(
          children: [
            for (final (id, icon, label) in _tabs)
              Expanded(
                child: _Tab(
                  id: id,
                  icon: icon,
                  label: label,
                  active: active == id,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  final String id;
  final String icon;
  final String label;
  final bool active;
  const _Tab({
    required this.id,
    required this.icon,
    required this.label,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? C.accent : C.text2;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => router.goTab(id),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: kEaseSpring,
            transform: Matrix4.translationValues(0, active ? -2 : 0, 0)
              ..scale(active ? 1.08 : 1.0),
            child: AppSvg(icon, size: 21, color: color),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: ts(10, w: FontWeight.w600, color: color),
          ),
          const SizedBox(height: 3),
          AnimatedScale(
            scale: active ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            curve: kEaseSpring,
            child: Container(
              width: 14,
              height: 3,
              decoration: BoxDecoration(
                gradient: C.accentGrad,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// 迷你播放条:封面 + 标题/歌手 + 频谱 + 播放键 + 顶部 2px shimmer 进度
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key});

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() => setState(() {});

  @override
  void dispose() {
    appState.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = appState.currentSong;
    return Glass(
      radius: 18,
      shadow: C.shadow,
      child: Pressable(
        onTap: () => go('player'),
        child: SizedBox(
          height: 62,
          child: Stack(
            children: [
              Positioned(top: 0, left: 0, right: 0, child: _MiniProgress()),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    CoverArt(
                      song: s,
                      size: 44,
                      fontSize: 16,
                      title: s == null ? '♪' : null,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s?.title ?? '暂无播放',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(14, w: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s?.artist ?? '点击任意歌曲开始播放',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(11, color: C.text2),
                          ),
                        ],
                      ),
                    ),
                    SpectrumBars(playing: appState.playing, color: C.accent),
                    const SizedBox(width: 11),
                    GestureDetector(
                      onTap: appState.togglePlay,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          gradient: C.accentGrad,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: C.accent.withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: AppSvg(
                          '<path d="${appState.playing ? AppIconPaths.pause : AppIconPaths.play}"/>',
                          size: 18,
                          color: Colors.white,
                          filled: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniProgress extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = appState.currentSong;
    final frac = s == null
        ? 0.0
        : (appState.progress / s.duration).clamp(0.0, 1.0);
    return SizedBox(
      height: 2,
      child: Stack(
        children: [
          Container(color: const Color(0x2E808CA0)),
          FractionallySizedBox(
            widthFactor: frac,
            child: Container(
              decoration: BoxDecoration(gradient: C.accentGrad),
              child: const _Shimmer(),
            ),
          ),
        ],
      ),
    );
  }
}

// 进度条微光(shimmer 2.2s linear infinite)
class _Shimmer extends StatefulWidget {
  const _Shimmer();

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedBuilder(
        animation: _ctl,
        builder: (context, _) => FractionalTranslation(
          translation: Offset(_ctl.value * 2 - 1, 0),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.transparent,
                  Color(0x8CFFFFFF),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// AI 悬浮球:48px 渐变,可拖拽,松手弹簧吸附最近边缘(内缩 10px)
class AiFab extends StatefulWidget {
  const AiFab({super.key});

  @override
  State<AiFab> createState() => _AiFabState();
}

class _AiFabState extends State<AiFab> {
  Offset? _pos; // 目标位置(相对父容器)
  Offset? _dragPos;
  bool _dragging = false;
  bool _moved = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) {
        final w = cons.maxWidth, h = cons.maxHeight;
        final target = _dragging
            ? (_dragPos ?? _pos ?? Offset(w - 14 - 48, h - 172 - 48))
            : (_pos ??= Offset(w - 14 - 48, h - 172 - 48));
        final ball = Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            gradient: C.accentGrad,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF22D3EE)
                    .withValues(alpha: _dragging ? 0.55 : 0.4),
                blurRadius: _dragging ? 30 : 22,
                offset: Offset(0, _dragging ? 12 : 8),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: const AppSvg(
            AppIconPaths.sparkles,
            size: 22,
            color: Colors.white,
          ),
        );
        return Stack(
          children: [
            AnimatedPositioned(
              duration: _dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 450),
              curve: kEaseSpring,
              left: target.dx,
              top: target.dy,
              child: GestureDetector(
                onPanStart: (_) {
                  _dragging = true;
                  _moved = false;
                  _dragPos = target;
                  setState(() {});
                },
                onPanUpdate: (d) {
                  _moved = true;
                  setState(() {
                    final cur = _dragPos ?? target;
                    _dragPos = Offset(
                      (cur.dx + d.delta.dx).clamp(0.0, w - 48),
                      (cur.dy + d.delta.dy).clamp(0.0, h - 48),
                    );
                  });
                },
                onPanEnd: (_) {
                  final end = _dragPos ?? target;
                  _dragging = false;
                  _dragPos = null;
                  setState(() {
                    _pos = Offset(
                      end.dx + 24 < w / 2 ? 10.0 : w - 48 - 10,
                      end.dy,
                    );
                  });
                },
                onTap: () {
                  if (!_moved) go('assistant');
                },
                child: ball,
              ),
            ),
          ],
        );
      },
    );
  }
}
