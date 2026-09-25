import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_state.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/routing/route_pages.dart';

/// 音源管理页：导入本地 LX 脚本、激活/停用运行时、查看握手能力。
///
/// 运行时真相来自 [SourceManagerState.active]，数据库投影来自 records；
/// `ready` 只证明本代次握手成功，进程重启后需重新激活。
class SourcesPage extends ConsumerStatefulWidget {
  const SourcesPage({super.key, this.backFallback = '/settings'});

  final String backFallback;

  @override
  ConsumerState<SourcesPage> createState() => _SourcesPageState();
}

class _SourcesPageState extends ConsumerState<SourcesPage> {
  Future<void> _import() async {
    final manager = ref.read(sourceManagerProvider.notifier).manager;
    final result = await manager.importScript();
    if (result == null || !mounted) return;
    switch (result.status) {
      case SourceImportStatus.imported:
        _notify('已导入「${result.record?.displayName ?? ''}」');
      case SourceImportStatus.existingSameHash:
        _notify('该脚本已存在，未重复导入');
      case SourceImportStatus.needsConfirmation:
        await _confirmReplacement(result);
      case SourceImportStatus.rejected:
        _notify(result.error?.message ?? '导入被拒绝', isError: true);
    }
  }

  Future<void> _confirmReplacement(SourceImportResult result) async {
    final conflictName = result.conflict?.displayName ?? '同名音源';
    final newName = result.draft?.displayName ?? '新脚本';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('替换同名音源'),
        content: Text('已存在同名音源「$conflictName」。\n用「$newName」替换它？'
            '替换后旧脚本会被删除，此操作不可撤销。'),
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
    if (!mounted) return;
    final manager = ref.read(sourceManagerProvider.notifier).manager;
    if (ok == true) {
      await manager.confirmPendingReplacement();
      if (mounted) _notify('已替换音源');
    } else {
      await manager.cancelPendingReplacement();
    }
  }

  Future<void> _activate(SourceRecord record) async {
    await ref.read(sourceManagerProvider.notifier).manager.activate(record);
    if (!mounted) return;
    final active = ref.read(sourceManagerProvider).active;
    if (active.isReady) {
      _notify('「${record.displayName}」已激活');
    } else if (active.phase == ActiveSourcePhase.failed) {
      _notify(active.error?.message ?? '激活失败', isError: true);
    }
  }

  Future<void> _deactivate() async {
    await ref.read(sourceManagerProvider.notifier).manager.deactivate();
    if (mounted) _notify('已停用当前音源');
  }

  Future<void> _retry() async {
    await ref.read(sourceManagerProvider.notifier).manager.retry();
    if (!mounted) return;
    final active = ref.read(sourceManagerProvider).active;
    if (active.isReady) {
      _notify('已恢复激活');
    } else {
      _notify(active.error?.message ?? '重试失败', isError: true);
    }
  }

  Future<void> _delete(SourceRecord record) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除音源'),
        content: Text('确定删除「${record.displayName}」？脚本文件将一并移除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(sourceManagerProvider.notifier).manager.deleteRecord(record);
    if (mounted) _notify('已删除「${record.displayName}」');
  }

  void _notify(String message, {bool isError = false}) {
    if (!mounted) return;
    final ext = NoraThemeExtension.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? ext.error : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final state = ref.watch(sourceManagerProvider);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: ext.backgroundGradient,
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
            children: [
              _PageTop(
                title: '音源管理',
                onBack: () => routeBack(context, widget.backFallback),
              ),
              _ActiveCard(
                state: state,
                onDeactivate: _deactivate,
                onRetry: _retry,
              ),
              ToggleRow(
                title: '自动换源',
                description: '当前源播放失败时自动尝试其他平台 · 默认关闭,超时/限流不触发',
                value: ref.watch(settingsProvider).autoSourceSwitchEnabled,
                onChanged: ref
                    .read(settingsProvider.notifier)
                    .setAutoSourceSwitchEnabled,
              ),
              const SizedBox(height: 20),
              SectionTitle(
                '已导入脚本',
                trailing: Text(
                  '${state.records.length}/20',
                  style: TextStyle(fontSize: 12, color: ext.textSecondary),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: state.busy ? null : _import,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('导入本地脚本'),
                ),
              ),
              if (state.importError != null) ...[
                const SizedBox(height: 10),
                _ErrorBanner(message: state.importError!.message),
              ],
              const SizedBox(height: 16),
              if (state.loading && state.records.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (state.records.isEmpty)
                _EmptyHint(ext: ext)
              else
                ...[
                  for (final record in state.records)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _RecordCard(
                        record: record,
                        isActive: state.active.scriptId == record.id,
                        busy: state.busy,
                        activePhase: state.active.phase,
                        onActivate: () => _activate(record),
                        onDelete: () => _delete(record),
                      ),
                    ),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PageTop extends StatelessWidget {
  const _PageTop({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Tooltip(
            message: '返回',
            child: GestureDetector(
              onTap: onBack,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: ext.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: ext.border),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.arrow_back, size: 18, color: ext.textPrimary),
              ),
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: ext.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 38),
        ],
      ),
    );
  }
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({
    required this.state,
    required this.onDeactivate,
    required this.onRetry,
  });

