import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/services/source_import_quota.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_state.dart';
import 'package:noramusic/features/sources/presentation/source_diagnostics_page.dart';
import 'package:noramusic/features/sources/presentation/source_update_dialog.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 音源与插件管理页。
///
/// 页面按原型分为说明、默认平台、内置平台和自定义源四个区域；
/// 自定义源卡片仍直接绑定真实的导入、激活、停用、重试和删除流程。
class SourcesPage extends ConsumerStatefulWidget {
  /// [backFallback] 为无上级路由时的返回兜底路径。
  const SourcesPage({super.key, this.backFallback = '/settings'});

  final String backFallback;

  @override
  ConsumerState<SourcesPage> createState() => _SourcesPageState();
}

/// 音源管理页状态：承载导入、激活、停用、重试、删除等用户操作与反馈。
class _SourcesPageState extends ConsumerState<SourcesPage> {
  bool _savingTestScript = false;

  /// 全部可选平台（含聚合），用于默认平台宫格。
  static const _platforms = [
    ('agg', '聚合'),
    ('kw', '酷我'),
    ('kg', '酷狗'),
    ('tx', 'QQ'),
    ('wy', '网易'),
    ('mg', '咪咕'),
    ('qs', '汽水'),
  ];

  /// 内置平台列表，用于音源能力标签的展示顺序。
  static const _builtInPlatforms = [
    ('kw', '酷我'),
    ('kg', '酷狗'),
    ('tx', 'QQ'),
    ('wy', '网易'),
    ('mg', '咪咕'),
    ('qs', '汽水'),
  ];

  /// 走本地文件选择导入脚本，并按结果提示。
  Future<void> _import() async {
    final manager = ref.read(sourceManagerProvider.notifier).manager;
    final result = await manager.importScript();
    await _showImportResult(result);
  }

  Future<void> _saveTestScript() async {
    if (_savingTestScript) return;
    setState(() => _savingTestScript = true);
    try {
      final sample = await ref.read(iosLxTestScriptProvider.future);
      final path = await saveIosLxTestScript(sample.bytes);
      if (mounted && path != null) _notify('测试脚本已存储，选择该文件导入并启用');
    } catch (_) {
      if (mounted) _notify('测试脚本存储失败', isError: true);
    } finally {
      if (mounted) setState(() => _savingTestScript = false);
    }
  }

  Future<void> _playTestTrack() async {
    await ref.read(playerProvider.notifier).playCatalogTrack(iosLxTestTrack);
    if (mounted) context.push('/player');
  }

