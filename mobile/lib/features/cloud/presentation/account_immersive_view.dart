import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/data/cloud/sync_service.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/features/profile/application/user_avatar_image.dart';
import 'package:noramusic/features/profile/application/user_avatar_provider.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_widget.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 账号页 — 大图沉浸式融合版（已登录态）：
/// 顶部满宽海报头图延伸至状态栏背后，底部通过渐进模糊与背景色渐变无缝融底，
/// 承载完整昵称、低饱和身份标签、可一键复制邮箱与「换图」胶囊；
/// 下方以轻量「云端服务」卡片与置底白卡红字「退出登录」平衡整页纵向重心。
class AccountImmersiveView extends ConsumerWidget {
  const AccountImmersiveView({
    super.key,
    required this.displayName,
    required this.roleLabel,
    required this.email,
    required this.serverHost,
    required this.serverConnected,
    required this.serverConfigured,
    required this.lastBackupAt,
    required this.busy,
    required this.statusWidget,
    required this.formatSyncTime,
    required this.formatBackupTime,
    required this.onBack,
    required this.onEditNickname,
    required this.onChangeAvatar,
    required this.onServerTap,
    required this.onSyncTap,
    required this.onBackupTap,
    required this.onLogout,
  });

  final String displayName;
  final String roleLabel;
  final String email;
  final String? serverHost;
  final bool serverConnected;
  final bool serverConfigured;
  final DateTime? lastBackupAt;
  final bool busy;
  final Widget statusWidget;
  final String Function(DateTime) formatSyncTime;
  final String Function(DateTime) formatBackupTime;
  final VoidCallback onBack;
  final VoidCallback onEditNickname;
  final VoidCallback onChangeAvatar;
  final VoidCallback onServerTap;
  final VoidCallback onSyncTap;
  final VoidCallback onBackupTap;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final statusTop = math.max(media.padding.top, media.viewPadding.top);
    final bottomSafe = math.max(media.padding.bottom, media.viewPadding.bottom);
    final heroHeight = math.max(304.0, 268.0 + statusTop);
    final blurEnabled = NoraFloatingGlass.blurEnabledOf(context);

    final surfaceBorder = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0x0E121620);
    final surfaceShadow = isDark
        ? [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.44),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ]
        : [
            BoxShadow(
              color: const Color(0xFF121624).withValues(alpha: 0.06),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: const Color(0xFF121624).withValues(alpha: 0.025),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ];

    return RouteFallbackScope(
      fallback: '/profile',
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarBrightness: Brightness.dark,
          statusBarIconBrightness: Brightness.light,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: isDark
              ? Brightness.light
              : Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        ),
        child: Scaffold(
          backgroundColor: colors.canvas,
          body: Stack(
            fit: StackFit.expand,
            children: [
              LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. 顶部满宽沉浸式海报头图 + 底部渐进模糊融底 + 身份信息与「换图」入口
                          _ImmersiveAccountHero(
                            height: heroHeight,
                            displayName: displayName,
                            roleLabel: roleLabel,
                            email: email,
                            blurEnabled: blurEnabled,
                            surfaceBorder: surfaceBorder,
                            surfaceShadow: surfaceShadow,
                            onChangeAvatar: onChangeAvatar,
                          ),
                          // 2. 下半主体内容（操作状态 + 云端服务轻量卡片 + 弹性留白 + 置底退出登录）
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                8,
                                16,
                                math.max(20.0, bottomSafe + 14.0),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  statusWidget,
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      6,
                                      0,
                                      6,
                                      10,
                                    ),
                                    child: Text(
                                      '云端服务',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  _LightweightGroupCard(
                                    borderColor: surfaceBorder,
                                    shadows: surfaceShadow,
                                    children: [
                                      _AccountServiceRow(
                                        icon: Icons.cloud_outlined,
                                        tint: const Color(0xFF2F7CF6),
                                        title: '云服务器',
                                        subtitle: serverHost ?? '未配置',
                                        trailing: _ServerInlineStatus(
                                          connected: serverConnected,
                                          configured: serverConfigured,
                                        ),
                                        onTap: onServerTap,
                                      ),
                                      const _AlignedRowDivider(),
                                      Consumer(
                                        builder: (context, ref, _) {
                                          final syncState = ref.watch(
                                            syncNotifierProvider,
                                          );
                                          final label =
                                              syncState.lastSyncedAt == null
                                              ? '未同步'
                                              : formatSyncTime(
                                                  syncState.lastSyncedAt!,
                                                );
                                          return _AccountServiceRow(
                                            icon: Icons.sync_rounded,
                                            tint: const Color(0xFF8B4FF7),
                                            title: '云歌单与同步',
                                            subtitle: '自动同步歌单与收藏',
                                            trailing: Text(
                                              label,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: colors.textSecondary,
                                              ),
                                            ),
                                            onTap: onSyncTap,
                                          );
                                        },
                                      ),
                                      const _AlignedRowDivider(),
                                      _AccountServiceRow(
                                        icon: Icons.backup_outlined,
                                        tint: const Color(0xFF16A374),
                                        title: '云备份',
                                        subtitle: '导出与恢复歌单备份',
                                        trailing: lastBackupAt == null
                                            ? Text(
                                                '未备份',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w500,
                                                  color: isDark
                                                      ? const Color(0xFFF59E0B)
                                                      : const Color(0xFFC97A2B),
                                                ),
                                              )
                                            : Text(
                                                formatBackupTime(lastBackupAt!),
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: colors.textSecondary,
                                                ),
                                              ),
                                        onTap: onBackupTap,
                                      ),
                                    ],
                                  ),
                                  const Spacer(),
                                  const SizedBox(height: 24),
                                  // 3. 克制白卡/深灰卡红字「退出登录」+ 底部加密说明
                                  _RestrainedLogoutButton(
                                    enabled: !busy,
                                    borderColor: surfaceBorder,
                                    shadows: surfaceShadow,
                                    onTap: onLogout,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    serverHost != null && serverHost!.isNotEmpty
                                        ? '数据通过 $serverHost 私有服务器加密同步'
                                        : '数据通过私有服务器加密同步',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.4,
                                      color: colors.textTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // 4. 顶部暗角保护渐变 + 左右对称深色半透明毛玻璃圆形按钮（返回 / 编辑资料）
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: false,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x5C000000),
                          Color(0x24000000),
                          Colors.transparent,
                        ],
                        stops: [0.0, 0.65, 1.0],
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, statusTop + 6, 16, 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _HeroGlassCircleButton(
                            icon: Icons.chevron_left_rounded,
                            iconSize: 24,
                            tooltip: '返回',
                            blurEnabled: blurEnabled,
                            onTap: onBack,
                          ),
                          _HeroGlassCircleButton(
                            key: const ValueKey('account-edit-nickname'),
                            icon: Icons.edit_outlined,
                            iconSize: 18,
                            tooltip: '修改昵称',
                            blurEnabled: blurEnabled,
                            onTap: onEditNickname,
                          ),
                        ],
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