  final SourceManagerState state;
  final VoidCallback onDeactivate;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final active = state.active;
    final (label, kind) = switch (active.phase) {
      ActiveSourcePhase.idle => ('未激活', NoraBadgeKind.plan),
      ActiveSourcePhase.initializing => ('握手中', NoraBadgeKind.dev),
      ActiveSourcePhase.switching => ('切换中', NoraBadgeKind.dev),
      ActiveSourcePhase.ready => ('运行中', NoraBadgeKind.ok),
      ActiveSourcePhase.failed => ('已失败', NoraBadgeKind.blocked),
    };
    final platforms = active.platforms.map((c) => c.value).toList()..sort();
    SourceRecord? activeRecord;
    for (final r in state.records) {
      if (r.id == active.scriptId) {
        activeRecord = r;
        break;
      }
    }
    final activeName = activeRecord?.displayName ?? '（脚本已删除）';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
        boxShadow: NoraColors.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  active.phase == ActiveSourcePhase.idle
                      ? '当前没有激活音源'
                      : '当前音源：$activeName',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: ext.textPrimary,
                  ),
                ),
              ),
              NoraBadge(label, kind: kind),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            active.isReady
                ? '可解析平台：${platforms.join(' · ')}'
                : active.phase == ActiveSourcePhase.failed
                ? (active.error?.message ?? '激活失败，请重试')
                : active.phase == ActiveSourcePhase.idle
                ? '导入并激活本地脚本后即可解析播放地址'
                : '正在与脚本握手，请稍候…',
            style: TextStyle(fontSize: 12, color: ext.textSecondary, height: 1.5),
          ),
          if (state.handshakeDiagnostics.isNotEmpty && active.isReady) ...[
            const SizedBox(height: 6),
            Text(
              '已过滤 ${state.handshakeDiagnostics.length} 项不支持的声明',
              style: TextStyle(fontSize: 11, color: ext.textSecondary),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              if (active.phase == ActiveSourcePhase.failed)
                Expanded(
                  child: FilledButton(
                    onPressed: state.busy ? null : onRetry,
                    child: const Text('重试激活'),
                  ),
                ),
              if (active.phase != ActiveSourcePhase.idle &&
                  active.phase != ActiveSourcePhase.failed) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: state.busy || state.isTransitioning
                        ? null
                        : onDeactivate,
                    child: const Text('停用'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.record,
    required this.isActive,
    required this.busy,
    required this.activePhase,
    required this.onActivate,
    required this.onDelete,
  });

  final SourceRecord record;
  final bool isActive;
  final bool busy;
  final ActiveSourcePhase activePhase;
  final VoidCallback onActivate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final transitioning = isActive &&
        (activePhase == ActiveSourcePhase.initializing ||
            activePhase == ActiveSourcePhase.switching);
    final (label, kind) = switch (record.runtimeStatus) {
      SourceRuntimeStatus.imported => ('未激活', NoraBadgeKind.plan),
      SourceRuntimeStatus.initializing => ('握手中', NoraBadgeKind.dev),
      SourceRuntimeStatus.ready => ('已就绪', NoraBadgeKind.ok),
      SourceRuntimeStatus.failed => ('失败', NoraBadgeKind.blocked),
    };
    final canActivate = !busy && !transitioning && !isActive;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: isActive ? ext.accent : ext.border),
        boxShadow: NoraColors.cardShadow,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        record.displayName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: ext.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    NoraBadge(label, kind: kind),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '版本 ${record.scriptVersion} · ${record.scriptSha256.substring(0, 8)}',
                  style: TextStyle(fontSize: 11.5, color: ext.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (transitioning)
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            TextButton(
              onPressed: canActivate ? onActivate : null,
              child: Text(isActive ? '已激活' : '激活'),
            ),
          IconButton(
            onPressed: busy ? null : onDelete,
            icon: Icon(Icons.delete_outline, size: 20, color: ext.textSecondary),
            tooltip: '删除',
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ext.error.withValues(alpha: 0.1),
        borderRadius: NoraRadii.small,
        border: Border.all(color: ext.error.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 16, color: ext.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: ext.error, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.ext});

  final NoraThemeExtension ext;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
      ),
      child: Column(
        children: [
          Icon(Icons.library_music_outlined, size: 34, color: ext.textSecondary),
          const SizedBox(height: 10),
          Text(
            '还没有导入任何音源脚本',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: ext.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '导入本地 LX 音源脚本后即可激活并解析在线歌曲',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: ext.textSecondary, height: 1.5),
          ),
        ],
      ),
    );
  }
}
