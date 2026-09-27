import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/account/presentation/account_state.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_session.dart';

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
  'NOT_FOUND' => '房间不存在',
  'VERSION_CONFLICT' => '房间状态已更新，请重试',
  'ROOM_QUEUE_FULL' => '共享队列已满(500 首)',
  'ROOM_CHAT_RATE_LIMITED' => '发言太快了，稍后再试',
  'ROOM_CHAT_FULL' => '房间聊天记录已满',
  'REQUEST_ALREADY_REVIEWED' => '该点歌申请已被处理',
  'AUTH_EXPIRED' => '登录已过期，请重新登录',
  'INVALID_ROOM_ID' => '房间 ID 格式不正确',
  'BUSY' => '正在处理上一个请求',
  'CONNECT_FAILED' => '无法连接房间服务',
  _ => code == null ? '操作失败' : '操作失败($code)',
};

class TogetherPage extends ConsumerStatefulWidget {
  const TogetherPage({super.key});

  @override
  ConsumerState<TogetherPage> createState() => _TogetherPageState();
}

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
    final loggedIn = ref.watch(
      accountSessionProvider.select((session) => session.loggedIn),
    );
    final ext = NoraThemeExtension.of(context);

    return Scaffold(
      key: const ValueKey('route-together'),
      body: NoraPageBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
            children: [
              // Header
              FadeTransition(
                opacity: _headerAnimation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.2),
                    end: Offset.zero,
                  ).animate(_headerAnimation),
                  child: _buildHeader(ext),
                ),
              ),
              const SizedBox(height: 20),

              // Hero Panel
              AnimatedListItem(
                index: 0,
                child: _buildHeroPanel(context, ext),
              ),

              // Login Notice
              if (!loggedIn) ...[
                const SizedBox(height: 16),
                AnimatedListItem(
                  index: 1,
                  child: _buildLoginNotice(context, ext),
                ),
              ],

              const SizedBox(height: 28),

              // Recent Rooms
              AnimatedListItem(
                index: 2,
                child: _buildRecentRooms(context, ext, hub),
              ),

              const SizedBox(height: 28),

              // Features
              AnimatedListItem(
                index: 3,
                child: _buildFeatures(ext),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(NoraThemeExtension ext) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '一起听',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: ext.textPrimary,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [ext.accent, ext.accentSecondary],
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
          style: TextStyle(
            fontSize: 14,
            color: ext.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildHeroPanel(BuildContext context, NoraThemeExtension ext) {
    return GlassCard(
      intensity: GlassIntensity.medium,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Icon
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [ext.accent, ext.accentSecondary],
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: ext.accent.withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Icon(
                Icons.people,
                size: 40,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 20),

            // Buttons
            Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    icon: Icons.add,
                    label: '创建房间',
                    primary: true,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      context.push('/together/create');
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionButton(
                    icon: Icons.login,
                    label: '加入房间',
                    primary: false,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      context.push('/together/join');
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginNotice(BuildContext context, NoraThemeExtension ext) {
    return GlassCard(
      intensity: GlassIntensity.light,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.info_outline,
              size: 20,
              color: ext.accent,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '登录后可创建和加入房间',
                style: TextStyle(
                  fontSize: 13,
                  color: ext.textSecondary,
                ),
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
                      colors: [ext.accent, ext.accentSecondary],
                    ).createShader(const Rect.fromLTWH(0, 0, 100, 20)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentRooms(
    BuildContext context,
    NoraThemeExtension ext,
    dynamic hub,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                colors: [ext.accent, ext.accentSecondary],
              ).createShader(bounds),
              child: Icon(
                Icons.history,
                size: 20,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '最近房间',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: ext.textPrimary,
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
                style: TextStyle(
                  fontSize: 13,
                  color: ext.textSecondary,
                ),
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
                      color: ext.textSecondary.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '暂无最近房间',
                      style: TextStyle(
                        fontSize: 14,
                        color: ext.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '创建或加入房间后会显示在这里',
                      style: TextStyle(
                        fontSize: 12,
                        color: ext.textSecondary.withValues(alpha: 0.6),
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

  Widget _buildFeatures(NoraThemeExtension ext) {
    return GlassCard(
      intensity: GlassIntensity.light,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text(
              '功能说明',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ext.textPrimary,
              ),
            ),
          ),
          _FeatureItem(
            icon: Icons.sync,
            title: '实时同步',
            description: '房主播放时，所有成员同步听歌',
          ),
          _FeatureItem(
            icon: Icons.queue_music,
            title: '共享队列',
            description: '成员可以向房间添加歌曲',
          ),
          _FeatureItem(
            icon: Icons.chat,
            title: '房间聊天',
            description: '和朋友边听边聊',
          ),
        ],
      ),
    );
  }

  void _enterRoom(BuildContext context, String roomId) {
    if (ref.read(roomHubProvider).session(roomId) == null) {
      unawaited(ref.read(roomHubProvider.notifier).rejoinRecent(roomId));
    }
    context.push('/together/room/$roomId');
  }
}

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
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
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
                ? LinearGradient(
                    colors: [ext.accent, ext.accentSecondary],
                  )
                : null,
            color: widget.primary
                ? null
                : isDark
                    ? ext.surfaceVariant.withValues(alpha: 0.8)
                    : ext.surfaceVariant.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            border: !widget.primary && isDark
                ? Border.all(
                    color: ext.border.withValues(alpha: 0.3),
                    width: 1,
                  )
                : null,
            boxShadow: widget.primary
                ? [
                    BoxShadow(
                      color: ext.accent.withValues(alpha: 0.3),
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
                color: widget.primary ? Colors.white : ext.textPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: widget.primary ? Colors.white : ext.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
    final ext = NoraThemeExtension.of(context);

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: ext.surfaceVariant.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [ext.accent, ext.accentSecondary],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.headset,
                size: 24,
                color: Colors.white,
              ),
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
                      color: ext.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    roomId,
                    style: TextStyle(
                      fontSize: 12,
                      color: ext.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: ext.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  const _FeatureItem({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: ext.surfaceVariant.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              size: 18,
              color: ext.textPrimary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ext.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    color: ext.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
