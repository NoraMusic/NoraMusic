import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/features/together/application/room_hub_providers.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/presentation/room_widgets.dart';

/// 服务端错误码 → 可展示文案。
String roomErrorText(String? code) => switch (code) {
  'NOT_LOGGED_IN' => '请先登录云账号',
  'NOT_CONNECTED' => '房间连接尚未就绪，请稍候',
  'SESSION_CLOSED' => '房间连接已关闭',
  'OPERATION_TIMEOUT' => '操作超时，请重试',
  'ROOM_ACCESS_DENIED' => '房间口令错误或已被拒绝',
  'ROOM_CLOSED' => '房间已解散或关闭',
  'ROOM_FULL' => '房间人数已满',
  'ROOM_FORBIDDEN' => '没有该房间权限',
  'ROOM_MEMBER_NOT_FOUND' => '该成员已离开房间',
  'NOT_FOUND' => '房间不存在',
  'VERSION_CONFLICT' => '房间状态已更新，请重试',
  'ROOM_QUEUE_FULL' => '共享队列已满(500 首)',
  'ROOM_CHAT_RATE_LIMITED' => '发言太快了，稍后再试',
  'ROOM_CHAT_FULL' => '房间聊天记录已满',
  'REQUEST_ALREADY_REVIEWED' => '该点歌申请已被处理',
  'AUTH_EXPIRED' => '登录已过期，请重新登录',
  'INVALID_ROOM_ID' => '房间 ID 格式不正确',
  'BUSY' => '正在处理上一个请求',
  'INVALID_ROOM' => '请输入房间名称，口令需为 6 至 64 位字母、数字、下划线或短横线',
  'CLOUD_NOT_CONFIGURED' => '请先配置云服务器',
  'INVALID_TRACK_SNAPSHOT' => '这首歌曲不能加入共享队列',
  'LOCAL_OPERATION_FAILED' => '本地保存失败，请重试',
  'CONNECT_FAILED' => '无法连接房间服务',
  _ => code == null ? '操作失败' : '操作失败($code)',
};

/// 一起听入口页：提供创建/加入房间入口，并展示最近房间列表。
class TogetherPage extends ConsumerStatefulWidget {
  /// 创建一起听入口页。
  const TogetherPage({super.key});

  @override
  ConsumerState<TogetherPage> createState() => _TogetherPageState();
}

