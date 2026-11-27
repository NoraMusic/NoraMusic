import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 以底部弹层打开音源诊断页；不传 [record] 时展示全部音源的日志。
Future<void> showSourceDiagnostics(
  BuildContext context, {
  SourceRecord? record,
}) {
  final tokens = NoraThemeTokens.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: noraGlassBarrierColor(tokens),
    sheetAnimationStyle: noraSheetAnimationStyle(context),
    constraints: const BoxConstraints(maxWidth: 760),
    builder: (context) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.88,
        child: NoraLiquidGlassSurface(
          intensity: GlassIntensity.heavy,
          borderRadius: BorderRadius.circular(28),
          floatingShadow: true,
          excludeFromBatch: true,
          child: SourceDiagnosticsPage(record: record),
        ),
      ),
    ),
  );
}

/// 音源诊断日志页：展示脱敏后的诊断记录，支持按级别筛选、复制与清空。
class SourceDiagnosticsPage extends ConsumerStatefulWidget {
  /// [record] 为空时展示全部音源的诊断记录。
  const SourceDiagnosticsPage({super.key, this.record});
  final SourceRecord? record;

  @override
  ConsumerState<SourceDiagnosticsPage> createState() =>
      _SourceDiagnosticsPageState();
}

/// 诊断页状态：维护"仅看错误"开关与复制中的忙态。
class _SourceDiagnosticsPageState extends ConsumerState<SourceDiagnosticsPage> {
  bool _errorsOnly = false;
  bool _copying = false;

  /// 把状态摘要与导出日志一并复制到剪贴板，供反馈排查使用。
  Future<void> _copy(
    SourceDiagnosticsService diagnostics,
    String? summary,
  ) async {
    setState(() => _copying = true);
    try {
      await ref.read(sourceDiagnosticsCopyProvider)(
        [
          ?summary,
          diagnostics.export(
            scriptId: widget.record?.id.value,
            errorsOnly: _errorsOnly,
          ),
        ].join('\n\n'),
      );
      if (mounted) _notice('已复制脱敏日志');
    } catch (_) {
      if (mounted) _notice('复制失败，请重试');
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  /// 用 SnackBar 提示操作结果。
  void _notice(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// 二次确认后清空当前音源（或全部）的诊断记录并立即落盘。
  Future<void> _clear(SourceDiagnosticsService diagnostics) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => NoraGlassDialog(
        title: const Text('清空日志？'),
        content: Text(widget.record == null ? '删除全部音源诊断记录。' : '删除该音源的诊断记录。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      diagnostics.clear(scriptId: widget.record?.id.value);
      await diagnostics.flush();
    }
  }

  @override
  Widget build(BuildContext context) {
    final diagnostics = ref.watch(sourceDiagnosticsProvider);
    final requested = widget.record;
    final manager = requested == null ? null : ref.watch(sourceManagerProvider);
    final record =
        manager?.records.where((r) => r.id == requested?.id).firstOrNull ??
        requested;
    final current = record != null && manager?.active.scriptId == record.id;
    final error = current ? manager?.active.error : record?.error;
    final phase = current
        ? manager!.active.phase.name
        : record?.runtimeStatus.name;
    final status = switch (phase) {
      'idle' || 'imported' => '未激活',
      'initializing' => '激活中',
      'switching' => '切换中',
      'ready' => current ? '就绪' : '待重新激活',
      'failed' => '激活失败',
      _ => '',
    };
    final summary = record == null
        ? null
        : SourceLogRedactor.clean(
            [
              '名称：${record.displayName}',
              '版本：${record.scriptVersion}',
              '状态：$status',
              '脚本摘要：${record.scriptSha256.substring(0, 8)}',
              if (record.lastCheckedAt != null)
                '最近检查：${record.lastCheckedAt!.toLocal()}',
              if (error != null) SourceDiagnosticsService.errorDetails(error),
              if (current) ...manager!.handshakeDiagnostics,
            ].join('\n'),
          );

    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '音源日志',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  NoraGlassIconButton(
                    tooltip: '关闭',
                    icon: Icons.close_rounded,
                    size: 40,
                    onTap: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<void>(
                stream: diagnostics.changes,
                builder: (context, _) {
                  final entries = diagnostics.select(
                    scriptId: record?.id.value,
                    errorsOnly: _errorsOnly,
                  );
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(value: false, label: Text('全部')),
                                ButtonSegment(value: true, label: Text('错误')),
                              ],
                              selected: {_errorsOnly},
                              onSelectionChanged: (value) =>
                                  setState(() => _errorsOnly = value.single),
                            ),
                            IconButton(
                              tooltip: '复制脱敏日志',
                              icon: const Icon(Icons.copy),
                              onPressed:
                                  (entries.isEmpty && summary == null) ||
                                      _copying
                                  ? null
                                  : () => _copy(diagnostics, summary),
                            ),
                            IconButton(
                              tooltip: '清空日志',
                              icon: const Icon(Icons.delete_outline),
                              onPressed:
                                  diagnostics
                                      .select(scriptId: record?.id.value)
                                      .isEmpty
                                  ? null
                                  : () => _clear(diagnostics),
                            ),
                          ],
                        ),
                      ),
                      if (diagnostics.storageError != null)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(diagnostics.storageError!),
                        ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView(
                          children: [
                            if (summary != null)
                              ExpansionTile(
                                title: const Text('音源状态与最近错误'),
                                initiallyExpanded: error != null,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: SelectableText(summary),
                                  ),
                                ],
                              ),
                            if (entries.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(32),
                                child: Text(
                                  _errorsOnly ? '暂无错误日志' : '暂无诊断记录',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            for (final entry in entries)
                              ExpansionTile(
                                key: ValueKey(entry.id),
                                leading: Icon(
                                  switch (entry.level) {
                                    SourceLogLevel.info => Icons.info_outline,
                                    SourceLogLevel.warning =>
                                      Icons.warning_amber,
                                    SourceLogLevel.error => Icons.error_outline,
                                  },
                                  color: entry.level == SourceLogLevel.error
                                      ? Theme.of(context).colorScheme.error
                                      : null,
                                ),
                                title: Text(
                                  entry.message,
                                  style: const TextStyle(fontSize: 14),
                                ),
                                subtitle: Text(
                                  '${entry.at.toLocal().toString().split('.').first}'
                                  ' · ${entry.stage}',
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      16,
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: SelectableText(
                                        entry.text,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
