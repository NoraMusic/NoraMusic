import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  final tokens = NoraTokens.of(context);
  final versionLabel =
      notice.currentVersion == SourceRecord.unknownScriptVersion
      ? null
      : notice.currentVersion.startsWith('v')
      ? notice.currentVersion
      : 'v${notice.currentVersion}';
  final hasUrl = notice.updateUrl != null && notice.updateUrl!.isNotEmpty;
  final bodyText = notice.log.isNotEmpty
      ? notice.log
      : '检测到该音源有新版本可用，建议尽快升级以保持播放可用性。';

  final choice = await showDialog<String>(
    context: context,
    builder: (dialogContext) => NoraGlassDialog(
      title: const Text('发现音源新版本'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                versionLabel == null
                    ? notice.scriptName
                    : '${notice.scriptName} · 当前 $versionLabel',
                style: tokens.typo.caption.copyWith(
                  color: tokens.colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: tokens.space.sm),
              Text(
                bodyText,
                style: tokens.typo.body.copyWith(
                  color: tokens.colors.textPrimary,
                  height: 1.5,
                ),
              ),
              if (hasUrl) ...[
                SizedBox(height: tokens.space.md),
                Text(
                  '可点击「立即更新」在线导入新脚本，或复制更新链接在浏览器下载后本地导入。',
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (hasUrl) ...[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('ignore'),
            child: const Text('忽略'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('copy'),
            child: const Text('复制链接'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('upgrade'),
            child: const Text('立即更新'),
          ),
        ] else
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('ignore'),
            child: const Text('忽略'),
          ),
      ],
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
        await manager.activate(imported);
      }
      if (context.mounted) {
        _showNoticeSnackBar(
          context,
          '已更新并导入「${imported?.displayName ?? notice.scriptName}」',
        );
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

Future<void> _confirmUpgradeReplacement(
  BuildContext context,
  WidgetRef ref,
  SourceImportResult result,
) async {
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
  if (!context.mounted) return;
  final manager = ref.read(sourceManagerProvider.notifier).manager;
  if (ok == true) {
    await manager.confirmPendingReplacement();
    if (!context.mounted) return;
    final state = ref.read(sourceManagerProvider);
    if (state.importError != null) {
      _showNoticeSnackBar(context, state.importError!.message, isError: true);
    } else {
      _showNoticeSnackBar(context, '已替换为新版本音源');
    }
  } else {
    await manager.cancelPendingReplacement();
  }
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
