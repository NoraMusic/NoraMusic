import 'dart:async';

import 'package:flutter/material.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/features/nas_backup/application/nas_backup.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// NAS 备份设置页：连接配置、目录浏览、自动备份调度与手动备份入口。
class NasBackupPage extends ConsumerStatefulWidget {
  /// 从设置页进入，无需参数；全部状态由 nasBackupProvider 驱动。
  const NasBackupPage({super.key});

  @override
  ConsumerState<NasBackupPage> createState() => _NasBackupPageState();
}

/// 页面状态：编辑中的表单保存在文本控制器里，已保存配置由 nasBackupProvider 提供。
class _NasBackupPageState extends ConsumerState<NasBackupPage> {
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _share;
  late final TextEditingController _root;
  late final TextEditingController _user;
  late final TextEditingController _domain;
  late final TextEditingController _password;
  /// 表单是否已用保存的配置初始化过一次，避免后续状态更新覆盖用户正在输入的内容。
  bool _initialized = false;
  /// 是否处于新增/编辑表单视图（false 时显示已保存连接的摘要卡片）。
  bool _editing = false;
  /// 目录选择器确定的实际 SMB 共享名，保存前必须非空。
  String _remoteShare = '';
  /// 目录浏览器进行中，用于禁用其它操作并显示加载态。
  bool _browsing = false;
  /// 是否隐藏密码明文。
  bool _obscurePassword = true;

