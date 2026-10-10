import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 迷你播放器：底部导航中央的圆形封面按钮。
///
/// 有播放会话时显示旋转封面与进度环，随会话出现/消失做缩放渐显动画；
/// 无会话时显示音符占位。单击打开全屏播放器，长按切换播放/暂停；
/// 暂停时封面压暗并叠加播放图标提示状态。
class GlobalPlayerBar extends ConsumerStatefulWidget {
  /// 创建迷你播放器;[dimension] 控制圆形封面直径。
  const GlobalPlayerBar({super.key, this.dimension = 46});

  /// 圆形封面直径；导航槽位用比原悬浮球更小的尺寸。
  final double dimension;

  @override
  ConsumerState<GlobalPlayerBar> createState() => _GlobalPlayerBarState();
}

/// [GlobalPlayerBar] 的状态:持有封面旋转控制器,并按播放状态启停。
class _GlobalPlayerBarState extends ConsumerState<GlobalPlayerBar>
    with SingleTickerProviderStateMixin {
  /// 封面无限旋转控制器,播放时启动、暂停或离开时停止。
  late final AnimationController _rotationController;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    );
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  /// 按播放状态同步旋转动画:播放时循环旋转,暂停时停在当前角度。
  void _syncRotation(bool playing) {
    if (playing && !_rotationController.isAnimating) {
      _rotationController.repeat();
    } else if (!playing && _rotationController.isAnimating) {
      _rotationController.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerProvider);
    final hasTrack = state.currentTrack != null || state.catalogTrack != null;

    _syncRotation(state.isPlaying && hasTrack);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(scale: animation, child: child),
      ),
      child: hasTrack
          ? KeyedSubtree(
              key: const ValueKey('orb'),
              child: _buildOrb(context, state),
            )
          : KeyedSubtree(
              key: const ValueKey('orb-empty'),
              child: _buildPlaceholder(context),
            ),
    );
  }

  /// 无播放会话时的占位球:音符图标,单击仍可打开全屏播放器。
  Widget _buildPlaceholder(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final size = widget.dimension;
    return Semantics(
      container: true,
      button: true,
      label: '打开播放器',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push('/player'),
        child: SizedBox.square(
          dimension: size + 10,
          child: Center(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.colors.surfaceVariant.withValues(alpha: 0.6),
                border: Border.all(color: tokens.colors.hairline),
              ),
              child: Icon(
                Icons.music_note_rounded,
                size: size * 0.44,
                color: tokens.colors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 有播放会话时的封面球:旋转封面 + 外层进度环,并按加载/暂停状态叠加提示层。
  /// 单击进入全屏播放器,长按切换播放暂停。
  Widget _buildOrb(BuildContext context, PlayerState state) {
    final track = state.currentTrack;
    final catalogTrack = state.catalogTrack;
    final displayTitle = track?.title ?? catalogTrack?.title;
    final artwork = playerArtwork(
      ref,
      original: catalogTrack,
      resource: state.resourceTrack,
    );
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final mini = tokens.components.miniPlayer;
    final size = widget.dimension;
    final duration = state.duration;
    // 进度环按秒换算;时长未知或为 0 时不显示进度。
    final progress = duration == null || duration.inSeconds <= 0
        ? 0.0
        : (state.progress / duration.inSeconds).clamp(0.0, 1.0).toDouble();

    return Semantics(
      container: true,
      button: true,
      label: '${displayTitle ?? '当前歌曲'}，打开播放器，长按暂停或继续',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push('/player'),
        onLongPress: state.isLoading
            ? null
            : () {
                HapticFeedback.lightImpact();
                ref.read(playerProvider.notifier).togglePlay();
              },
        child: SizedBox.square(
          dimension: size + 10,
          child: Stack(
            alignment: Alignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: tokens.colors.shadow.withValues(alpha: 0.22),
                      blurRadius: mini.orbShadowBlur,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: SizedBox.square(
                  dimension: size,
                  child: RotationTransition(
                    turns: _rotationController,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.65),
                          width: 1.5,
                        ),
                      ),
                      child: ClipOval(
                        child: CoverImage(
                          semanticLabel: displayTitle == null
                              ? '当前歌曲封面'
                              : '$displayTitle 封面',
                          size: size,
                          image: artwork.image,
                          fallbackImage: artwork.fallback,
                          gradientColors: [
                            tokens.colors.accent,
                            tokens.colors.accentPress,
                          ],
                          title: displayTitle ?? '♪',
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: SizedBox.square(
                  dimension: size + 5,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: mini.orbProgressThickness,
                    strokeCap: StrokeCap.round,
                    backgroundColor: tokens.colors.hairline.withValues(
                      alpha: 0.4,
                    ),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      tokens.colors.accent,
                    ),
                  ),
                ),
              ),
              if (state.isLoading)
                IgnorePointer(
                  child: SizedBox.square(
                    dimension: size,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.colors.scrim.withValues(alpha: 0.28),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                  ),
                )
              else if (!state.isPlaying)
                IgnorePointer(
                  child: SizedBox.square(
                    dimension: size,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.colors.scrim.withValues(alpha: 0.32),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Icon(
                          Icons.play_arrow_rounded,
                          size: size * 0.42,
                          color: Colors.white.withValues(alpha: 0.95),
                        ),
                      ),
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