class _ImmersiveAccountHero extends ConsumerWidget {
  const _ImmersiveAccountHero({
    required this.height,
    required this.displayName,
    required this.roleLabel,
    required this.email,
    required this.blurEnabled,
    required this.surfaceBorder,
    required this.surfaceShadow,
    required this.onChangeAvatar,
  });

  final double height;
  final String displayName;
  final String roleLabel;
  final String email;
  final bool blurEnabled;
  final Color surfaceBorder;
  final List<BoxShadow> surfaceShadow;
  final VoidCallback onChangeAvatar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    final avatar = ref.watch(userAvatarProvider);
    final photo = avatar.originalBytes ?? avatar.customBytes;
    final canvas = colors.canvas;

    Widget preset() =>
        _PresetHeroBackdrop(preset: avatar.resolvedPreset, height: height);

    final Widget photoLayer;
    if (photo != null) {
      photoLayer = Image(
        image: ResizeImage(
          MemoryImage(photo),
          width: maxUserAvatarPreviewDimension,
          height: maxUserAvatarPreviewDimension,
          policy: ResizeImagePolicy.fit,
        ),
        fit: BoxFit.cover,
        alignment: const Alignment(0, -0.55),
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) {
          final cropped = avatar.customBytes;
          if (cropped == null || identical(photo, cropped)) return preset();
          return Image.memory(
            cropped,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.55),
            errorBuilder: (_, _, _) => preset(),
          );
        },
      );
    } else {
      photoLayer = preset();
    }

    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 全宽头图背景
          ExcludeSemantics(child: photoLayer),
          // 底层 1：局部渐进模糊（Progressive Blur），柔化照片下缘细节
          if (blurEnabled)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 148,
              child: IgnorePointer(
                child: LiquidGlassScrollEdge(
                  edge: LiquidGlassEdge.bottom,
                  color: canvas.withValues(alpha: 0.14),
                  blur: 16.0,
                  curve: Curves.easeOut,
                  blurCurve: Curves.easeInOut,
                  style: LiquidGlassScrollEdgeStyle.soft,
                ),
              ),
            ),
          // 底层 2：平滑背景融底渐变，确保任意明暗照片自然融化进页面底色
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 174,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      canvas.withValues(alpha: 0.0),
                      canvas.withValues(alpha: 0.34),
                      canvas.withValues(alpha: 0.84),
                      canvas,
                    ],
                    stops: const [0.0, 0.38, 0.74, 1.0],
                  ),
                ),
              ),
            ),
          ),
          // 底部过渡区：左侧昵称 + 中性身份胶囊 + 可点击复制邮箱；右侧「换图」胶囊按钮
          Positioned(
            left: 18,
            right: 18,
            bottom: 14,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            displayName,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              height: 1.18,
                              color: colors.textPrimary,
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.10)
                                  : const Color(0x0E121620),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.12)
                                    : const Color(0x10121620),
                                width: 1,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              child: Text(
                                roleLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                  color: isDark
                                      ? const Color(0xFFC3C8D4)
                                      : const Color(0xFF595E69),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (email.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _ImmersiveEmailCopyButton(email: email),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // 右下角「换图」胶囊按钮
                Semantics(
                  button: true,
                  label: '更换头图与头像',
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: surfaceBorder, width: 1),
                      boxShadow: surfaceShadow,
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onChangeAvatar();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 5,
                            children: [
                              Icon(
                                Icons.photo_camera_outlined,
                                size: 15,
                                color: colors.textPrimary,
                                applyTextScaling: false,
                              ),
                              Text(
                                '换图',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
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

class _PresetHeroBackdrop extends StatelessWidget {
  const _PresetHeroBackdrop({required this.preset, required this.height});

  final dynamic preset;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: UserAvatarPresetGraphic(preset: preset, size: height),
    );
  }
}

class _HeroGlassCircleButton extends StatelessWidget {
  const _HeroGlassCircleButton({
    super.key,
    required this.icon,
    required this.iconSize,
    required this.tooltip,
    required this.blurEnabled,
    required this.onTap,
  });

  final IconData icon;
  final double iconSize;
  final String tooltip;
  final bool blurEnabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final circle = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0x5212141A),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.32),
          width: 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: SizedBox.square(
            dimension: 38,
            child: Center(
              child: Icon(
                icon,
                size: iconSize,
                color: Colors.white,
                applyTextScaling: false,
              ),
            ),
          ),
        ),
      ),
    );

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: SizedBox.square(
            dimension: 44,
            child: Center(
              child: blurEnabled
                  ? ClipOval(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: circle,
                      ),
                    )
                  : circle,
            ),
          ),
        ),
      ),
    );
  }
}