  /// 首帧回调里对已保存配置自动做一次连接检查，用户一进页面即可看到连接状态。
  @override
  void initState() {
    super.initState();
    _host = TextEditingController();
    _port = TextEditingController(text: '445');
    _share = TextEditingController();
    _root = TextEditingController(text: 'NoraMusic');
    _user = TextEditingController();
    _domain = TextEditingController();
    _password = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final config = ref.read(nasBackupProvider).config;
      if (config.configured) {
        unawaited(
          ref
              .read(nasBackupProvider.notifier)
              .testConnection()
              .catchError((_) {}),
        );
      }
    });
  }

  @override
  void dispose() {
    for (final controller in [
      _host,
      _port,
      _share,
      _root,
      _user,
      _domain,
      _password,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// 仅首次用已保存配置填充表单；密码从安全存储异步补填，且只在不为空时才写入。
  void _hydrate(NasBackupConfig config) {
    if (_initialized) return;
    _initialized = true;
    _host.text = config.host;
    _port.text = config.port.toString();
    _share.text = config.share;
    _root.text = config.remoteRoot;
    _remoteShare = config.effectiveShare;
    _user.text = config.username;
    _domain.text = config.domain;
    ref.read(nasBackupRepositoryProvider).password().then((value) {
      if (mounted && _password.text.isEmpty) _password.text = value;
    });
  }

  /// 把当前表单内容合成草稿配置；调度类字段沿用已保存值（表单不展示它们）。
  NasBackupConfig _draft(NasBackupConfig current) => current.copyWith(
    host: _host.text,
    port: int.tryParse(_port.text) ?? 445,
    share: _share.text,
    remoteShare: _remoteShare,
    remoteRoot: _root.text,
    username: _user.text,
    domain: _domain.text,
  );

  /// 保存草稿配置；必须先通过目录选择器确定远端共享，保存成功后立即重测连接。
  Future<void> _save() async {
    if (_remoteShare.trim().isEmpty) {
      _message('请先选择 NAS 中的远端目录', error: true);
      return;
    }
    final current = ref.read(nasBackupProvider);
    final config = _draft(current.config);
    try {
      await ref.read(nasBackupProvider.notifier).save(config, _password.text);
      if (mounted) {
        setState(() => _editing = false);
        _message('NAS 连接已保存');
        unawaited(
          ref
              .read(nasBackupProvider.notifier)
              .testConnection()
              .catchError((_) {}),
        );
      }
    } catch (error) {
      if (mounted) _message(nasFailureText(error), error: true);
    }
  }

  /// 用表单草稿（含未保存密码）测试连接，不落盘，通过后才提示可保存。
  Future<void> _test() async {
    if (_remoteShare.trim().isEmpty) {
      _message('请先选择 NAS 中的远端目录', error: true);
      return;
    }
    final config = _draft(ref.read(nasBackupProvider).config);
    try {
      await ref
          .read(nasBackupProvider.notifier)
          .testDraft(config, _password.text);
      if (mounted) _message('连接成功，可以保存此配置');
    } catch (error) {
      if (mounted) _message(nasFailureText(error), error: true);
    }
  }

  /// 打开 SMB 目录浏览器选定远端共享与备份根目录；浏览使用表单草稿凭据，无需先保存。
  Future<void> _pickRemoteDirectory() async {
    final draft = _draft(ref.read(nasBackupProvider).config);
    if (draft.host.trim().isEmpty ||
        draft.username.trim().isEmpty ||
        _password.text.isEmpty) {
      _message('请先填写 NAS 地址、用户名和密码', error: true);
      return;
    }
    setState(() => _browsing = true);
    try {
      final controller = ref.read(nasBackupProvider.notifier);
      final shares = await controller.browseShares(draft, _password.text);
      if (!mounted) return;
      if (shares.isEmpty) {
        _message('账号没有可浏览的 NAS 共享目录', error: true);
        return;
      }
      final selection = await showDialog<_NasDirectorySelection>(
        context: context,
        builder: (_) => _NasDirectoryPickerDialog(
          shares: shares,
          initialShare: _remoteShare,
          initialPath: _root.text,
          listDirectories: (share, path) => controller.browseDirectories(
            draft,
            _password.text,
            share: share,
            path: path,
          ),
        ),
      );
      if (!mounted || selection == null) return;
      setState(() {
        _remoteShare = selection.share;
        _root.text = selection.path;
      });
    } catch (error) {
      if (mounted) _message(nasFailureText(error), error: true);
    } finally {
      if (mounted) setState(() => _browsing = false);
    }
  }

  /// 摘要卡片上的“重新检查连接”：用已保存的配置与密码重测。
  Future<void> _checkSavedConnection() async {
    try {
      await ref.read(nasBackupProvider.notifier).testConnection();
    } catch (error) {
      if (mounted) _message(nasFailureText(error), error: true);
    }
  }

  /// 触发一次手动备份；进度由 provider 状态驱动，结果统一用 SnackBar 提示。
  Future<void> _backup() async {
    try {
      await ref.read(nasBackupProvider.notifier).backup();
      if (mounted) _message('NAS 备份完成');
    } catch (error) {
      if (mounted) _message(nasFailureText(error), error: true);
    }
  }

  /// 选择每天自动备份的时间并立即保存配置（会同步刷新 WorkManager 调度）。
  Future<void> _pickDailyBackupTime() async {
    final config = ref.read(nasBackupProvider).config;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: config.dailyBackupHour,
        minute: config.dailyBackupMinute,
      ),
      helpText: '选择每天自动备份时间',
    );
    if (!mounted || picked == null) return;
    try {
      await ref
          .read(nasBackupProvider.notifier)
          .save(
            config.copyWith(
              dailyBackupHour: picked.hour,
              dailyBackupMinute: picked.minute,
            ),
            _password.text,
          );
    } catch (error) {
      if (mounted) _message(nasFailureText(error), error: true);
    }
  }

  String _formatBackupTime(BuildContext context, int hour, int minute) =>
      TimeOfDay(hour: hour, minute: minute).format(context);

  /// 统一的 SnackBar 提示；error 为 true 时用错误色背景。
  void _message(String value, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  /// 连接检查、备份执行或目录浏览进行中，禁用写操作避免并发冲突。
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(nasBackupProvider);
    _hydrate(state.config);
    final busy =
        state.connectionStatus == NasConnectionStatus.checking ||
        state.status == NasBackupStatus.running ||
        _browsing;
    final configured = state.config.configured;
    final tokens = NoraTokens.of(context);
    return SubPageScaffold.task(
      title: 'NAS 备份',
      bottomPadding: 48,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoticeBar(
            icon: Icons.info_outline,
            text: isIOS
                ? '可手动备份本机音频和独立歌词。相同内容会跳过，内容变化会保留旧版本后再同步。'
                : '只上传下载目录中的音乐和独立歌词。相同内容会跳过，内容变化会保留旧版本后再同步。',
          ),
          const SizedBox(height: 6),
          if (configured && !_editing)
            _connectionRecord(state, busy)
          else
            _connectionEditor(busy),
          if (!isIOS) ...[
            const SettingsSectionHeader('自动备份'),
            SettingsGroupCard(
              dividerIndent: 16,
              margin: EdgeInsets.zero,
              children: [
                ToggleRow(
                  title: '局域网自动备份',
                  description: configured
                      ? '连接到 NAS 后按所选周期运行增量备份'
                      : '先保存并测试 NAS 配置',
                  value: state.config.autoBackup,
                  enabled: configured && !_editing && !busy,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  onChanged: (value) async {
                    final next = state.config.copyWith(autoBackup: value);
                    await ref
                        .read(nasBackupProvider.notifier)
                        .save(next, _password.text);
                  },
                ),
                if (state.config.autoBackup)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '备份周期',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: configured && !_editing && !busy
                                ? tokens.colors.textPrimary
                                : tokens.colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '系统会在满足网络和充电条件后的下一个周期执行，时间可能受系统调度影响',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ChipSelector<NasBackupInterval>(
                          options: [
                            for (final interval in NasBackupInterval.values)
                              (interval, interval.label),
                          ],
                          selected: state.config.backupInterval,
                          enabled: configured && !_editing && !busy,
                          onChanged: (interval) async {
                            await ref
                                .read(nasBackupProvider.notifier)
                                .save(
                                  state.config.copyWith(backupInterval: interval),
                                  _password.text,
                                );
                          },
                        ),
                        if (state.config.backupInterval ==
                            NasBackupInterval.daily)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: Icon(
                              Icons.schedule_outlined,
                              color: configured && !_editing && !busy
                                  ? tokens.colors.accent
                                  : tokens.colors.textSecondary,
                            ),
                            title: const Text('每天执行时间'),
                            subtitle: const Text('系统会尽量在这个时间附近开始备份'),
                            trailing: TextButton(
                              onPressed: configured && !_editing && !busy
                                  ? _pickDailyBackupTime
                                  : null,
                              child: Text(
                                _formatBackupTime(
                                  context,
                                  state.config.dailyBackupHour,
                                  state.config.dailyBackupMinute,
                                ),
                              ),
                            ),
                            onTap: configured && !_editing && !busy
                                ? _pickDailyBackupTime
                                : null,
                          ),
                      ],
                    ),
                  ),
                ToggleRow(
                  title: '仅充电时运行',
                  description: '避免大文件备份消耗电量',
                  value: state.config.requireCharging,
                  enabled: configured && !_editing && !busy,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  onChanged: (value) async {
                    await ref
                        .read(nasBackupProvider.notifier)
                        .save(
                          state.config.copyWith(requireCharging: value),
                          _password.text,
                        );
                  },
                ),
                ToggleRow(
                  title: '仅 Wi-Fi / 不限流量网络',
                  description: '实际执行前仍会验证 NAS 是否在当前局域网可达',
                  value: state.config.requireUnmetered,
                  enabled: configured && !_editing && !busy,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  onChanged: (value) async {
                    await ref
                        .read(nasBackupProvider.notifier)
                        .save(
                          state.config.copyWith(requireUnmetered: value),
                          _password.text,
                        );
                  },
                ),
              ],
            ),
          ],
          const SettingsSectionHeader('立即备份'),
          PanelCard(
            padding: const EdgeInsets.all(14),
            hoverable: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.status == NasBackupStatus.running) ...[
                  Semantics(
                    label: 'NAS 备份进度',
                    value: state.progress == null
                        ? '正在扫描'
                        : '${(state.progress! * 100).round()}%',
                    child: ProgressLine(value: state.progress),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${state.filesDone}/${state.filesTotal} 个文件 · ${_size(state.bytesDone)} / ${_size(state.bytesTotal)}',
                  ),
                  if (state.currentFile != null)
                    Text(
                      state.currentFile!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: tokens.colors.textSecondary),
                    ),
                  const SizedBox(height: 12),
                  NoraSecondaryButton(
                    label: '取消备份',
                    icon: Icons.close,
                    fullWidth: true,
                    onPressed: () =>
                        ref.read(nasBackupProvider.notifier).cancel(),
                  ),
                ] else ...[
                  Row(
                    children: [
                      StatusDot(
                        color: !configured
                            ? tokens.colors.textTertiary
                            : state.status == NasBackupStatus.failed
                            ? tokens.colors.danger
                            : state.connectionStatus ==
                                  NasConnectionStatus.connected
                            ? tokens.colors.success
                            : tokens.colors.warning,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _statusText(state),
                          style: tokens.typo.bodyStrong.copyWith(
                            color: tokens.colors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (state.lastSuccessAt != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '最近成功：${state.lastSuccessAt!.toLocal()}',
                      style: tokens.typo.caption.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                  if (state.filesSkipped > 0)
                    Text('已跳过 ${state.filesSkipped} 个远端已有文件'),
                  if (state.filesVersioned > 0)
                    Text('已保留 ${state.filesVersioned} 个远端旧版本'),
                  if (state.lastError != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      state.lastError!,
                      style: TextStyle(color: tokens.colors.danger),
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
                NoraPrimaryButton(
                  label: '立即备份',
                  icon: Icons.cloud_upload_outlined,
                  fullWidth: true,
                  loading: state.status == NasBackupStatus.running,
                  onPressed:
                      !configured ||
                          busy ||
                          state.connectionStatus !=
                              NasConnectionStatus.connected
                      ? null
                      : _backup,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// iOS Inset-Grouped 表单单行：固定 92px 左侧标签 + 12px 间距 + 无框透明输入区，所有行严格竖直对齐。
  Widget _groupedInputRow({
    required TextEditingController controller,
    required String label,
    required String hint,
    TextInputType? keyboard,
    bool obscureText = false,
    Widget? trailing,
  }) {
    final tokens = NoraTokens.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            SizedBox(
              width: 92,
              child: Text(
                label,
                style: tokens.typo.body.copyWith(
                  color: tokens.colors.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: controller,
                keyboardType: keyboard,
                obscureText: obscureText,
                autocorrect: false,
                style: tokens.typo.body.copyWith(
                  color: tokens.colors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: tokens.typo.body.copyWith(
                    color: tokens.colors.textTertiary,
                  ),
                  filled: false,
                  isCollapsed: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing],
          ],
        ),
      ),
    );
  }

  /// 与表单行严格对齐的整行可点击远端目录选择器。
  Widget _remoteDirectoryRow(bool busy) {
    final tokens = NoraTokens.of(context);
    final hasShare = _remoteShare.trim().isNotEmpty;
    final displayPath = _root.text.trim().isEmpty ? '共享根目录' : _root.text.trim();
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: busy ? null : _pickRemoteDirectory,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                SizedBox(
                  width: 92,
                  child: Text(
                    '远端目录',
                    style: tokens.typo.body.copyWith(
                      color: tokens.colors.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      hasShare ? '$_remoteShare / $displayPath' : '点击选择共享目录',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.body.copyWith(
                        color: hasShare
                            ? tokens.colors.textPrimary
                            : tokens.colors.textTertiary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (_browsing)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: tokens.colors.textTertiary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 新增/编辑 NAS 连接的表单；采用单张分组液态玻璃表格 + 底部并排操作按钮。
  Widget _connectionEditor(bool busy) {
    final tokens = NoraTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeader(_editing ? '编辑 NAS 连接' : '添加 NAS 连接'),
        SettingsGroupCard(
          dividerIndent: 16,
          margin: EdgeInsets.zero,
          children: [
            _groupedInputRow(
              controller: _host,
              label: '服务器地址',
              hint: '192.168.1.20 或 nas.local',
              keyboard: TextInputType.url,
            ),
            _groupedInputRow(
              controller: _port,
              label: '端口',
              hint: '445',
              keyboard: TextInputType.number,
            ),
            _groupedInputRow(
              controller: _user,
              label: '用户名',
              hint: 'SMB 登录账号',
            ),
            _groupedInputRow(
              controller: _password,
              label: '密码',
              hint: '仅保存在本机安全存储',
              obscureText: _obscurePassword,
              trailing: IconButton(
                tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                padding: EdgeInsets.zero,
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                  color: tokens.colors.textTertiary,
                ),
              ),
            ),
            _groupedInputRow(
              controller: _domain,
              label: '域 / 工作组',
              hint: '可选，默认留空',
            ),
            _groupedInputRow(
              controller: _share,
              label: '连接备注',
              hint: '可选，如：家庭音乐 NAS',
            ),
            _remoteDirectoryRow(busy),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: NoraSecondaryButton(
                label: '测试连接',
                icon: Icons.network_check,
                onPressed: busy ? null : _test,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: NoraPrimaryButton(
                label: '保存连接',
                icon: Icons.save_outlined,
                onPressed: busy ? null : _save,
              ),
            ),
          ],
        ),
        if (_editing) ...[
          const SizedBox(height: 8),
          NoraSecondaryButton(
            label: '取消编辑',
            fullWidth: true,
            onPressed: busy ? null : () => setState(() => _editing = false),
          ),
        ],
      ],
    );
  }

  /// 已保存连接的摘要卡片：连接状态、检查时间与“重新检查”入口。
  Widget _connectionRecord(NasBackupState state, bool busy) {
    final tokens = NoraTokens.of(context);
    final connectionColor = switch (state.connectionStatus) {
      NasConnectionStatus.connected => tokens.colors.success,
      NasConnectionStatus.permissionDenied => tokens.colors.danger,
      NasConnectionStatus.disconnected => tokens.colors.danger,
      NasConnectionStatus.checking => tokens.colors.warning,
      NasConnectionStatus.unknown => tokens.colors.textSecondary,
    };
    final connectionText = switch (state.connectionStatus) {
      NasConnectionStatus.connected => '连接正常',
      NasConnectionStatus.permissionDenied => '已连接，但目标目录无写权限',
      NasConnectionStatus.disconnected => '连接不可用',
      NasConnectionStatus.checking => '正在检查连接…',
      NasConnectionStatus.unknown => '等待检查',
    };
    final config = state.config;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsSectionHeader('已保存的 NAS'),
        PanelCard(
          padding: const EdgeInsets.all(14),
          hoverable: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  GradientIcon(
                    colors: [tokens.colors.accent, tokens.colors.accent],
                    child: const Icon(
                      Icons.storage_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          config.share.trim().isEmpty ? 'NAS 备份' : config.share,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: tokens.colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${config.host}:${config.port} · '
                          '${config.effectiveShare} / '
                          '${config.remoteRoot.isEmpty ? '共享根目录' : config.remoteRoot}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: tokens.colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '编辑连接',
                    onPressed: busy
                        ? null
                        : () => setState(() => _editing = true),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  StatusDot(color: connectionColor),
                  const SizedBox(width: 8),
                  Text(
                    connectionText,
                    style: TextStyle(
                      color: connectionColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (state.lastConnectionCheckAt != null)
                    Text(
                      '检查于 ${_formatTime(state.lastConnectionCheckAt!)}',
                      style: TextStyle(color: tokens.colors.textSecondary),
                    ),
                ],
              ),
              if (state.connectionError != null) ...[
                const SizedBox(height: 8),
                Text(
                  state.connectionError!,
                  style: TextStyle(color: tokens.colors.danger),
                ),
              ],
              const SizedBox(height: 14),
              NoraSecondaryButton(
                label: '重新检查连接',
                icon: Icons.refresh,
                fullWidth: true,
                onPressed: busy ? null : _checkSavedConnection,
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  /// 备份状态到展示文案的映射。
  String _statusText(NasBackupState state) => switch (state.status) {
    NasBackupStatus.unconfigured => '尚未配置 NAS',
    NasBackupStatus.idle => '准备就绪',
    NasBackupStatus.testing => '正在测试连接…',
    NasBackupStatus.waiting => '等待局域网和充电条件',
    NasBackupStatus.running => '正在备份…',
    NasBackupStatus.completed => '上次备份已完成',
    NasBackupStatus.failed => '上次备份失败',
  };

  /// 把字节数格式化为 KB/MB，供进度文案使用。
  String _size(int value) {
    if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(1)} KB';
    return '${(value / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

/// 目录选择对话框的返回结果：选定的共享与共享内相对路径。
final class _NasDirectorySelection {
  /// 构造选择结果；path 为空表示选择共享根目录。
  const _NasDirectorySelection(this.share, this.path);

  final String share;
  final String path;
}

/// 两步式 SMB 目录选择对话框：先选共享，再逐级浏览子目录并确认选择。
class _NasDirectoryPickerDialog extends StatefulWidget {
  /// initialShare/initialPath 用于恢复上次已选的位置。
  const _NasDirectoryPickerDialog({
    required this.shares,
    required this.listDirectories,
    this.initialShare,
    this.initialPath = '',
  });

  final List<String> shares;
  final String? initialShare;
  final String initialPath;
  final Future<List<String>> Function(String share, String path)
  listDirectories;

  @override
  State<_NasDirectoryPickerDialog> createState() =>
      _NasDirectoryPickerDialogState();
}

/// 目录浏览对话框状态：当前共享、路径、子目录列表与加载/错误态。
class _NasDirectoryPickerDialogState extends State<_NasDirectoryPickerDialog> {
  String? _share;
  String _path = '';
  List<String> _folders = const [];
  String? _error;
  bool _loading = false;

  /// 已选共享仍在列表中时直接恢复到上次的目录层级，而不是重新从共享列表开始。
  @override
  void initState() {
    super.initState();
    final initial = widget.initialShare;
    if (initial != null && widget.shares.contains(initial)) {
      _share = initial;
      _path = _normalize(widget.initialPath);
      _load(_path);
    }
  }

  /// 把外部传入的路径整理为共享内的 POSIX 相对路径（去斜杠、统一分隔符）。
  String _normalize(String value) => value
      .trim()
      .replaceAll('\\', '/')
      .split('/')
      .where((part) => part.isNotEmpty)
      .join('/');

  /// 拉取指定路径的子目录；成功后才提交路径，保证浏览失败时仍停在原层级。
  Future<void> _load(String path) async {
    final share = _share;
    if (share == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final folders = await widget.listDirectories(share, path);
      if (!mounted) return;
      setState(() {
        _path = path;
        _folders = folders;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = nasFailureText(error);
      });
    }
  }

  /// 切换共享后回到该共享根目录重新浏览。
  void _selectShare(String share) {
    setState(() {
      _share = share;
      _path = '';
      _folders = const [];
      _error = null;
    });
    _load('');
  }

  String _join(String first, String second) =>
      [first, second].where((part) => part.isNotEmpty).join('/');

  String _parent(String path) {
    final parts = path.split('/').where((part) => part.isNotEmpty).toList();
    return parts.length <= 1
        ? ''
        : parts.sublist(0, parts.length - 1).join('/');
  }

  @override
  Widget build(BuildContext context) => NoraGlassDialog(
    title: Text(_share == null ? '选择 NAS 目录' : '选择远端目录'),
    content: SizedBox(
      width: 420,
      child: _share == null ? _shareList() : _directoryList(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('取消'),
      ),
      if (_share != null)
        FilledButton(
          onPressed: _loading
              ? null
              : () =>
                    Navigator.of(context)
                        .pop(_NasDirectorySelection(_share!, _path)),
          child: const Text('选择此目录'),
        ),
    ],
  );

  /// 第一步：展示可浏览的 SMB 共享列表。
  Widget _shareList() => ListView.separated(
    shrinkWrap: true,
    itemCount: widget.shares.length,
    separatorBuilder: (_, _) => const Divider(height: 1),
    itemBuilder: (context, index) {
      final share = widget.shares[index];
      return ListTile(
        minTileHeight: 52,
        leading: const Icon(Icons.storage_outlined),
        title: Text(share),
        subtitle: const Text('SMB 共享'),
        onTap: () => _selectShare(share),
      );
    },
  );

  /// 第二步：展示当前共享内的目录层级，支持返回上一级；空目录时提示可直接选择当前目录。
  Widget _directoryList() {
    final share = _share!;
    final tokens = NoraThemeTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$share${_path.isEmpty ? '' : '/$_path'}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (_path.isNotEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 48,
            leading: const Icon(Icons.arrow_upward_outlined),
            title: const Text('返回上一级'),
            onTap: _loading ? null : () => _load(_parent(_path)),
          ),
        if (_loading && _folders.isNotEmpty)
          LinearProgressIndicator(minHeight: tokens.space.xxs),
        Flexible(
          child: NoraSkeletonTransition(
            loading: _loading && _folders.isEmpty,
            skeleton: const SingleChildScrollView(
              child: SettingsListSkeleton(
                padding: EdgeInsets.zero,
                widthFactors: [0.62],
                label: '加载远端目录',
              ),
            ),
            child: _error != null
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  )
                : _folders.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text('此目录下没有子目录，可以直接选择当前目录。'),
                  )
                : SizedBox(
                    height: 260,
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _folders.length,
                      itemBuilder: (_, index) {
                        final folder = _folders[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          minTileHeight: 48,
                          leading: const Icon(Icons.folder_outlined),
                          title: Text(folder),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: _loading
                              ? null
                              : () => _load(_join(_path, folder)),
                        );
                      },
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
