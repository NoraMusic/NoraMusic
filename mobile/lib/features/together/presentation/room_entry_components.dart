import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/together/presentation/room_widgets.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/domain/models/track.dart';

/// 房间入口页背景装饰
class RoomEntryDecoration extends StatelessWidget {
  /// 创建入口页背景装饰；child 叠放在顶部渐变之上。
  const RoomEntryDecoration({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Stack(
      children: [
        // 渐变背景
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 250,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  tokens.colors.accent.withValues(alpha: 0.12),
                  tokens.colors.accent.withValues(alpha: 0.12),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
        ),
        // 内容
        child,
      ],
    );
  }
}

/// 权限选项行
class PermissionRow extends StatelessWidget {
  /// 创建权限选项行；onChanged 为 null 时整行不可交互（如非房主只读）。
  const PermissionRow({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return InkWell(
      onTap: onChanged != null ? () => onChanged!(!value) : null,
      borderRadius: tokens.shape.rSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            // 图标
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: tokens.colors.accent.withValues(alpha: 0.1),
                borderRadius: tokens.shape.rSm,
              ),
              child: Icon(icon, size: 20, color: tokens.colors.accent),
            ),

            const SizedBox(width: 12),

            // 文字
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),

            // 开关
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: tokens.colors.accent,
            ),
          ],
        ),
      ),
    );
  }
}

/// 权限选项卡片
class PermissionCard extends StatelessWidget {
  /// 创建权限卡片；传入的各行选项之间自动插入分隔线。
  const PermissionCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.colors.surfaceVariant.withValues(alpha: 0.5),
        borderRadius: tokens.shape.rMd,
        border: Border.all(color: tokens.colors.hairline),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(height: 24, color: tokens.colors.hairline),
          ],
        ],
      ),
    );
  }
}

/// 邀请码卡片
class InvitationCodeCard extends StatelessWidget {
  /// 创建邀请码卡片；expiry 为 null 时不显示有效期行。
  const InvitationCodeCard({super.key, required this.code, this.expiry});

  final String code;

  /// 邀请码过期时间，仅在服务端返回时展示。
  final DateTime? expiry;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            tokens.colors.accent.withValues(alpha: 0.15),
            tokens.colors.accentSubtle.withValues(alpha: 0.15),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: tokens.shape.rLg,
        border: Border.all(
          color: tokens.colors.accent.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          // 链接图标
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [tokens.colors.accent, tokens.colors.accent],
              ),
            ),
            child: const Icon(Icons.link, size: 28, color: Colors.white),
          ),

          const SizedBox(height: 16),

          // 邀请码
          SelectableText(
            code,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              fontFamily: 'monospace',
              letterSpacing: 2,
              color: tokens.colors.textPrimary,
            ),
          ),

          if (expiry != null) ...[
            const SizedBox(height: 8),
            Text(
              '有效期至 ${_formatExpiry(expiry!)}',
              style: TextStyle(
                fontSize: 12,
                color: tokens.colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 把过期时间格式化为 M/d HH:mm，紧凑展示在邀请码下方。
  String _formatExpiry(DateTime expiry) {
    return '${expiry.month}/${expiry.day} ${expiry.hour.toString().padLeft(2, '0')}:${expiry.minute.toString().padLeft(2, '0')}';
  }
}

/// 设置组标题
class SettingsSectionHeader extends StatelessWidget {
  /// 创建设置组标题。
  const SettingsSectionHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: tokens.colors.textSecondary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// 设置项
class SettingRow extends StatelessWidget {
  /// 创建设置项行；onTap 为 null 时仅作展示。
  const SettingRow({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: tokens.colors.hairline)),
      ),
      child: ListTile(
        title: Text(title),
        subtitle: subtitle != null ? Text(subtitle!) : null,
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}

/// 危险操作卡片
class DangerActionCard extends StatelessWidget {
  /// 创建危险操作卡片（如退出房间），红色警示底 + 全宽操作按钮。
  const DangerActionCard({
    super.key,
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.onPressed,
  });

  final String title;
  final String description;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.colors.danger.withValues(alpha: 0.1),
        borderRadius: tokens.shape.rMd,
        border: Border.all(color: tokens.colors.danger.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(Icons.warning_amber, size: 32, color: tokens.colors.danger),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: tokens.colors.danger,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          NoraPrimaryButton(
            label: buttonLabel,
            icon: Icons.exit_to_app,
            fullWidth: true,
            onPressed: onPressed,
          ),
        ],
      ),
    );
  }
}

/// 队列歌曲卡片（增强版）
///
/// 扁平行式布局，参照原型：仅当前播放项有浅色高亮底，
/// 其余行无卡片边框，减少视觉噪音。
class QueueTrackCard extends ConsumerWidget {
  /// 创建队列歌曲行；onMenu/onTap 为 null 时对应交互不启用。
  const QueueTrackCard({
    super.key,
    required this.track,
    required this.isPlaying,
    required this.onTap,
    this.onMenu,
    this.canOperate = false,
  });

