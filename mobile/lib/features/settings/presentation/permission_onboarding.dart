import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 权限引导完成标记的本地存储键。
const permissionOnboardingStorageKey = 'permission-onboarding';
/// 当前权限引导版本号;版本号变化后所有客户端会重新引导一次。
const permissionOnboardingVersion = 3;

/// 判断当前客户端版本是否已完成权限引导。
///
/// 该标记刻意不依赖应用数据或安装时间:旧版客户端从未写入过此标记,
/// 因此从旧版升级上来的用户同样只会被引导恰好一次。
bool shouldShowPermissionOnboarding({required int? completedVersion}) =>
    completedVersion != permissionOnboardingVersion;

/// 启动时检查权限引导标记:未完成则弹出权限引导对话框,关闭后写入完成标记。
Future<void> maybeShowPermissionOnboarding(
  BuildContext context, {
  required LibraryPersistence persistence,
}) async {
  final marker = persistence.read(permissionOnboardingStorageKey);
  final completedVersion = marker?['version'] as int?;
  final show = shouldShowPermissionOnboarding(
    completedVersion: completedVersion,
  );

  if (!show) return;
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PermissionOnboardingDialog(),
  );
  await _markPermissionOnboardingComplete(persistence);
}

/// 写入当前版本的权限引导完成标记(含 UTC 完成时间)。
Future<void> _markPermissionOnboardingComplete(
  LibraryPersistence persistence,
) => persistence.writeConfirmed(permissionOnboardingStorageKey, {
  'version': permissionOnboardingVersion,
  'completedAt': DateTime.now().toUtc().toIso8601String(),
});

/// 权限引导对话框:展示各项权限的授权状态,支持逐项或一键开启核心权限。
class PermissionOnboardingDialog extends ConsumerStatefulWidget {
  /// 创建权限引导对话框。
  const PermissionOnboardingDialog({super.key});

  @override
  ConsumerState<PermissionOnboardingDialog> createState() =>
      _PermissionOnboardingDialogState();
}

/// 权限引导对话框状态：进入时读取系统权限，缺什么申请什么；
/// 用户拒绝后只停留在引导文案，不重复弹窗。
class _PermissionOnboardingDialogState
    extends ConsumerState<PermissionOnboardingDialog> {
  /// 当前系统权限状态;null 表示尚未读取完成。
  SystemPermissionStatus? _status;
  /// 读取或申请权限失败时的提示文案。
  String? _error;
  /// 正在申请的权限标识;非空时锁定其余入口防止重复申请。
  String? _busyPermission;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_check);
  }

  /// 读取系统权限状态;失败时降级为可重试的提示文案。
  Future<void> _check() async {
    try {
      final status = await ref
          .read(systemRepositoryProvider)
          .permissionStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '暂时无法读取权限状态，可稍后在设置中开启');
    }
  }

  /// 申请单项权限:期间锁定入口,系统面板收起后延时重查授权状态。
  Future<void> _request(String permission) async {
    if (_busyPermission != null) return;
    setState(() {
      _busyPermission = permission;
      _error = null;
    });
    try {
      await ref.read(systemRepositoryProvider).requestPermission(permission);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      await _check();
    } catch (_) {
      if (mounted) setState(() => _error = '无法打开系统授权，请稍后重试');
    } finally {
      if (mounted) setState(() => _busyPermission = null);
    }
  }

  /// 一键申请核心权限:先通知(含媒体通知分类),再存储。
  Future<void> _requestCorePermissions() async {
    await _request('notifications');
    // 若媒体通知渠道被关闭,首次申请会跳转其系统设置页;
    // 等用户返回并重查状态后,再继续申请不相关的存储权限。
    if (!mounted || _status?.mediaNotification != true) return;
    if (_status?.storage == true) return;
    await _request('storage');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final status = _status;
    final specs = [
      (
        '通知与锁屏播放器',
        '开启通知权限和媒体通知分类，锁屏播放器才能显示',
        Icons.notifications_none_rounded,
        'notifications',
        status?.mediaNotification,
      ),
      (
        '本地音乐',
        '允许扫描设备上的音乐文件',
        Icons.library_music_outlined,
        'storage',
        status?.storage,
      ),
      (
        '悬浮歌词',
        '需要系统悬浮窗授权',
        Icons.picture_in_picture_alt_outlined,
        'overlay',
        status?.overlay,
      ),
      (
        '后台运行',
        '减少锁屏后播放和下载被暂停',
        Icons.battery_saver_outlined,
        'background',
        status?.background,
      ),
    ];

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.security_rounded,
                size: 38,
                color: tokens.colors.accent,
              ),
              const SizedBox(height: 10),
              Text(
                '先把 NoraMusic 准备好',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: tokens.colors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '按需开启权限，锁屏播放和本地音乐才能正常工作。你也可以稍后在设置中修改。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: tokens.colors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              if (_error case final error?) ...[
                NoticeBar(
                  kind: NoticeBarKind.warn,
                  icon: Icons.warning_amber,
                  text: error,
                ),
                const SizedBox(height: 10),
              ],
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final spec in specs)
                        _PermissionGuideRow(
                          title: spec.$1,
                          subtitle: spec.$2,
                          icon: spec.$3,
                          granted: spec.$5,
                          busy: _busyPermission == spec.$4,
                          onPressed: spec.$5 == true
                              ? null
                              : () => _request(spec.$4),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              NoraPrimaryButton(
                label: '先开启核心权限',
                icon: Icons.check_circle_outline,
                fullWidth: true,
                loading: _busyPermission != null,
                onPressed: _busyPermission == null
                    ? _requestCorePermissions
                    : null,
              ),
              const SizedBox(height: 8),
              NoraSecondaryButton(
                label: '稍后设置，进入应用',
                fullWidth: true,
                onPressed: _busyPermission == null
                    ? () => Navigator.of(context).pop()
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 权限引导单行:展示权限名称、用途说明与授权状态,未授权时提供"去开启"入口。
class _PermissionGuideRow extends StatelessWidget {
  /// 创建权限引导行。
  const _PermissionGuideRow({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.granted,
    required this.busy,
    required this.onPressed,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  /// 授权状态;null 表示未知,显示加载指示。
  final bool? granted;
  final bool busy;
  /// "去开启"回调;已授权或繁忙时为 null。
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final enabled = granted == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PanelCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        hoverable: false,
        child: Row(
          children: [
            Icon(icon, size: 22, color: tokens.colors.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (granted == null)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (enabled)
              Icon(
                Icons.check_circle_rounded,
                size: 21,
                color: tokens.colors.success,
              )
            else
              TextButton(
                onPressed: busy ? null : onPressed,
                child: Text(busy ? '处理中' : '去开启'),
              ),
          ],
        ),
      ),
    );
  }
}