  /// 先弹输入框收集 HTTPS 地址，再在线导入；失败时补充展示管理页错误。
  Future<void> _importOnline() async {
    var input = '';
    final address = await showDialog<String>(
      context: context,
      builder: (context) => NoraGlassDialog(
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

  /// 按导入状态提示成功 / 重复 / 拒绝；需要确认时进入同名替换确认流程。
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

  /// 同名不同哈希冲突时二次确认：同意则提交替换，否则取消并清理暂存文件。
  Future<void> _confirmReplacement(SourceImportResult result) async {
    final manager = ref.read(sourceManagerProvider.notifier).manager;
    final conflictName = result.conflict?.displayName ?? '同名音源';
    final newName = result.draft?.displayName ?? '新脚本';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => NoraGlassDialog(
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
    if (ok != true) {
      await manager.cancelPendingReplacement(result);
      return;
    }
    final replacement = await manager.confirmPendingReplacement(result);
    if (!mounted) return;
    final state = manager.state;
    if (replacement == null) {
      _notify(state.importError?.message ?? '替换音源未完成，请重试', isError: true);
    } else if (state.active.scriptId != replacement.id) {
      _notify('已替换音源');
    } else if (state.active.isReady) {
      _notify('已替换并启用音源');
    } else {
      _notify(state.active.error?.message ?? '已替换音源，启用失败', isError: true);
    }
  }

  /// 开关切换：打开即激活该记录，关闭且确为当前激活源时停用。
  Future<void> _toggleRecord(SourceRecord record, bool enabled) async {
    if (enabled) {
      await _activate(record);
    } else if (_isActiveRecord(record, ref.read(sourceManagerProvider))) {
      await _deactivate();
    }
  }

  /// 激活指定记录，握手结束后按最终状态提示。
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

  /// 停用当前音源；未回到 idle 视为失败并展示错误。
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

  /// 重试失败音源：当前激活且 failed 的记录走 retry（保留恢复语义），
  /// 其余记录直接重新激活。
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

  /// 二次确认后删除记录及其脚本文件（激活中的会先停用）。
  Future<void> _delete(SourceRecord record) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => NoraGlassDialog(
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

  /// 打开该音源的诊断日志弹层。
  Future<void> _showLog(SourceRecord record) =>
      showSourceDiagnostics(context, record: record);

  /// 浮动 SnackBar 提示；错误用 danger 色，先隐藏旧提示避免堆叠。
  void _notify(String message, {bool isError = false}) {
    if (!mounted) return;
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? tokens.colors.danger : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(sourceManagerProvider);
    final settings = ref.watch(settingsProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final atCapacity = state.records.length >= SourceImportQuota.maxRecords;
    final tokens = NoraThemeTokens.of(context);
    final testScript = isIOS && iosMockCatalogEnabled
        ? ref.watch(iosLxTestScriptProvider).asData?.value
        : null;

    return SubPageScaffold(
      title: '音源与插件',
      backFallback: widget.backFallback,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('默认平台'),
          SizedBox(height: tokens.space.sm),
          PanelCard(
            hoverable: false,
            padding: const EdgeInsets.all(12),
            child: _PlatformCompactGrid(
              selected: settings.defaultPlatform,
              onChanged: settingsNotifier.setDefaultPlatform,
            ),
          ),
          if (!isIOS) ...[
            const SizedBox(height: 18),
            const SectionTitle('播放策略'),
            const SizedBox(height: 10),
            PanelCard(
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
          ],
          const SizedBox(height: 18),
          SectionTitle(
            '自定义源',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${state.records.length}/${SourceImportQuota.maxRecords}',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.colors.textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  key: const ValueKey('source-diagnostics'),
                  onTap: () => showSourceDiagnostics(context),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.article_outlined,
                        size: 14,
                        color: tokens.colors.textSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '全部日志',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          NoraSkeletonTransition(
            loading: state.loading && state.records.isEmpty,
            skeleton: CardListSkeleton(
              rowCount: 2,
              leadingSize: tokens.heights.touchTarget,
              trailing: true,
              actionCount: 2,
            ),
            child: state.records.isEmpty
                ? const _EmptySourcesCard()
                : Column(
                    children: [
                      for (final record in state.records)
                        Padding(
                          key: ValueKey(record.id.value),
                          padding: EdgeInsets.only(bottom: tokens.space.md),
                          child: _CustomSourceCard(
                            record: record,
                            state: state,
                            enabled: _isActiveRecord(record, state),
                            busy: state.busy,
                            updateNotice: state.updateNotices[record.id],
                            onToggle: (value) => _toggleRecord(record, value),
                            onRetry: () => _retry(record),
                            onLog: () => _showLog(record),
                            onUpdate: () {
                              final notice = state.updateNotices[record.id];
                              if (notice != null) {
                                showSourceUpdateDialog(
                                  context: context,
                                  ref: ref,
                                  notice: notice,
                                );
                              } else {
                                _notify('当前已是最新版本');
                              }
                            },
                            onDelete: () => _delete(record),
                          ),
                        ),
                    ],
                  ),
          ),
          if (state.importError != null) ...[
            SizedBox(height: tokens.space.xs),
            _ErrorBanner(message: state.importError!.message),
            SizedBox(height: tokens.space.md),
          ],
          SizedBox(height: tokens.space.sm),
          _ImportButton(
            onPressed: state.busy || state.loading || _savingTestScript
                ? null
                : _import,
          ),
          if (!isIOS) ...[
            const SizedBox(height: 8),
            NoraSecondaryButton(
              key: const ValueKey('import-source-url'),
              label: '从链接导入',
              icon: Icons.link,
              fullWidth: true,
              onPressed: state.busy || state.loading ? null : _importOnline,
            ),
          ],
          if (testScript != null) ...[
            SizedBox(height: tokens.space.md),
            NoraSecondaryButton(
              label: '保存测试脚本到文件',
              icon: Icons.save_alt_rounded,
              fullWidth: true,
              onPressed: state.busy || _savingTestScript
                  ? null
                  : _saveTestScript,
            ),
            SizedBox(height: tokens.space.sm),
            NoraSecondaryButton(
              label: '播放洛雪测试曲',
              icon: Icons.play_arrow_rounded,
              fullWidth: true,
              onPressed:
                  state.active.isReady &&
                      state.active.scriptSha256 == testScript.hash
                  ? _playTestTrack
                  : null,
            ),
          ],
          if (atCapacity)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '名额已满，导入新脚本前请先删除一个已有音源。',
                style: TextStyle(
                  fontSize: 12,
                  color: NoraThemeTokens.of(context).colors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 判断记录是否为当前已就绪的激活源（数据库投影不算激活）。
bool _isActiveRecord(SourceRecord record, SourceManagerState state) =>
    state.active.scriptId == record.id && state.active.isReady;

/// 主导入按钮：可用时带 accent 渐变底，禁用时退为灰底。
class _ImportButton extends StatelessWidget {
  const _ImportButton({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return NoraPrimaryButton(
      key: const ValueKey('import-source'),
      label: '导入自定义源',
      icon: Icons.add,
      fullWidth: true,
      onPressed: onPressed,
    );
  }
}

/// 记录的状态文案：优先展示运行时真相；数据库里的 `ready` 在进程
/// 重启后只代表上一代次成功，故显示为"待重新激活"。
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

/// 生成能力标签：仅就绪激活源展示，含支持的平台、播放与无损标记。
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

/// 自定义源卡片：展示名称、版本、状态与能力标签，
/// 提供激活开关、重试、日志和删除入口。
class _CustomSourceCard extends StatelessWidget {
  const _CustomSourceCard({
    required this.record,
    required this.state,
    required this.enabled,
    required this.busy,
    this.updateNotice,
    required this.onToggle,
    required this.onRetry,
    required this.onLog,
    this.onUpdate,
    required this.onDelete,
  });

  final SourceRecord record;
  final SourceManagerState state;
  final bool enabled;
  final bool busy;
  final SourceUpdateNotice? updateNotice;
  final ValueChanged<bool> onToggle;
  final VoidCallback onRetry;
  final VoidCallback onLog;
  final VoidCallback? onUpdate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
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
    final hasLossless = labels.contains('无损');
    final platformNames = [
      for (final label in labels)
        if (label != '播放' && label != '无损') label,
    ];
    final version = record.scriptVersion == SourceRecord.unknownScriptVersion
        ? '版本未知'
        : record.scriptVersion.startsWith('v')
        ? record.scriptVersion
        : 'v${record.scriptVersion}';
    final statusDotColor = enabled
        ? tokens.colors.success
        : failed
        ? tokens.colors.danger
        : tokens.colors.textTertiary;

    return PanelCard(
      hoverable: false,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (enabled)
                GradientIcon(
                  colors: [tokens.colors.accent, tokens.colors.accent],
                  size: 42,
                  radius: 12,
                  child: const Icon(
                    Icons.hub_outlined,
                    size: 22,
                    color: Colors.white,
                  ),
                )
              else
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: tokens.colors.surfaceSunken,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.hub_outlined,
                    size: 22,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.bodyStrong.copyWith(
                        fontSize: 14.5,
                        color: tokens.colors.textPrimary,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: statusDotColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '$version · $status',
                              style: tokens.typo.caption.copyWith(
                                color: failed
                                    ? tokens.colors.danger
                                    : tokens.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        if (updateNotice != null)
                          _SourceBadge(
                            label: '有新版本',
                            color: tokens.colors.accent,
                          ),
                      ],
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
                  activeTrackColor: tokens.colors.accent,
                  inactiveThumbColor: tokens.colors.textPrimary,
                  inactiveTrackColor: tokens.colors.surfaceVariant,
                  trackOutlineColor: WidgetStatePropertyAll(
                    tokens.colors.hairline,
                  ),
                ),
              ),
            ],
          ),
          if (isTransitioning) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (platformNames.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    platformNames.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typo.caption.copyWith(
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ),
                if (hasLossless) ...[
                  const SizedBox(width: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.colors.accentSubtle,
                      borderRadius: tokens.shape.rPill,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      child: Text(
                        '无损',
                        style: tokens.typo.label.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (failed) ...[
            const SizedBox(height: 8),
            Text(
              '激活失败，可重试或查看日志',
              style: tokens.typo.caption.copyWith(color: tokens.colors.danger),
            ),
          ],
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Divider(height: 1, color: tokens.colors.hairline),
          ),
          Row(
            children: [
              _SourceAction(
                label: '日志',
                icon: Icons.article_outlined,
                onPressed: onLog,
              ),
              if (updateNotice != null) ...[
                const SizedBox(width: 8),
                _SourceAction(
                  label: '升级',
                  icon: Icons.system_update_alt_rounded,
                  color: tokens.colors.accent,
                  onPressed: busy ? null : onUpdate,
                ),
              ] else if (enabled) ...[
                const SizedBox(width: 8),
                _SourceAction(
                  label: '检查更新',
                  icon: Icons.system_update_alt_rounded,
                  onPressed: busy || isTransitioning ? null : onUpdate,
                ),
              ],
              if (failed) ...[
                const SizedBox(width: 8),
                _SourceAction(
                  label: '重试',
                  icon: Icons.refresh,
                  color: tokens.colors.warning,
                  onPressed: busy ? null : onRetry,
                ),
              ],
              const Spacer(),
              _SourceAction(
                label: '删除',
                icon: Icons.delete_outline,
                color: tokens.colors.danger,
                onPressed: busy ? null : onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 默认平台紧凑 4 列网格：两行一屏展示全部 7 个平台，无需横向滚动。
class _PlatformCompactGrid extends StatelessWidget {
  const _PlatformCompactGrid({
    required this.selected,
    required this.onChanged,
  });

  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    const platforms = _SourcesPageState._platforms;
    const cols = 4;
    final rows = <Widget>[];
    for (var i = 0; i < platforms.length; i += cols) {
      if (i > 0) rows.add(const SizedBox(height: 8));
      rows.add(
        Row(
          children: [
            for (var j = 0; j < cols; j++) ...[
              if (j > 0) const SizedBox(width: 8),
              Expanded(
                child: i + j < platforms.length
                    ? _PlatformChip(
                        code: platforms[i + j].$1,
                        name: platforms[i + j].$2,
                        selected: selected == platforms[i + j].$1,
                        onTap: () => onChanged(platforms[i + j].$1),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}

/// 单个默认平台胶囊：彩色平台 Logo + 平台名，等宽居中展示。
class _PlatformChip extends StatelessWidget {
  const _PlatformChip({
    required this.code,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String code;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final accent = tokens.colors.accent;
    return Semantics(
      selected: selected,
      button: true,
      label: name,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.12)
                : tokens.colors.surfaceVariant.withValues(alpha: 0.60),
            borderRadius: tokens.shape.rPill,
            border: Border.all(
              color: selected ? accent : tokens.colors.hairline,
              width: selected ? 1.2 : 0.8,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SourceLogo(code: code, size: 18),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typo.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? accent : tokens.colors.textPrimary,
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

/// 淡色描边的小徽标，如"已激活"。
class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: NoraThemeTokens.of(context).shape.rPill,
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

/// 卡片底部的描边操作按钮，可按语义自定义边框颜色。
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
    return NoraGlassPillButton(
      label: label,
      icon: icon,
      iconSize: 16,
      height: 42,
      danger: color != null,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      onTap: onPressed,
    );
  }
}

/// 空状态卡片：引导用户导入首个 LX 音源脚本。
class _EmptySourcesCard extends StatelessWidget {
  const _EmptySourcesCard();

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return PanelCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          Icon(
            Icons.hub_outlined,
            size: 34,
            color: tokens.colors.textSecondary,
          ),
          const SizedBox(height: 10),
          Text(
            '尚未导入自定义源',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: tokens.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '导入 LX 音源脚本后，可在这里激活并查看运行状态。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: tokens.colors.textSecondary,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

/// 导入 / 操作错误的红色横幅提示。
class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.colors.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(tokens.shape.sm),
        border: Border.all(color: tokens.colors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 16, color: tokens.colors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12,
                color: tokens.colors.danger,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