  final QueueTrack track;

  /// 是否为房间当前播放曲目，决定高亮底、音量角标与"播放中"标签。
  final bool isPlaying;
  final VoidCallback? onTap;

  /// 歌曲操作菜单回调（切为当前播放、移除等）。
  final VoidCallback? onMenu;

  /// 当前用户是否有权操作该歌曲（点歌人或房主），无权时隐藏菜单按钮。
  final bool canOperate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    final image = track.catalogTrack == null
        ? null
        : catalogTrackCover(ref, track.catalogTrack!, preferResolved: true);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: isPlaying
          ? BoxDecoration(
              color: tokens.colors.surfaceVariant.withValues(alpha: 0.6),
              borderRadius: tokens.shape.rMd,
            )
          : null,
      child: ListTile(
        leading: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: tokens.shape.rSm,
              child: image != null
                  ? Image(
                      image: image,
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _trackFallback(tokens),
                    )
                  : Image.network(
                      roomArtworkUrl(track.coverUrl ?? ''),
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 44,
                        height: 44,
                        color: tokens.colors.surfaceVariant,
                        child: _trackFallbackIcon(tokens),
                      ),
                    ),
            ),
            if (isPlaying)
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: tokens.shape.rSm,
                  color: Colors.black.withValues(alpha: 0.5),
                ),
                child: const Icon(
                  Icons.volume_up,
                  color: Colors.white,
                  size: 20,
                ),
              ),
          ],
        ),
        title: Text(
          track.title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: isPlaying ? tokens.colors.accent : tokens.colors.textPrimary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${track.artist} · ${track.requestedBy} 点歌',
          style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: isPlaying
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tokens.colors.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '播放中',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.success,
                  ),
                ),
              )
            : canOperate
            ? IconButton(
                icon: Icon(Icons.more_vert, color: tokens.colors.textSecondary),
                tooltip: '歌曲操作',
                onPressed: onMenu,
              )
            : null,
        onTap: onTap,
      ),
    );
  }
}

/// 队列曲目数据模型
class QueueTrack {
  final String title;
  final String artist;
  final String requestedBy;
  final String? coverUrl;
  final Track? catalogTrack;

  /// 创建队列曲目展示数据；requestedBy 为点歌成员昵称。
  const QueueTrack({
    required this.title,
    required this.artist,
    required this.requestedBy,
    this.coverUrl,
    this.catalogTrack,
  });
}

Widget _trackFallback(NoraThemeTokens tokens) => Container(
  width: 44,
  height: 44,
  color: tokens.colors.surfaceVariant,
  child: _trackFallbackIcon(tokens),
);

Widget _trackFallbackIcon(NoraThemeTokens tokens) =>
    Icon(Icons.music_note, color: tokens.colors.textSecondary);

/// 审批请求卡片
class ApprovalRequestCard extends ConsumerWidget {
  /// 创建审批请求卡片；非房主（isOwner 为 false）只展示信息、不出审批按钮。
  const ApprovalRequestCard({
    super.key,
    required this.track,
    required this.requestedBy,
    required this.isOwner,
    required this.onApprove,
    required this.onReject,
  });

  final QueueTrack track;
  final String requestedBy;
  final bool isOwner;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final image = track.catalogTrack == null
        ? null
        : catalogTrackCover(ref, track.catalogTrack!, preferResolved: true);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: tokens.shape.rMd,
        border: Border.all(color: tokens.colors.hairline),
      ),
      child: Row(
        children: [
          // 封面
          ClipRRect(
            borderRadius: tokens.shape.rSm,
            child: image != null
                ? Image(
                    image: image,
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _trackFallback(tokens),
                  )
                : Image.network(
                    roomArtworkUrl(track.coverUrl ?? ''),
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _trackFallback(tokens),
                  ),
          ),

          const SizedBox(width: 12),

          // 信息区域
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  '${track.artist} · $requestedBy 点歌',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),

          // 审批按钮（仅房主可见）
          if (isOwner) ...[
            const SizedBox(width: 8),
            _ApprovalButton(
              icon: Icons.check,
              color: tokens.colors.success,
              tooltip: '同意',
              onPressed: onApprove,
            ),
            const SizedBox(width: 8),
            _ApprovalButton(
              icon: Icons.close,
              color: tokens.colors.danger,
              tooltip: '拒绝',
              onPressed: onReject,
            ),
          ],
        ],
      ),
    );
  }
}

/// 审批卡片内的同意/拒绝小圆钮，仅在房主视角渲染。
class _ApprovalButton extends StatelessWidget {
  const _ApprovalButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 34,
      child: Material(
        color: color,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Tooltip(
            message: tooltip,
            child: Icon(icon, size: 16, color: Colors.white),
          ),
        ),
      ),
    );
  }
}