/// 入口页状态：持有页头入场动画并组装各区块。
class _TogetherPageState extends ConsumerState<TogetherPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _headerController;
  late Animation<double> _headerAnimation;

  @override
  void initState() {
    super.initState();
    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _headerAnimation = CurvedAnimation(
      parent: _headerController,
      curve: Curves.easeOutCubic,
    );
    _headerController.forward();
  }

  @override
  void dispose() {
    _headerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hub = ref.watch(roomHubProvider);
    final loggedIn = ref.watch(roomCloudStateProvider).value?.loggedIn ?? false;
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return RoomAppearance(
      child: Scaffold(
        key: const ValueKey('route-together'),
        body: NoraPageBackdrop(
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              children: [
                // 页头
                FadeTransition(
                  opacity: _headerAnimation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.2),
                      end: Offset.zero,
                    ).animate(_headerAnimation),
                    child: _buildHeader(context, tokens),
                  ),
                ),
                const SizedBox(height: 20),

                // 主操作面板
                AnimatedListItem(
                  index: 0,
                  child: _buildHeroPanel(context, tokens),
                ),

                // 未登录提示
                if (!loggedIn) ...[
                  const SizedBox(height: 16),
                  AnimatedListItem(
                    index: 1,
                    child: _buildLoginNotice(context, tokens),
                  ),
                ],

                const SizedBox(height: 28),

                // 最近房间
                AnimatedListItem(
                  index: 2,
                  child: _buildRecentRooms(context, tokens, hub),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 页头：返回入口、标题与 Beta 标识。
  Widget _buildHeader(BuildContext context, NoraThemeTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // 一起听已从底部导航改为推入式页面，头部提供返回入口
            Semantics(
              button: true,
              label: '返回',
              child: GestureDetector(
                onTap: () =>
                    context.canPop() ? context.pop() : context.go('/profile'),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: tokens.colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tokens.colors.hairline),
                  ),
                  child: Icon(
                    Icons.arrow_back_ios_new,
                    size: 16,
                    color: tokens.colors.textPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '一起听',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [tokens.colors.accent, tokens.colors.accentSubtle],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Beta',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '和朋友实时同步听歌',
          style: TextStyle(fontSize: 14, color: tokens.colors.textSecondary),
        ),
      ],
    );
  }

  /// 主操作面板：创建房间与加入房间的入口按钮。
  Widget _buildHeroPanel(BuildContext context, NoraThemeTokens tokens) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.headphones_rounded,
                size: 24,
                color: tokens.colors.accentSubtle,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '此刻，一起听',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: tokens.colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _ActionButton(
                  icon: Icons.add,
                  primary: true,
                  label: '创建房间',
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    context.push('/together/create');
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.login, size: 18),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: tokens.colors.textPrimary,
                    side: BorderSide(color: tokens.colors.accent.withValues(alpha: .5)),
                    shape: RoundedRectangleBorder(
                      borderRadius: tokens.shape.rMd,
                    ),
                  ),
                  label: const Text('加入房间'),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    context.push('/together/join');
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 未登录时展示的登录引导卡片。
  Widget _buildLoginNotice(BuildContext context, NoraThemeTokens tokens) {
    return GlassCard(
      intensity: GlassIntensity.light,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 20, color: tokens.colors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '登录后可创建和加入房间',
                style: TextStyle(fontSize: 13, color: tokens.colors.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                context.push('/account');
              },
              child: Text(
                '去登录',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  foreground: Paint()
                    ..shader = LinearGradient(
                      colors: [tokens.colors.accent, tokens.colors.accentSubtle],
                    ).createShader(const Rect.fromLTWH(0, 0, 100, 20)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 最近房间区块：最多展示 3 个房间卡片，空列表时显示占位。
  Widget _buildRecentRooms(
    BuildContext context,
    NoraThemeTokens tokens,
    RoomHubState hub,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ShaderMask(
              shaderCallback: (bounds) =>
                  LinearGradient(colors: [tokens.colors.accent, tokens.colors.accentSubtle])
                      .createShader(bounds),
              child: Icon(Icons.history, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 8),
            Text(
              '最近房间',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.colors.textPrimary,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                context.push('/together/recent');
              },
              child: Text(
                '历史 ›',
                style: TextStyle(fontSize: 13, color: tokens.colors.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (hub.recentRefs.isEmpty)
          GlassCard(
            intensity: GlassIntensity.light,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 48,
                      color: tokens.colors.textSecondary.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '暂无最近房间',
                      style: TextStyle(fontSize: 14, color: tokens.colors.textSecondary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '创建或加入房间后会显示在这里',
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.colors.textSecondary.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Column(
            children: hub.recentRefs.take(3).map((entry) {
              return _RoomCard(
                key: ValueKey('room-${entry.roomId}'),
                roomId: entry.roomId,
                roomName: entry.name,
                onTap: () => _enterRoom(context, entry.roomId),
              );
            }).toList(),
          ),
      ],
    );
  }

  /// 推入指定房间的详情页。
  void _enterRoom(BuildContext context, String roomId) {
    context.push('/together/room/$roomId');
  }
}

/// 带按压缩放动画的图标文字按钮，用于创建/加入房间入口。
class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

/// _ActionButton 的状态：驱动按下缩小、松开回弹的动画。
class _ActionButtonState extends State<_ActionButton>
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
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.96,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            gradient: widget.primary
                ? LinearGradient(colors: [tokens.colors.accent, tokens.colors.accentSubtle])
                : null,
            color: widget.primary
                ? null
                : isDark
                ? tokens.colors.surfaceVariant.withValues(alpha: 0.8)
                : tokens.colors.surfaceVariant.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            border: !widget.primary && isDark
                ? Border.all(color: tokens.colors.hairline.withValues(alpha: 0.3), width: 1)
                : null,
            boxShadow: widget.primary
                ? [
                    BoxShadow(
                      color: tokens.colors.accent.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                widget.icon,
                size: 18,
                color: widget.primary ? Colors.white : tokens.colors.textPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: widget.primary ? Colors.white : tokens.colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 最近房间列表项卡片：展示房间名与 ID，点击进入房间。
class _RoomCard extends StatelessWidget {
  const _RoomCard({
    super.key,
    required this.roomId,
    required this.roomName,
    required this.onTap,
  });

  final String roomId;
  final String roomName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: tokens.colors.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [tokens.colors.accent, tokens.colors.accentSubtle],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.headset, size: 24, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    roomName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    roomId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, size: 16, color: tokens.colors.textSecondary),
          ],
        ),
      ),
    );
  }
}
