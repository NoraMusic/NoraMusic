import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';

/// 房间入口页背景装饰
class RoomEntryDecoration extends StatelessWidget {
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
      borderRadius: BorderRadius.circular(8),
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
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                size: 20,
                color: tokens.colors.accent,
              ),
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
              activeColor: tokens.colors.accent,
            ),
          ],
        ),
      ),
    );
  }
}

/// 权限选项卡片
class PermissionCard extends StatelessWidget {
  const PermissionCard({
    super.key,
    required this.children,
  });

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.colors.surfaceVariant.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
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
  const InvitationCodeCard({
    super.key,
    required this.code,
    this.expiry,
  });

  final String code;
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
        borderRadius: BorderRadius.circular(16),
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
            child: const Icon(
              Icons.link,
              size: 28,
              color: Colors.white,
            ),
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

  String _formatExpiry(DateTime expiry) {
    return '${expiry.month}/${expiry.day} ${expiry.hour.toString().padLeft(2, '0')}:${expiry.minute.toString().padLeft(2, '0')}';
  }
}

/// 设置组标题
class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader({
    super.key,
    required this.title,
  });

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
        border: Border(
          bottom: BorderSide(color: tokens.colors.hairline),
        ),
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
        borderRadius: BorderRadius.circular(12),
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
            style: TextStyle(
              fontSize: 12,
              color: tokens.colors.textSecondary,
            ),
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
class QueueTrackCard extends StatelessWidget {
  const QueueTrackCard({
    super.key,
    required this.track,
    required this.isPlaying,
    required this.onTap,
    this.onMenu,
    this.canOperate = false,
  });

  final QueueTrack track;
  final bool isPlaying;
  final VoidCallback? onTap;
  final VoidCallback? onMenu;
  final bool canOperate;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: isPlaying
          ? BoxDecoration(
              color: tokens.colors.surfaceVariant.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: ListTile(
        leading: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                track.coverUrl ?? '',
                width: 44,
                height: 44,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 44,
                  height: 44,
                  color: tokens.colors.surfaceVariant,
                  child: Icon(Icons.music_note, color: tokens.colors.textSecondary),
                ),
              ),
            ),
            if (isPlaying)
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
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

  const QueueTrack({
    required this.title,
    required this.artist,
    required this.requestedBy,
    this.coverUrl,
  });
}

/// 审批请求卡片
class ApprovalRequestCard extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.colors.hairline),
      ),
      child: Row(
        children: [
          // 封面
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              track.coverUrl ?? '',
              width: 44,
              height: 44,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                width: 44,
                height: 44,
                color: tokens.colors.surfaceVariant,
                child: Icon(Icons.music_note, color: tokens.colors.textSecondary),
              ),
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
                  style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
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
