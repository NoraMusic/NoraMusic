import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_state.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 展示自定义音源的新版本提示弹窗，支持复制更新链接或尝试在线更新导入。
Future<void> showSourceUpdateDialog({
  required BuildContext context,
  required WidgetRef ref,
  required SourceUpdateNotice notice,
}) async {
  final versionLabel =
      notice.currentVersion == SourceRecord.unknownScriptVersion
      ? null
      : notice.currentVersion.startsWith('v')
      ? notice.currentVersion
      : 'v${notice.currentVersion}';
  final hasUrl = notice.updateUrl != null && notice.updateUrl!.isNotEmpty;
  final bodyText = _cleanUpdateLog(notice.log, notice.updateUrl);
  final hostLabel = hasUrl ? Uri.tryParse(notice.updateUrl!)?.host : null;

  final choice = await showNoraDialog<String>(
    context: context,
    builder: (dialogContext) => _SourceUpdateDialogView(
      scriptName: notice.scriptName,
      versionLabel: versionLabel,
      bodyText: bodyText,
      hostLabel: hostLabel,
      hasUrl: hasUrl,
      onChoice: (value) => Navigator.of(dialogContext).pop(value),
    ),
  );

  final manager = ref.read(sourceManagerProvider.notifier).manager;
  manager.dismissUpdateNotice(notice.scriptId, persist: choice == 'ignore');
  if (!context.mounted) return;

  if (choice == 'copy' && hasUrl) {
    await Clipboard.setData(ClipboardData(text: notice.updateUrl!));
    if (context.mounted) {
      _showNoticeSnackBar(context, '已复制音源更新链接');
    }
    return;
  }

  if (choice != 'upgrade' || !hasUrl) return;

  final uri = Uri.tryParse(notice.updateUrl!);
  if (uri == null) {
    _showNoticeSnackBar(context, '更新链接无效', isError: true);
    return;
  }

  _showNoticeSnackBar(context, '正在下载新版本音源…');
  final result = await manager.importFromUrl(uri);
  if (!context.mounted) return;

  if (result == null) {
    final error = ref.read(sourceManagerProvider).importError;
    _showNoticeSnackBar(
      context,
      error?.message ?? '在线更新失败，可复制链接在浏览器下载后手动导入',
      isError: true,
      copyUrl: notice.updateUrl,
    );
    return;
  }

  switch (result.status) {
    case SourceImportStatus.imported:
      final imported = result.record;
      if (imported != null) {
        _showNoticeSnackBar(context, '正在启用新版音源…');
        await manager.activate(imported);
        if (context.mounted) {
          _showUpgradeActivationResult(context, imported, manager.state);
        }
      }
    case SourceImportStatus.existingSameHash:
      _showNoticeSnackBar(context, '当前已是最新音源脚本');
    case SourceImportStatus.needsConfirmation:
      await _confirmUpgradeReplacement(context, ref, result);
    case SourceImportStatus.rejected:
      _showNoticeSnackBar(
        context,
        result.error?.message ?? '更新链接不是有效的音源脚本，可复制链接在浏览器打开',
        isError: true,
        copyUrl: notice.updateUrl,
      );
  }
}

/// 剥离日志中与 updateUrl 重复的超长裸链接，保留真正可读的更新说明。
String _cleanUpdateLog(String rawLog, String? updateUrl) {
  var text = rawLog.trim();
  if (text.isEmpty) {
    return '检测到新版本可用，建议尽快升级。';
  }
  if (updateUrl != null && updateUrl.isNotEmpty) {
    text = text.replaceAll(updateUrl, '').trim();
    text = text.replaceAll(
      RegExp(r'(?:更新地址|下载地址|更新链接|链接)[：:\s]*$'),
      '',
    ).trim();
  }
  return text.isEmpty ? '检测到新版本可用，建议尽快升级。' : text;
}

class _SourceUpdateDialogView extends StatelessWidget {
  const _SourceUpdateDialogView({
    required this.scriptName,
    required this.versionLabel,
    required this.bodyText,
    required this.hostLabel,
    required this.hasUrl,
    required this.onChoice,
  });

  final String scriptName;
  final String? versionLabel;
  final String bodyText;
  final String? hostLabel;
  final bool hasUrl;
  final ValueChanged<String> onChoice;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;

