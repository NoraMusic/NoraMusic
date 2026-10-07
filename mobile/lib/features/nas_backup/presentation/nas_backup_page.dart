import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/features/nas_backup/application/nas_backup.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class NasBackupPage extends ConsumerStatefulWidget {
  const NasBackupPage({super.key});

  @override
  ConsumerState<NasBackupPage> createState() => _NasBackupPageState();
}

class _NasBackupPageState extends ConsumerState<NasBackupPage> {
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _share;
  late final TextEditingController _root;
  late final TextEditingController _user;
  late final TextEditingController _domain;
  late final TextEditingController _password;
  bool _initialized = false;
  bool _editing = false;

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

  void _hydrate(NasBackupConfig config) {
    if (_initialized) return;
    _initialized = true;
    _host.text = config.host;
    _port.text = config.port.toString();
    _share.text = config.share;
    _root.text = config.remoteRoot;
    _user.text = config.username;
    _domain.text = config.domain;
    ref.read(nasBackupRepositoryProvider).password().then((value) {
      if (mounted && _password.text.isEmpty) _password.text = value;
    });
  }

  NasBackupConfig _draft(NasBackupConfig current) => current.copyWith(
    host: _host.text,
    port: int.tryParse(_port.text) ?? 445,
    share: _share.text,
    remoteRoot: _root.text,
    username: _user.text,
    domain: _domain.text,
  );

  Future<void> _save() async {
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

  Future<void> _test() async {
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

  Future<void> _checkSavedConnection() async {
    try {
      await ref.read(nasBackupProvider.notifier).testConnection();
    } catch (error) {
      if (mounted) _message(nasFailureText(error), error: true);
    }
  }

  Future<void> _backup() async {
    try {
      await ref.read(nasBackupProvider.notifier).backup();
      if (mounted) _message('NAS 备份完成');
    } catch (error) {
      if (mounted) _message(nasFailureText(error), error: true);
    }
  }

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

  void _message(String value, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(nasBackupProvider);
    _hydrate(state.config);
    final busy =
        state.connectionStatus == NasConnectionStatus.checking ||
        state.status == NasBackupStatus.running;
    final configured = state.config.configured;
    final tokens = NoraTokens.of(context);
    return SubPageScaffold(
      title: 'NAS 备份',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoticeBar(
            icon: Icons.info_outline,
            text: '只上传下载目录中的音乐和独立歌词。相同内容会跳过，内容变化会保留旧版本后再同步。',
          ),
          const SizedBox(height: 16),
          if (configured && !_editing)
            _connectionRecord(state, busy)
          else
            _connectionEditor(busy),
          const SizedBox(height: 18),
          const SectionTitle('自动备份'),
          const SizedBox(height: 8),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                ToggleRow(
                  title: '局域网自动备份',
                  description: configured
                      ? '连接到 NAS 后按所选周期运行增量备份'
                      : '先保存并测试 NAS 配置',
                  value: state.config.autoBackup,
                  enabled: configured && !_editing && !busy,
                  onChanged: (value) async {
                    final next = state.config.copyWith(autoBackup: value);
                    await ref
                        .read(nasBackupProvider.notifier)
                        .save(next, _password.text);
                  },
                ),
                if (state.config.autoBackup) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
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
                                  state.config.copyWith(
                                    backupInterval: interval,
                                  ),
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
                ],
                ToggleRow(
                  title: '仅充电时运行',
                  description: '避免大文件备份消耗电量',
                  value: state.config.requireCharging,
                  enabled: configured && !_editing && !busy,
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
          ),
          const SizedBox(height: 18),
          const SectionTitle('立即备份'),
          const SizedBox(height: 8),
          PanelCard(
            padding: const EdgeInsets.all(14),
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
                  Text(_statusText(state)),
                  if (state.lastSuccessAt != null)
                    Text('最近成功：${state.lastSuccessAt!.toLocal()}'),
                  if (state.filesSkipped > 0)
                    Text('已跳过 ${state.filesSkipped} 个远端已有文件'),
                  if (state.filesVersioned > 0)
                    Text('已保留 ${state.filesVersioned} 个远端旧版本'),
                  if (state.lastError != null)
                    Text(
                      state.lastError!,
                      style: TextStyle(color: tokens.colors.danger),
                    ),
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

  Widget _field(
    TextEditingController controller,
    String label,
    String hint, {
    TextInputType? keyboard,
  }) => TextField(
    controller: controller,
    keyboardType: keyboard,
    autocorrect: false,
    decoration: InputDecoration(labelText: label, hintText: hint),
  );

  Widget _connectionEditor(bool busy) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(_editing ? '编辑 NAS 连接' : '添加 NAS 连接'),
      const SizedBox(height: 8),
      PanelCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            _field(_host, '地址', '例如 192.168.1.20', keyboard: TextInputType.url),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _field(
                    _port,
                    '端口',
                    '445',
                    keyboard: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: _field(_share, '共享名', 'Music')),
              ],
            ),
            const SizedBox(height: 10),
            _field(_root, '远端目录', 'NoraMusic'),
            const SizedBox(height: 10),
            _field(_user, '用户名', 'NAS 用户名'),
            const SizedBox(height: 10),
            _field(_domain, '域（可选）', 'WORKGROUP'),
            const SizedBox(height: 10),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: '密码',
                hintText: '密码只保存在本机安全存储',
              ),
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
                const SizedBox(width: 10),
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
        ),
      ),
    ],
  );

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
        const SectionTitle('已保存的 NAS'),
        const SizedBox(height: 8),
        PanelCard(
          padding: const EdgeInsets.all(14),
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
                          config.share,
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
                          '${config.host}:${config.port} · ${config.remoteRoot}',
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

  String _statusText(NasBackupState state) => switch (state.status) {
    NasBackupStatus.unconfigured => '尚未配置 NAS',
    NasBackupStatus.idle => '准备就绪',
    NasBackupStatus.testing => '正在测试连接…',
    NasBackupStatus.waiting => '等待局域网和充电条件',
    NasBackupStatus.running => '正在备份…',
    NasBackupStatus.completed => '上次备份已完成',
    NasBackupStatus.failed => '上次备份失败',
  };

  String _size(int value) {
    if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(1)} KB';
    return '${(value / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}
