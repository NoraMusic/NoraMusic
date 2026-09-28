import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';

/// 房间入口页背景装饰
class RoomEntryDecoration extends StatelessWidget {
  const RoomEntryDecoration({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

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
                colors: ext.sourceActionGradient
                    .map((c) => c.withValues(alpha: 0.12))
                    .toList(),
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
    final ext = NoraThemeExtension.of(context);

    return InkWell(
      onTap: onChanged != null ? () => onChanged!(!value) : null,
      borderRadius: NoraRadii.small,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            // 图标
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: ext.accent.withValues(alpha: 0.1),
                borderRadius: NoraRadii.small,
              ),
              child: Icon(
                icon,
                size: 20,
                color: ext.accent,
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

            // 开关
            Switch(
              value: value,
              onChanged: onChanged,
              activeColor: ext.accent,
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
    final ext = NoraThemeExtension.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ext.surfaceVariant.withValues(alpha: 0.5),
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(height: 24, color: ext.border),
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
    final ext = NoraThemeExtension.of(context);

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            ext.accent.withValues(alpha: 0.15),
            ext.accentSecondary.withValues(alpha: 0.15),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: NoraRadii.large,
        border: Border.all(
          color: ext.accent.withValues(alpha: 0.3),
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
                colors: ext.sourceActionGradient,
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
              color: ext.textPrimary,
            ),
          ),

          if (expiry != null) ...[
            const SizedBox(height: 8),
            Text(
              '有效期至 ${_formatExpiry(expiry!)}',
              style: TextStyle(
                fontSize: 12,
                color: ext.textSecondary,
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
    final ext = NoraThemeExtension.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: ext.textSecondary,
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
    final ext = NoraThemeExtension.of(context);

    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: ext.border),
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
    final ext = NoraThemeExtension.of(context);

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ext.error.withValues(alpha: 0.1),
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.error.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(Icons.warning_amber, size: 32, color: ext.error),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: ext.error,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: TextStyle(
              fontSize: 12,
              color: ext.textSecondary,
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
    final ext = NoraThemeExtension.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isPlaying
            ? ext.accent.withValues(alpha: 0.1)
            : ext.surface,
        borderRadius: NoraRadii.medium,
        border: Border.all(
          color: isPlaying
              ? ext.accent.withValues(alpha: 0.3)
              : ext.border.withValues(alpha: 0.5),
        ),
      ),
      child: ListTile(
        leading: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: NoraRadii.small,
              child: Image.network(
                track.coverUrl ?? '',
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 48,
                  height: 48,
                  color: ext.surfaceVariant,
                  child: Icon(
                    Icons.music_note,
                    color: ext.textSecondary,
                  ),
                ),
              ),
            ),
            if (isPlaying)
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: NoraRadii.small,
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
            fontSize: 14,
            fontWeight: isPlaying ? FontWeight.w700 : FontWeight.w600,
            color: isPlaying ? ext.accent : ext.textPrimary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${track.artist} · ${track.requestedBy} 点歌',
          style: TextStyle(
            fontSize: 12,
            color: ext.textSecondary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: canOperate
            ? IconButton(
                icon: Icon(Icons.more_vert, color: ext.textSecondary),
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
    final ext = NoraThemeExtension.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ext.surfaceVariant.withValues(alpha: 0.5),
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
      ),
      child: Row(
        children: [
          // 封面
          ClipRRect(
            borderRadius: NoraRadii.small,
            child: Image.network(
              track.coverUrl ?? '',
              width: 56,
              height: 56,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 56,
                height: 56,
                color: ext.surfaceVariant,
                child: Icon(
                  Icons.music_note,
                  color: ext.textSecondary,
                ),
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
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ext.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  track.artist,
                  style: TextStyle(
                    fontSize: 12,
                    color: ext.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.person_outline, size: 14, color: ext.textSecondary),
                    const SizedBox(width: 4),
                    Text(
                      '$requestedBy 点歌',
                      style: TextStyle(
                        fontSize: 11,
                        color: ext.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 审批按钮（仅房主可见）
          if (isOwner) ...[
            const SizedBox(width: 12),
            Column(
              children: [
                // 同意按钮
                _ApprovalButton(
                  icon: Icons.check,
                  color: ext.success,
                  tooltip: '同意',
                  onPressed: onApprove,
                ),
                const SizedBox(height: 8),
                // 拒绝按钮
                _ApprovalButton(
                  icon: Icons.close,
                  color: ext.error,
                  tooltip: '拒绝',
                  onPressed: onReject,
                ),
              ],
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
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: IconButton(
        icon: Icon(icon, size: 20),
        color: color,
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}