class _ImmersiveEmailCopyButton extends StatelessWidget {
  const _ImmersiveEmailCopyButton({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final colors = NoraThemeTokens.of(context).colors;
    return Semantics(
      button: true,
      label: '复制邮箱 $email',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            HapticFeedback.lightImpact();
            Clipboard.setData(ClipboardData(text: email));
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(const SnackBar(content: Text('已复制邮箱')));
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 3, 8, 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: colors.textSecondary),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.copy_rounded,
                  size: 13.5,
                  color: colors.textSecondary,
                  applyTextScaling: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LightweightGroupCard extends StatelessWidget {
  const _LightweightGroupCard({
    required this.borderColor,
    required this.shadows,
    required this.children,
  });

  final Color borderColor;
  final List<BoxShadow> shadows;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = NoraThemeTokens.of(context).colors;
    final radius = BorderRadius.circular(22);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: radius,
        border: Border.all(color: borderColor, width: 1),
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    );
  }
}

class _AlignedRowDivider extends StatelessWidget {
  const _AlignedRowDivider();

  @override
  Widget build(BuildContext context) {
    final isDark = NoraThemeTokens.of(context).brightness == Brightness.dark;
    return Container(
      height: 1,
      margin: const EdgeInsets.only(left: 69, right: 16),
      color: isDark
          ? Colors.white.withValues(alpha: 0.07)
          : const Color(0x0F121620),
    );
  }
}

class _AccountServiceRow extends StatelessWidget {
  const _AccountServiceRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    final chevronColor = isDark
        ? const Color(0xFF525763)
        : const Color(0xFFC2C6CF);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: tint, applyTextScaling: false),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: chevronColor,
              applyTextScaling: false,
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerInlineStatus extends StatelessWidget {
  const _ServerInlineStatus({
    required this.connected,
    required this.configured,
  });

  final bool connected;
  final bool configured;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    if (connected) {
      final green = isDark ? const Color(0xFF22C55E) : const Color(0xFF16A34A);
      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: green, shape: BoxShape.circle),
          ),
          Text(
            '已连接',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: green,
            ),
          ),
        ],
      );
    }
    if (configured) {
      return Text(
        '已配置',
        style: TextStyle(fontSize: 12.5, color: tokens.colors.textSecondary),
      );
    }
    return Text(
      '未配置',
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        color: isDark ? const Color(0xFFF59E0B) : const Color(0xFFC97A2B),
      ),
    );
  }
}

class _RestrainedLogoutButton extends StatelessWidget {
  const _RestrainedLogoutButton({
    required this.enabled,
    required this.borderColor,
    required this.shadows,
    required this.onTap,
  });

  final bool enabled;
  final Color borderColor;
  final List<BoxShadow> shadows;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    final danger = enabled
        ? colors.danger
        : colors.danger.withValues(alpha: 0.45);
    final radius = BorderRadius.circular(18);

    return Semantics(
      button: true,
      enabled: enabled,
      label: '退出登录',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: radius,
          border: Border.all(color: borderColor, width: 1),
          boxShadow: shadows,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: radius,
            splashColor: colors.danger.withValues(alpha: isDark ? 0.12 : 0.07),
            highlightColor: colors.danger.withValues(
              alpha: isDark ? 0.12 : 0.07,
            ),
            child: SizedBox(
              height: 50,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.logout_rounded,
                    size: 19,
                    color: danger,
                    applyTextScaling: false,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    '退出登录',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: danger,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
