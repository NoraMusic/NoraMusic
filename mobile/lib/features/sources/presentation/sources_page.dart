import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/services/source_import_quota.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_state.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/routing/route_pages.dart';

/// 音源与插件管理页。
///
/// 页面按原型分为说明、默认平台、内置平台和自定义源四个区域；
/// 自定义源卡片仍直接绑定真实的导入、激活、停用、重试和删除流程。
class SourcesPage extends ConsumerStatefulWidget {
  const SourcesPage({super.key, this.backFallback = '/settings'});

  final String backFallback;

  @override
  ConsumerState<SourcesPage> createState() => _SourcesPageState();
}

class _SourcesPageState extends ConsumerState<SourcesPage> {
  static const _platforms = [
    ('agg', '聚合'),
    ('kw', '酷我'),
    ('kg', '酷狗'),
    ('tx', 'QQ'),
    ('wy', '网易'),
    ('mg', '咪咕'),
  ];

  static const _builtInPlatforms = [
    ('kw', '酷我'),
    ('kg', '酷狗'),
    ('tx', 'QQ'),
    ('wy', '网易'),
    ('mg', '咪咕'),
  ];

  Future<void> _import() async {
    final manager = ref.read(sourceManagerProvider.notifier).manager;
    final result = await manager.importScript();
    await _showImportResult(result);
  }

  Future<void> _importOnline() async {
    var input = '';
    final address = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('在线导入音源'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'HTTPS 脚本地址',
            hintText: 'https://example.com/source.js',
          ),
          onChanged: (value) => input = value,
          onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(input.trim()),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (!mounted || address == null || address.isEmpty) return;
    final result = await ref
        .read(sourceManagerProvider.notifier)
        .manager
        .importFromUrl(Uri.tryParse(address) ?? Uri());
    if (result == null && mounted) {
      final error = ref.read(sourceManagerProvider).importError;
      if (error != null) _notify(error.message, isError: true);
    }
    await _showImportResult(result);
  }