    return NoraGlassDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tokens.colors.accent.withValues(
                    alpha: isDark ? 0.22 : 0.12,
                  ),
                  borderRadius: tokens.shape.rSm,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.system_update_alt_rounded,
                  size: tokens.heights.iconMd,
                  color: tokens.colors.accent,
                ),
              ),
              SizedBox(width: tokens.space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '发现音源新版本',
                      style: tokens.typo.heading.copyWith(
                        fontWeight: FontWeight.w700,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    SizedBox(height: tokens.space.xxs),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            scriptName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.typo.caption.copyWith(
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ),
                        if (versionLabel != null) ...[
                          SizedBox(width: tokens.space.xs + tokens.space.xxs),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: tokens.colors.surfaceSunken,
                              borderRadius: tokens.shape.rPill,
                            ),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: tokens.space.sm,
                                vertical: 1,
                              ),
                              child: Text(
                                versionLabel!,
                                style: tokens.typo.caption.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.colors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.space.lg),
          DecoratedBox(
            decoration: BoxDecoration(
              color: isDark
                  ? tokens.colors.surface.withValues(alpha: 0.45)
                  : tokens.colors.surfaceSunken.withValues(alpha: 0.62),
              borderRadius: tokens.shape.rMd,
              border: Border.all(color: tokens.colors.hairline, width: 0.8),
            ),
            child: Padding(
              padding: EdgeInsets.all(tokens.space.md + tokens.space.xxs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: SingleChildScrollView(
                      child: Text(
                        bodyText,
                        style: tokens.typo.body.copyWith(
                          color: tokens.colors.textPrimary,
                          height: 1.55,
                        ),
                      ),
                    ),
                  ),
                  if (hostLabel != null && hostLabel!.isNotEmpty) ...[
                    Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: tokens.space.sm + tokens.space.xxs,
                      ),
                      child: Divider(height: 1, color: tokens.colors.hairline),
                    ),
                    Row(
                      children: [
                        Icon(
                          Icons.link_rounded,
                          size: tokens.heights.iconSm,
                          color: tokens.colors.textTertiary,
                        ),
                        SizedBox(width: tokens.space.xs + tokens.space.xxs),
                        Expanded(
                          child: Text(
                            hostLabel!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.typo.caption.copyWith(
                              color: tokens.colors.textTertiary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(height: tokens.space.lg),
          if (hasUrl) ...[
            NoraGlassPillButton(
              label: '立即更新',
              selected: true,
              fullWidth: true,
              lite: true,
              enableBlur: false,
              height: 44,
              textStyle: tokens.typo.bodyStrong,
              onTap: () => onChoice('upgrade'),
            ),
            SizedBox(height: tokens.space.sm),
            Row(
              children: [
                Expanded(
                  child: NoraGlassPillButton(
                    label: '忽略',
                    fullWidth: true,
                    lite: true,
                    enableBlur: false,
                    height: 40,
                    textStyle: tokens.typo.caption.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    onTap: () => onChoice('ignore'),
                  ),
                ),
                SizedBox(width: tokens.space.sm),
                Expanded(
                  child: NoraGlassPillButton(
                    label: '复制链接',
                    fullWidth: true,
                    lite: true,
                    enableBlur: false,
                    height: 40,
                    textStyle: tokens.typo.caption.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    onTap: () => onChoice('copy'),
                  ),
                ),
              ],
            ),
          ] else
            NoraGlassPillButton(
              label: '知道了',
              selected: true,
              fullWidth: true,
              lite: true,
              enableBlur: false,
              height: 44,
              textStyle: tokens.typo.bodyStrong,
              onTap: () => onChoice('ignore'),
            ),
        ],
      ),
    );
  }
}

Future<void> _confirmUpgradeReplacement(
  BuildContext context,
  WidgetRef ref,
  SourceImportResult result,
) async {
  final manager = ref.read(sourceManagerProvider.notifier).manager;
  final conflictName = result.conflict?.displayName ?? '同名音源';
  final newName = result.draft?.displayName ?? '新脚本';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => NoraGlassDialog(
      title: const Text('替换同名音源'),
      content: Text(
        '已下载新版本「$newName」。\n'
        '是否替换当前音源「$conflictName」？替换后旧脚本会被删除。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('替换'),
        ),
      ],
    ),
  );
  if (ok != true) {
    await manager.cancelPendingReplacement(result);
    return;
  }
  if (context.mounted) _showNoticeSnackBar(context, '正在启用新版音源…');
  final replacement = await manager.confirmPendingReplacement(
    result,
    activateReplacement: true,
  );
  if (!context.mounted) return;
  final state = manager.state;
  if (replacement == null) {
    _showNoticeSnackBar(
      context,
      state.importError?.message ?? '替换音源未完成，请重试',
      isError: true,
    );
    return;
  }
  _showUpgradeActivationResult(context, replacement, state);
}

void _showUpgradeActivationResult(
  BuildContext context,
  SourceRecord record,
  SourceManagerState state,
) {
  final active = state.active;
  if (active.scriptId == record.id && active.isReady) {
    _showNoticeSnackBar(context, '已更新并启用「${record.displayName}」');
    return;
  }
  final error = active.scriptId == record.id ? active.error : null;
  _showNoticeSnackBar(
    context,
    '新版音源已安装，启用失败。${error?.message ?? '请在音源管理中重试。'}',
    isError: true,
  );
}

void _showNoticeSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
  String? copyUrl,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final tokens = NoraTokens.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? tokens.colors.danger : null,
        action: copyUrl == null
            ? null
            : SnackBarAction(
                label: '复制链接',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: copyUrl));
                },
              ),
      ),
    );
}
