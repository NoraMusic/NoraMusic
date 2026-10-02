import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

const permissionOnboardingStorageKey = 'permission-onboarding';
const permissionOnboardingVersion = 3;

/// Returns whether this client version has completed the permission guide.
///
/// The marker intentionally does not depend on app data or install age: old
/// clients never wrote this marker, so upgrades from those clients are guided
/// exactly once as well.
bool shouldShowPermissionOnboarding({required int? completedVersion}) =>
    completedVersion != permissionOnboardingVersion;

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

Future<void> _markPermissionOnboardingComplete(
  LibraryPersistence persistence,
) => persistence.writeConfirmed(permissionOnboardingStorageKey, {
  'version': permissionOnboardingVersion,
  'completedAt': DateTime.now().toUtc().toIso8601String(),
});

class PermissionOnboardingDialog extends ConsumerStatefulWidget {
  const PermissionOnboardingDialog({super.key});

  @override
  ConsumerState<PermissionOnboardingDialog> createState() =>
      _PermissionOnboardingDialogState();
}

class _PermissionOnboardingDialogState
    extends ConsumerState<PermissionOnboardingDialog> {
  SystemPermissionStatus? _status;
  String? _error;
  String? _busyPermission;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_check);
  }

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

  Future<void> _requestCorePermissions() async {
    await _request('notifications');
    // If the media notification channel was disabled, the first request
    // opens its system settings. Wait for the user to return and re-check
    // before continuing with the unrelated storage permission.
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
        '麦克风',
        '使用听歌识曲时才需要',
        Icons.mic_none_rounded,
        'microphone',
        status?.microphone,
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

class _PermissionGuideRow extends StatelessWidget {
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
  final bool? granted;
  final bool busy;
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