  Future<void> _showImportResult(SourceImportResult? result) async {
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
        content: Text(
          '已存在同名音源「$conflictName」。\n'
          '用「$newName」替换它？替换后旧脚本会被删除，此操作不可撤销。',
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
    if (!mounted) return;
    final manager = ref.read(sourceManagerProvider.notifier).manager;
    if (ok == true) {
      await manager.confirmPendingReplacement();
      if (!mounted) return;
      final error = ref.read(sourceManagerProvider).importError;
      _notify(error?.message ?? '已替换音源', isError: error != null);
    } else {
      await manager.cancelPendingReplacement();
    }
  }

  Future<void> _toggleRecord(SourceRecord record, bool enabled) async {
    if (enabled) {
      await _activate(record);
    } else if (_isActiveRecord(record, ref.read(sourceManagerProvider))) {
      await _deactivate();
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
    if (!mounted) return;
    final state = ref.read(sourceManagerProvider);
    _notify(
      state.active.phase == ActiveSourcePhase.idle
          ? '已停用当前音源'
          : state.importError?.message ?? '停用失败',
      isError: state.active.phase != ActiveSourcePhase.idle,
    );
  }

  Future<void> _retry(SourceRecord record) async {
    final manager = ref.read(sourceManagerProvider.notifier).manager;
    final state = ref.read(sourceManagerProvider);
    if (state.active.scriptId == record.id &&
        state.active.phase == ActiveSourcePhase.failed) {
      await manager.retry();
    } else {
      await manager.activate(record);
    }
    if (!mounted) return;
    final active = ref.read(sourceManagerProvider).active;
    if (active.isReady) {
      _notify('「${record.displayName}」已恢复激活');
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
    if (!mounted) return;
    final state = ref.read(sourceManagerProvider);
    _notify(
      state.importError?.message ?? '已删除「${record.displayName}」',
      isError: state.importError != null,
    );
  }

  Future<void> _showLog(SourceRecord record) async {
    final state = ref.read(sourceManagerProvider);
    final isCurrent = state.active.scriptId == record.id;
    final error = isCurrent ? state.active.error : record.error;
    final diagnostics = isCurrent
        ? state.handshakeDiagnostics
        : const <String>[];
    final status = _recordStatus(record, state);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${record.displayName} · 日志'),
        content: SingleChildScrollView(
          child: SelectableText(
            [
              '版本：${record.scriptVersion}',
              '状态：$status',
              '脚本摘要：${record.scriptSha256.substring(0, 8)}',
              if (record.lastCheckedAt != null)
                '最近检查：${record.lastCheckedAt!.toLocal()}',
              if (error != null) '错误代码：${error.code}',
              if (diagnostics.isNotEmpty) ...[
                '握手诊断：已过滤 ${diagnostics.length} 项不支持的声明',
              ],
              if (error == null && diagnostics.isEmpty) '暂无异常诊断记录',
            ].join('\n'),
            style: TextStyle(
              fontSize: 13,
              color: NoraThemeExtension.of(context).textPrimary,
              height: 1.55,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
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
    final state = ref.watch(sourceManagerProvider);
    final settings = ref.watch(settingsProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final catalog = ref.watch(musicPlatformRegistryProvider);
    final atCapacity = state.records.length >= SourceImportQuota.maxRecords;

    return _SourcesScaffold(
      backFallback: widget.backFallback,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NoticeBar(text: '自定义源基于洛雪 JS 协议，运行在受限沙箱中，仅暴露声明的桥接能力。'),
          const SizedBox(height: NoraSpacing.s16),
          const SectionTitle('默认平台'),
          const SizedBox(height: NoraSpacing.s12),
          Padding(
            padding: const EdgeInsets.all(NoraSpacing.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '设置后，发现首页默认展示该平台的推荐歌单与榜单；仍可在发现页搜索框临时切换。',
                  style: TextStyle(
                    fontSize: 12,
                    color: NoraThemeExtension.of(context).textSecondary,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: NoraSpacing.s12),
                _PlatformPicker(
                  selected: settings.defaultPlatform,
                  onChanged: settingsNotifier.setDefaultPlatform,
                ),
              ],
            ),
          ),
          const SizedBox(height: NoraSpacing.s20),
          const SectionTitle('内置平台'),
          const SizedBox(height: NoraSpacing.s12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < _builtInPlatforms.length; i++)
                  _BuiltInPlatformRow(
                    name: _builtInPlatforms[i].$2,
                    code: _builtInPlatforms[i].$1,
                    capabilities: catalog.capabilities(
                      SourceCode(_builtInPlatforms[i].$1),
                    ),
                    showDivider: i < _builtInPlatforms.length - 1,
                  ),
              ],
            ),
          ),
          const SizedBox(height: NoraSpacing.s12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                ToggleRow(
                  title: '自动换源',
                  description: '当前平台失败时尝试其他平台',
                  value: settings.autoSourceSwitchEnabled,
                  enabled: !settings.savingPlaybackSettings,
                  onChanged: settingsNotifier.setAutoSourceSwitchEnabled,
                ),
                ToggleRow(
                  title: '失败继续下一首',
                  value: settings.skipOnPlaybackFailure,
                  enabled: !settings.savingPlaybackSettings,
                  onChanged: settingsNotifier.setSkipOnPlaybackFailure,
                ),
                if (settings.playbackSettingsError case final message?)
                  NoticeBar(kind: NoticeBarKind.warn, text: message),
              ],
            ),
          ),
          const SizedBox(height: NoraSpacing.s20),
          SectionTitle(
            '自定义源',
            trailing: Text(
              '${state.records.length}/${SourceImportQuota.maxRecords}',
              style: TextStyle(
                fontSize: 12,
                color: NoraThemeExtension.of(context).textSecondary,
              ),
            ),
          ),
          const SizedBox(height: NoraSpacing.s12),
          if (state.loading && state.records.isEmpty)
            const PanelCard(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (state.records.isEmpty)
            const _EmptySourcesCard()
          else
            for (final record in state.records)
              Padding(
                key: ValueKey(record.id.value),
                padding: const EdgeInsets.only(bottom: NoraSpacing.s12),
                child: _CustomSourceCard(
                  record: record,
                  state: state,
                  enabled: _isActiveRecord(record, state),
                  busy: state.busy,
                  onToggle: (value) => _toggleRecord(record, value),
                  onRetry: () => _retry(record),
                  onLog: () => _showLog(record),
                  onDelete: () => _delete(record),
                ),
              ),
          if (state.importError != null) ...[
            const SizedBox(height: NoraSpacing.s4),
            _ErrorBanner(message: state.importError!.message),
            const SizedBox(height: NoraSpacing.s12),
          ],
          const SizedBox(height: NoraSpacing.s8),
          _ImportButton(
            onPressed: state.busy || state.loading ? null : _import,
          ),
          const SizedBox(height: 8),
          NoraSecondaryButton(
            key: const ValueKey('import-source-url'),
            label: '从链接导入',
            icon: Icons.link,
            fullWidth: true,
            onPressed: state.busy || state.loading ? null : _importOnline,
          ),
          if (atCapacity)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '名额已满，导入新脚本前请先删除一个已有音源。',
                style: TextStyle(
                  fontSize: 12,
                  color: NoraThemeExtension.of(context).textSecondary,
                ),
              ),
            ),
          const SizedBox(height: NoraSpacing.s12),
          SizedBox(
            width: double.infinity,
            child: Text(
              '最多可导入 ${SourceImportQuota.maxRecords} 个自定义源，当前已用 ${state.records.length} 个',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: NoraThemeExtension.of(context).textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

bool _isActiveRecord(SourceRecord record, SourceManagerState state) =>
    state.active.scriptId == record.id && state.active.isReady;

class _SourcesScaffold extends ConsumerWidget {
  const _SourcesScaffold({required this.backFallback, required this.child});

  final String backFallback;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final ambient = ref.watch(settingsProvider.select((s) => s.ambientEffects));
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          color: ext.backgroundGradient.last,
          gradient: ambient
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: ext.sourceBackgroundGradient,
                )
              : null,
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 18, 16),
                        child: Row(
                          children: [
                            IconButton.outlined(
                              tooltip: '返回',
                              onPressed: () => routeBack(context, backFallback),
                              icon: const Icon(
                                Icons.arrow_back_ios_new,
                                size: 20,
                              ),
                              style: IconButton.styleFrom(
                                foregroundColor: ext.textPrimary,
                                backgroundColor: ext.surface,
                                side: BorderSide(color: ext.border),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(
                                  '音源与插件',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: ext.textPrimary,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          key: const PageStorageKey('sources-list'),
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 88),
                          children: [child],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: 18,
                bottom: 16,
                child: FloatingActionButton(
                  tooltip: 'AI 助手',
                  onPressed: () => context.push('/assistant'),
                  foregroundColor: Colors.white,
                  backgroundColor: ext.sourceActionGradient.first,
                  shape: const CircleBorder(),
                  child: const Icon(Icons.auto_awesome),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportButton extends StatelessWidget {
  const _ImportButton({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: onPressed == null
            ? null
            : LinearGradient(colors: ext.sourceActionGradient),
        color: onPressed == null ? ext.surfaceVariant : null,
        borderRadius: NoraRadii.medium,
      ),
      child: NoraPrimaryButton(
        key: const ValueKey('import-source'),
        label: '导入自定义源',
        icon: Icons.add,
        fullWidth: true,
        onPressed: onPressed,
      ),
    );
  }
}

String _recordStatus(SourceRecord record, SourceManagerState state) {
  if (state.active.scriptId == record.id) {
    return switch (state.active.phase) {
      ActiveSourcePhase.initializing => '激活中',
      ActiveSourcePhase.switching => '切换中',
      ActiveSourcePhase.ready => '就绪',
      ActiveSourcePhase.failed => '激活失败',
      ActiveSourcePhase.idle => '未激活',
    };
  }
  return switch (record.runtimeStatus) {
    SourceRuntimeStatus.imported => '未激活',
    SourceRuntimeStatus.initializing => '未激活',
    SourceRuntimeStatus.ready => '待重新激活',
    SourceRuntimeStatus.failed => '激活失败',
  };
}

List<String> _capabilityLabels(SourceRecord record, SourceManagerState state) {
  if (state.active.scriptId != record.id || !state.active.isReady) {
    return const [];
  }
  final capabilities = state.active.capabilities;
  final qualities = <String>{};
  for (final capability in capabilities.values) {
    qualities.addAll(capability.qualities);
  }
  final labels = [
    for (final platform in _SourcesPageState._builtInPlatforms)
      if (capabilities.containsKey(SourceCode(platform.$1))) platform.$2,
    '播放',
  ];
  if (qualities.any(
    (quality) =>
        quality == 'flac' || quality == 'flac24bit' || quality == 'lossless',
  )) {
    labels.add('无损');
  }
  return labels;
}

class _BuiltInPlatformRow extends StatelessWidget {
  const _BuiltInPlatformRow({
    required this.name,
    required this.code,
    required this.capabilities,
    required this.showDivider,
  });

  final String name;
  final String code;
  final CatalogCapabilities capabilities;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final features = [
      if (capabilities.searchTypes.isNotEmpty) '搜索',
      if (capabilities.recommendedPlaylists || capabilities.playlistTracks)
        '歌单',
      if (capabilities.charts) '排行',
      if (capabilities.lyrics) '歌词',
    ];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: showDivider
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: ext.border)),
            )
          : null,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ext.textPrimary,
                      ),
                    ),
                    _SourceBadge(
                      label: features.isEmpty ? '未接入' : '已接入',
                      color: features.isEmpty
                          ? ext.textSecondary
                          : ext.sourceStatusForeground(ext.success),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '$code · ${features.isEmpty ? '目录能力暂不可用' : features.join(' / ')}',
                  style: TextStyle(
                    fontSize: 12,
                    color: ext.textSecondary,
                    height: 1.35,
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

class _CustomSourceCard extends StatelessWidget {
  const _CustomSourceCard({
    required this.record,
    required this.state,
    required this.enabled,
    required this.busy,
    required this.onToggle,
    required this.onRetry,
    required this.onLog,
    required this.onDelete,
  });

  final SourceRecord record;
  final SourceManagerState state;
  final bool enabled;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onRetry;
  final VoidCallback onLog;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final status = _recordStatus(record, state);
    final isTransitioning =
        state.active.scriptId == record.id && state.active.isTransitioning;
    final isFailed =
        state.active.scriptId == record.id &&
        state.active.phase == ActiveSourcePhase.failed;
    final failed =
        isFailed ||
        (!isTransitioning &&
            !enabled &&
            record.runtimeStatus == SourceRuntimeStatus.failed);
    final labels = _capabilityLabels(record, state);
    final version = record.scriptVersion == SourceRecord.unknownScriptVersion
        ? '版本未知'
        : record.scriptVersion.startsWith('v')
        ? record.scriptVersion
        : 'v${record.scriptVersion}';
    final iconColors = enabled
        ? [ext.accent, ext.accentSecondary]
        : [
            ext.accent.withValues(alpha: 0.8),
            ext.success.withValues(alpha: 0.8),
          ];

    return PanelCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GradientIcon(
                colors: iconColors,
                size: 48,
                radius: 14,
                child: const Icon(
                  Icons.hub_outlined,
                  size: 25,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 7,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          record.displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: ext.textPrimary,
                          ),
                        ),
                        if (enabled)
                          _SourceBadge(
                            label: '已激活',
                            color: ext.sourceStatusForeground(ext.success),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$version · 状态:$status',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: ext.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                toggled: enabled,
                label: enabled
                    ? '停用 ${record.displayName}'
                    : '激活 ${record.displayName}',
                child: Switch(
                  key: ValueKey('source-toggle-${record.id.value}'),
                  value: enabled,
                  onChanged: busy || isTransitioning ? null : onToggle,
                  activeThumbColor: Colors.white,
                  activeTrackColor: ext.accent,
                  inactiveThumbColor: ext.textPrimary,
                  inactiveTrackColor: ext.surfaceVariant,
                  trackOutlineColor: WidgetStatePropertyAll(ext.border),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (isTransitioning) ...[
            const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 10),
          ],
          if (labels.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final label in labels) _CapabilityPill(label: label),
              ],
            ),
          if (failed) ...[
            const SizedBox(height: 10),
            Text(
              '激活失败，可重试或查看诊断日志。',
              style: TextStyle(
                fontSize: 12,
                color: ext.sourceStatusForeground(ext.error),
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SourceAction(
                label: '日志',
                icon: Icons.article_outlined,
                onPressed: onLog,
              ),
              if (failed)
                _SourceAction(
                  label: '重试',
                  icon: Icons.refresh,
                  color: ext.warning,
                  onPressed: busy ? null : onRetry,
                ),
              _SourceAction(
                label: '删除',
                icon: Icons.delete_outline,
                color: ext.error,
                onPressed: busy ? null : onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlatformPicker extends StatelessWidget {
  const _PlatformPicker({required this.selected, required this.onChanged});

  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (code, name) in _SourcesPageState._platforms)
          Semantics(
            selected: selected == code,
            button: true,
            child: Material(
              color: Colors.transparent,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: selected == code
                      ? LinearGradient(colors: ext.sourceActionGradient)
                      : null,
                  color: selected == code ? null : ext.surfaceVariant,
                  borderRadius: NoraRadii.full,
                  border: Border.all(color: ext.border),
                ),
                child: InkWell(
                  onTap: () => onChanged(code),
                  borderRadius: NoraRadii.full,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 56,
                      minHeight: 48,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Text(
                        name,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: selected == code
                              ? Colors.white
                              : ext.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: NoraRadii.full,
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        color: color,
        height: 1.5,
      ),
    ),
  );
}

class _CapabilityPill extends StatelessWidget {
  const _CapabilityPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: ext.surfaceVariant,
        borderRadius: NoraRadii.small,
        border: Border.all(color: ext.border),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: ext.textSecondary),
      ),
    );
  }
}

class _SourceAction extends StatelessWidget {
  const _SourceAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.color,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 17),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: color == null
            ? ext.textPrimary
            : ext.sourceStatusForeground(color!),
        backgroundColor: ext.surfaceVariant,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        side: BorderSide(
          color: (color ?? ext.textSecondary).withValues(alpha: 0.4),
        ),
        shape: const RoundedRectangleBorder(borderRadius: NoraRadii.small),
      ),
    );
  }
}

class _EmptySourcesCard extends StatelessWidget {
  const _EmptySourcesCard();

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return PanelCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          Icon(Icons.hub_outlined, size: 34, color: ext.textSecondary),
          const SizedBox(height: 10),
          Text(
            '尚未导入自定义源',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: ext.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '导入 LX 音源脚本后，可在这里激活并查看运行状态。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: ext.textSecondary,
              height: 1.45,
            ),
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
