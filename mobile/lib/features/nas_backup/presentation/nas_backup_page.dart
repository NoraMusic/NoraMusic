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
      if (mounted) _message('NAS 配置已保存');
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

  Future<void> _backup() async {
    try {
      await ref.read(nasBackupProvider.notifier).backup();
      if (mounted) _message('NAS 备份完成');
    } catch (error) {
      if (mounted) _message(nasFailureText(error), error: true);
    }
  }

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
        state.status == NasBackupStatus.testing ||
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
            text: '只上传下载目录中的音乐和独立歌词，不会删除 NAS 上已有文件。封面随音频标签一起备份。',
          ),
          const SizedBox(height: 16),
          const SectionTitle('NAS 目标'),
          const SizedBox(height: 8),
          PanelCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                _field(
                  _host,
                  '地址',
                  '例如 192.168.1.20',
                  keyboard: TextInputType.url,
                ),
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
                        label: '保存配置',
                        icon: Icons.save_outlined,
                        onPressed: busy ? null : _save,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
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
                      ? '连接到 NAS 且充电时运行增量备份'
                      : '先保存并测试 NAS 配置',
                  value: state.config.autoBackup,
                  enabled: configured && !busy,
                  onChanged: (value) async {
                    final next = state.config.copyWith(autoBackup: value);
                    await ref
                        .read(nasBackupProvider.notifier)
                        .save(next, _password.text);
                  },
                ),
                ToggleRow(
                  title: '仅充电时运行',
                  description: '避免大文件备份消耗电量',
                  value: state.config.requireCharging,
                  enabled: configured && !busy,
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
                  enabled: configured && !busy,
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
                  onPressed: !configured || busy ? null : _backup,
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
