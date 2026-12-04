import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/core/services/download_progress.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/sync_service.dart';
import 'package:noramusic/data/cloud/backup_repository.dart';
import 'package:noramusic/data/services/update_repository.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/designsystem/download_progress_panel.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/features/cloud/presentation/action_page.dart';
import 'package:noramusic/features/cloud/presentation/playlist_editor.dart';
import 'package:noramusic/features/profile/presentation/nickname_edit_sheet.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_picker_sheet.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_widget.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 云服务子页面的分区枚举，决定 CloudPage 渲染哪一块表单区域。
enum CloudSection { account, server, playlists, backup, update, diagnostics }

/// 云服务设置页宿主：账号、服务器、云歌单与同步、备份、更新、诊断共用一个页面，按分区切换内容。
class CloudPage extends ConsumerStatefulWidget {
  /// section 指定当前展示的云服务分区。
  const CloudPage({super.key, required this.section});
  final CloudSection section;
  @override
  ConsumerState<CloudPage> createState() => _CloudPageState();
}

/// 云服务页状态：持有各分区的数据快照与输入控制器；
/// 所有网络操作都经由 ActionPageState.run，保证同一时刻只有一个任务在执行。
class _CloudPageState extends ActionPageState<CloudPage> {
  final url = TextEditingController();
  String serverScheme = 'https';
  final email = TextEditingController();
  final password = TextEditingController();
  final invite = TextEditingController();
  bool register = false;
  bool replace = false;
  late final CloudRepository cloud;
  late final BackupRepository backups;
  List<Map<String, dynamic>> playlists = [];
  List<Map<String, dynamic>> conflicts = [];
  List<Map<String, dynamic>> remoteBackups = [];
  bool _readingRemoteBackups = false;
  List<Map<String, dynamic>> localPlaylists = [];
  Map<String, dynamic>? update;
  Map<String, dynamic>? report;
  BackupDocument? document;

  /// 待恢复备份的来源说明（本机文件或云端记录），用于确认卡片文案。
  String documentSource = '本机备份文件';
  Map<String, int>? preview;
  String? packagePath;
  String? localVersion;
  String? localAbi;
  String? _partition;
  DownloadProgress? _downloadProgress;
  List<SourceDiagnosticEntry> _sourceDiagnosticEntries = const [];

  /// 服务器分区的最近一次连接探测结果，仅对探测时的那个地址有效；
  /// 地址或协议一变即作废，并按地址键持久化，重启后回到同一地址可复用。
  ProbeResult? _probe;

  /// _probe 是否对应“已保存”的地址；false 表示探测通过但当前地址尚未保存。
  bool _probeSaved = false;
  static const _probeBucket = 'server-probe';
  static const _probeKey = 'last';

  /// 比较两个服务器地址是否等价：忽略首尾空白、结尾斜杠与大小写差异。
  static bool _sameAddress(String a, String b) {
    String norm(String v) => v.trim().replaceAll(RegExp(r'/+$'), '').toLowerCase();
    return norm(a) == norm(b);
  }

  /// 首帧之后等待云仓库就绪再按分区加载：服务器分区回填去掉协议头的地址并恢复
  /// 本机保存的连接探测结果；账号分区预取三行的状态副文案；备份分区直接拉取云端
  /// 记录；更新分区读取本机版本与 ABI。歌单与冲突在所有分区统一 reload。
  @override
  void initState() {
    super.initState();
    cloud = ref.read(cloudRepositoryProvider);
    backups = BackupRepository(cloud);
    cloud.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        run((call) async {
          await call.wait(cloud.ready);
          call.check();
          if (widget.section == CloudSection.server) {
            final base = cloud.base;
            if (base != null) {
              setState(() => serverScheme = base.scheme);
              url.text = base.toString().replaceFirst(
                RegExp(r'^https?://'),
                '',
              );
            }
            await _restoreProbe();
          } else {
            url.text = cloud.base?.toString() ?? '';
          }
          await reload(call);
          // 备份分区进入即加载云端备份记录，不要求用户再点一次“刷新”。
          if (widget.section == CloudSection.backup && cloud.loggedIn) {
            await loadRemoteBackups(call);
          }
          // 账号页三行的状态副文案（连接状态、最近同步、最近备份）在此预取。
          // 失败只留空，不在账号页弹错误，用户进入对应子页时才看到可读失败原因。
          if (widget.section == CloudSection.account && cloud.loggedIn) {
            await _loadAccountOverview(call);
          }
          if (widget.section == CloudSection.update) {
            final info = await UpdateRepository(cloud).appInfo(call);
            call.check();
            localVersion = info['version'] as String?;
            localAbi = info['abi'] as String?;
          }
        });
      }
    });
  }

  /// 云分区（服务器+账号）变化时，旧分区上的列表、冲突与报告全部作废清空，
  /// 防止把上一个账号的数据展示到新账号下；数据由用户操作重新加载。
  void _changed() {
    if (!mounted) return;
    setState(() {
      if (_partition != cloud.partition) {
        _partition = cloud.partition;
        playlists = [];
        conflicts = [];
        remoteBackups = [];
        report = null;
        update = null;
        packagePath = null;
        _lastBackupAt = null;
        _linkedProbe = null;
      }
    });
  }

  /// 重新拉取本地歌单、云端歌单与待处理同步冲突。
  /// 先记录 generation，await 之后校验：期间若切换了账号或服务器，丢弃这批过期结果，
  /// 避免把旧分区的数据写进新分区的界面（云同步冲突防护）。
  Future<void> reload(ServiceCall call) async {
    final generation = cloud.generation;
    final local = await cloud.localPlaylists();
    final lists = cloud.loggedIn
        ? await cloud.playlists()
        : <Map<String, dynamic>>[];
    final pending = cloud.loggedIn
        ? await cloud.conflicts()
        : <Map<String, dynamic>>[];
    call.check();
    cloud.checkGeneration(generation);
    if (!mounted) return;
    setState(() {
      localPlaylists = local;
      playlists = lists;
      conflicts = pending;
    });
  }

  /// 读取上次保存的连接探测结果；仅当它记录的是当前这个地址时才复用，
  /// 避免把旧地址的“已连接”状态显示成新地址的状态。
  Future<void> _restoreProbe() async {
    final saved = await cloud.store.get(_probeBucket, _probeKey);
    if (saved == null || !mounted) return;
    final restored = ProbeResult.fromJson(saved);
    if (restored == null || !_sameAddress(restored.address, serverAddress)) {
      return;
    }
    setState(() {
      _probe = restored;
      _probeSaved =
          cloud.base != null && _sameAddress(cloud.base.toString(), serverAddress);
    });
  }

  /// 探测成功后落盘，重启应用后回到同一地址仍能看到连接耗时。
  Future<void> _saveProbe(ProbeResult result) =>
      cloud.store.put(_probeBucket, _probeKey, result.toJson());

  /// 地址或协议一变就作废探测结果，避免把旧地址的连接状态展示成新地址的。
  void _invalidateProbe() {
    _probe = null;
    _probeSaved = false;
  }

  /// 账号页「云备份」行的最近备份时间，取云端最新一条备份记录。
  DateTime? _lastBackupAt;

  /// 账号页「云服务器」行的连接状态：当前已保存地址存在成功探测记录时非空。
  ProbeResult? _linkedProbe;

  /// 账号页「云服务器」行右侧状态：已保存地址且本机存过该地址的成功探测结果时
  /// 显示绿色「已连接」，只配置未验证时显示「已配置」，未配置时显示「未配置」。
  Widget _serverRowStatus() {
    if (cloud.base == null) {
      return const NoraBadge('未配置', kind: NoraBadgeKind.blocked);
    }
    if (_linkedProbe != null) {
      return const NoraBadge('已连接', kind: NoraBadgeKind.ok);
    }
    return const NoraBadge('已配置', kind: NoraBadgeKind.plan);
  }

  /// 账号页三行的状态副文案预取：先看本地是否存有过当前地址的成功探测记录，
  /// 再取云端最新备份时间。任一失败都只留空，不弹错误。
  Future<void> _loadAccountOverview(ServiceCall call) async {
    await _loadLinkedProbe();
    try {
      await _loadLastBackupTime(call);
    } catch (_) {
      // 预取失败不影响账号页可用性。
    }
  }

  /// 读取本地落盘的连接探测结果；仅当它记录的正是当前已保存地址时才算“已连接”。
  Future<void> _loadLinkedProbe() async {
    final base = cloud.base;
    if (base == null) return;
    final saved = await cloud.store.get(_probeBucket, _probeKey);
    if (saved == null || !mounted) return;
    final restored = ProbeResult.fromJson(saved);
    if (restored == null) return;
    if (!_sameAddress(restored.address, base.toString())) return;
    setState(() => _linkedProbe = restored);
  }

  /// 预取云端最新备份时间，仅用于账号页副文案；失败由调用方吞掉，
  /// 不在账号页显示错误，用户进备份页时才看到可读失败原因。
  Future<void> _loadLastBackupTime(ServiceCall call) async {
    final generation = cloud.generation;
    final rows = (await cloud.request('GET', ['backup'], call) as List)
        .map(object)
        .toList();
    call.check();
    cloud.checkGeneration(generation);
    if (!mounted) return;
    // 服务端按 createdAt 倒序返回，取第一条即最新备份。
    final newest = (rows.firstOrNull?['createdAt'] as num?)?.toInt();
    if (newest == null) return;
    setState(() => _lastBackupAt = DateTime.fromMillisecondsSinceEpoch(newest));
  }

  /// 云端备份记录加载；失败时保留已有列表并给出可读提示。
  Future<void> loadRemoteBackups(ServiceCall call) async {
    final generation = cloud.generation;
    setState(() => _readingRemoteBackups = true);
    try {
      final result = (await cloud.request('GET', ['backup'], call) as List)
          .map(object)
          .toList();
      call.check();
      cloud.checkGeneration(generation);
      if (!mounted) return;
      setState(() => remoteBackups = result);
    } finally {
      if (mounted) setState(() => _readingRemoteBackups = false);
    }
  }

  /// 表单输入框的统一外观：浅灰底、12px 圆角、约 48px 高，
  /// 边框按 focus/error 三态取 token 色。协议下拉与地址输入共用。
  InputDecoration _fieldDecoration(String label, {String? hint}) {
    final tokens = NoraTokens.of(context);
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: tokens.shape.rSm,
      borderSide: BorderSide(color: color),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: tokens.colors.surfaceVariant,
      isDense: true,
      contentPadding: const EdgeInsets.fromLTRB(12, 15, 12, 15),
      labelStyle: TextStyle(color: tokens.colors.textSecondary),
      hintStyle: TextStyle(color: tokens.colors.textSecondary),
      border: border(tokens.colors.hairlineStrong),
      enabledBorder: border(tokens.colors.hairlineStrong),
      focusedBorder: border(tokens.colors.accent),
      errorBorder: border(tokens.colors.danger),
      focusedErrorBorder: border(tokens.colors.danger),
    );
  }

  /// 本地时间格式化为 yyyy-MM-dd HH:mm:ss，用于同步时间与备份记录时间；
  /// 直出 DateTime 会带上微秒小数，可读性差。
  String _fullTime(DateTime value) {
    final local = value.toLocal();
    String part(int v) => '$v'.padLeft(2, '0');
    return '${local.year}-${part(local.month)}-${part(local.day)} '
        '${part(local.hour)}:${part(local.minute)}:${part(local.second)}';
  }

  /// 相对时间：用于账号页云服务行的最近同步时间，避免次要位置占用过长文本。
  String _relativeTime(DateTime value) {
    final local = value.toLocal();
    final now = DateTime.now();
    final diff = now.difference(value);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    String part(int v) => '$v'.padLeft(2, '0');
    if (diff.inDays == 1) {
      return '昨天 ${part(local.hour)}:${part(local.minute)}';
    }
    return '${part(local.month)}-${part(local.day)}';
  }

  /// 字节数到 KB/MB 的可读文案。
  String _sizeLabel(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  /// 移除仓库监听并释放输入控制器，避免监听器泄漏到已销毁的页面。
  @override
  void dispose() {
    cloud.removeListener(_changed);
    for (final c in [url, email, password, invite]) {
      c.dispose();
    }
    super.dispose();
  }

  /// 生成接入统一 run 生命周期的操作按钮：有任务进行时禁用，防止并发操作。
  Widget button(
    String label,
    Future<void> Function(ServiceCall) fn, {
    IconData? icon,
    Duration timeout = const Duration(seconds: 30),
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: NoraGlassPillButton(
      label: label,
      icon: icon ?? Icons.check,
      selected: true,
      fullWidth: true,
      height: 46,
      onTap: busy ? null : () => run(fn, timeout: timeout),
    ),
  );

  /// 在通用操作状态区下方追加更新包的下载进度面板。
  @override
  Widget actionStatus() => Column(
    children: [
      super.actionStatus(),
      if (_downloadProgress != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DownloadProgressPanel(progress: _downloadProgress!),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.section) {
      CloudSection.account => '账号',
      CloudSection.server => '云服务器',
      CloudSection.playlists => '云歌单与同步',
      CloudSection.backup => '云备份',
      CloudSection.update => '更新',
      CloudSection.diagnostics => '维护诊断',
    };
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        actionStatus(),
        ...switch (widget.section) {
          CloudSection.account => accountWidgets(),
          CloudSection.server => serverWidgets(),
          CloudSection.playlists => playlistWidgets(),
          CloudSection.backup => backupWidgets(),
          CloudSection.update => updateWidgets(),
          CloudSection.diagnostics => diagnosticWidgets(),
        },
      ],
    );
    // 账号与三个云服务子页挂在根导航器上、已经脱离底部 Tab 壳层，因此用任务页
    // 样式（40px 白色圆形返回 + 18px 加粗居中标题 + 收小的底部留白）；
    // 更新与维护诊断仍在设置壳层内，保留默认样式以避让悬浮导航条。
    return switch (widget.section) {
      CloudSection.account ||
      CloudSection.server ||
      CloudSection.playlists ||
      CloudSection.backup => SubPageScaffold.task(
        title: title,
        backFallback: '/profile',
        child: body,
      ),
      CloudSection.update ||
      CloudSection.diagnostics => SubPageScaffold(
        title: title,
        backFallback: '/profile',
        child: body,
      ),
    };
  }

  /// 账号角色到中文称谓；服务端只返回 user/admin，其余按普通用户展示。
  String get _roleLabel =>
      cloud.account?['role'] == 'admin' ? '管理员' : '普通用户';

  /// 服务端返回的邮箱原值；缺失时为空串，界面据此隐藏邮箱行。
  String get _displayEmail => cloud.account?['email'] as String? ?? '';

  /// 展示昵称：优先服务端 nickname 字段，未设置时回退邮箱用户名部分。
  String get _displayName => cloud.displayName;

  /// 账号分区：已登录显示身份卡与退出登录；未登录提供登录/注册（注册需邀请码），
  /// 登录成功后清空敏感输入并立即同步、刷新歌单列表。
  List<Widget> accountWidgets() => [
    if (cloud.loggedIn) ...[
      PanelCard(
        child: Row(
          children: [
            Semantics(
              button: true,
              label: '更换头像',
              child: Tooltip(
                message: '更换头像',
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      showUserAvatarPickerSheet(context);
                    },
                    child: SizedBox.square(
                      dimension: 56,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const ExcludeSemantics(
                            child: UserAvatarWidget(size: 56),
                          ),
                          PositionedDirectional(
                            bottom: -2,
                            end: -2,
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: NoraTokens.of(context).colors.surface,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: NoraTokens.of(context)
                                      .colors
                                      .textTertiary
                                      .withValues(alpha: 0.28),
                                ),
                              ),
                              child: Icon(
                                Icons.photo_camera_outlined,
                                size: 12,
                                color: NoraTokens.of(context)
                                    .colors
                                    .textPrimary,
                                applyTextScaling: false,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Semantics(
                          button: true,
                          label: '修改昵称',
                          child: Tooltip(
                            message: '修改昵称',
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                key: const ValueKey('account-edit-nickname'),
                                borderRadius: BorderRadius.circular(
                                  NoraTokens.of(context).shape.sm,
                                ),
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  showNicknameEditSheet(context);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                    horizontal: 2,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          _displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                            color: NoraTokens.of(
                                              context,
                                            ).colors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Icon(
                                        Icons.edit_outlined,
                                        size: 16,
                                        color: NoraTokens.of(
                                          context,
                                        ).colors.textTertiary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      NoraBadge(_roleLabel, kind: NoraBadgeKind.plan),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_displayEmail.isNotEmpty)
                    _EmailRow(email: _displayEmail),
                ],
              ),
            ),
          ],
        ),
      ),
    ] else ...[
      PanelCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('登录')),
                ButtonSegment(value: true, label: Text('注册')),
              ],
              selected: {register},
              onSelectionChanged: busy
                  ? null
                  : (v) => setState(() => register = v.single),
            ),
            serviceField(email, '邮箱'),
            serviceField(password, '密码', secret: true),
            if (register) serviceField(invite, '邀请码', secret: true),
            // 登录/注册是本分区唯一主按钮。
            NoraPrimaryButton(
              label: register ? '注册' : '登录',
              icon: Icons.login,
              fullWidth: true,
              loading: busy,
              onPressed: busy
                  ? null
                  : () => run((call) async {
                      await cloud.authenticate(
                        email.text,
                        password.text,
                        call,
                        invite: register ? invite.text : null,
                      );
                      call.check();
                      password.clear();
                      invite.clear();
                      await cloud.synchronize(call);
                      await reload(call);
                    }),
            ),
          ],
        ),
      ),
    ],
    if (cloud.loggedIn || isIOS) ...[
      const SizedBox(height: 20),
      const _GroupLabel('云端服务'),
      const SizedBox(height: 10),
      PanelCard(
        padding: EdgeInsets.zero,
        hoverable: false,
        child: Column(
          children: [
            _CloudRow(
              icon: Icons.cloud_outlined,
              tint: const Color(0xFF2F80ED),
              title: '云服务器',
              subtitle: cloud.base?.host ?? '未配置',
              trailing: _serverRowStatus(),
              onTap: () => context.push('/account/server'),
            ),
            if (cloud.loggedIn) ...[
              _RowDivider(),
              Consumer(
                builder: (context, ref, _) {
                  final state = ref.watch(syncNotifierProvider);
                  return _CloudRow(
                    icon: Icons.sync,
                    tint: const Color(0xFF7C3AED),
                    title: '云歌单与同步',
                    subtitle: '自动同步歌单与收藏',
                    trailing: _MutedTime(
                      state.lastSyncedAt == null
                          ? '未同步'
                          : _relativeTime(state.lastSyncedAt!),
                    ),
                    onTap: () => context.push('/account/sync'),
                  );
                },
              ),
            ],
            _RowDivider(),
            _CloudRow(
              icon: Icons.backup_outlined,
              tint: const Color(0xFF059669),
              title: '云备份',
              subtitle: '导出与恢复歌单备份',
              trailing: cloud.loggedIn
                  ? _MutedTime(
                      _lastBackupAt == null
                          ? '未备份'
                          : _relativeTime(_lastBackupAt!),
                    )
                  : null,
              onTap: () => context.push('/account/backup'),
            ),
          ],
        ),
      ),
    ],
    // 退出登录降级为页面最底部的白底红字卡片按钮，并强制二次确认。
    if (cloud.loggedIn) const SizedBox(height: 28),
    if (cloud.loggedIn)
      _DangerCardButton(
        icon: Icons.logout,
        label: '退出登录',
        enabled: !busy,
        onTap: () => run((call) async {
          if (!await confirm(
            '退出登录',
            '退出后将暂停云端歌单同步，本地缓存歌曲不受影响。确定要退出吗？',
          )) {
            return;
          }
          final revoked = await cloud.logout();
          call.check();
          message = revoked ? '已退出登录' : '已在本机退出；远端会话未确认撤销';
        }),
      ),
  ];

  /// 拼出完整服务器地址；协议单独选择，输入框只保存"域名+路径"部分。
  String get serverAddress => '$serverScheme://${url.text.trim()}';

  /// 服务器分区：地址输入与测试/保存/清除。"测试连接"仅探测不落库，
  /// 并记录往返耗时用于连接状态徽章；HTTP 为明文连接，给出安全提醒；
  /// 清除配置是危险操作，降级为底部白底红字卡片并强制二次确认。
  List<Widget> serverWidgets() => [
    PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '服务器地址',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: NoraTokens.of(context).colors.textPrimary,
                  ),
                ),
              ),
              _ServerStatusBadge(probe: _probe, saved: _probeSaved),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              SizedBox(
                width: 110,
                child: DropdownButtonFormField<String>(
                  key: ValueKey(serverScheme),
                  initialValue: serverScheme,
                  isExpanded: true,
                  decoration: _fieldDecoration('协议'),
                  items: const [
                    DropdownMenuItem(value: 'https', child: Text('HTTPS')),
                    DropdownMenuItem(value: 'http', child: Text('HTTP')),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() {
                            serverScheme = value!;
                            _invalidateProbe();
                          }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: url,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  onChanged: (_) => setState(_invalidateProbe),
                  decoration: _fieldDecoration(
                    '域名或地址',
                    hint: 'example.com:8080/noramusic',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            url.text.trim().isEmpty
                ? '完整地址：未填写'
                : '完整地址：$serverAddress',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: NoraTokens.of(context).colors.textSecondary,
            ),
          ),
          if (serverScheme == 'http') ...[
            const SizedBox(height: 10),
            const NoticeBar(
              kind: NoticeBarKind.warn,
              text: 'HTTP 为明文连接，账号和数据可能被他人读取。',
            ),
          ],
          const SizedBox(height: 16),
          // 保存服务器是本分区唯一主按钮；测试连接降级为浅粉底红字次按钮。
          NoraPrimaryButton(
            label: '保存服务器',
            icon: Icons.save_outlined,
            fullWidth: true,
            loading: busy,
            // 纯品牌红，不使用渐变。
            gradientColors: [
              NoraTokens.of(context).colors.accent,
              NoraTokens.of(context).colors.accent,
            ],
            onPressed: busy
                ? null
                : () => run((call) async {
                      final savedAddress = serverAddress;
                      await cloud.configure(savedAddress);
                      call.check();
                      // 保存的正是探测通过的那个地址时，状态徽章继续显示已连接。
                      setState(() => _probeSaved =
                          _probe != null &&
                              _sameAddress(_probe!.address, savedAddress));
                      message = '配置已保存';
                    }),
          ),
          const SizedBox(height: 10),
          _SoftPillButton(
            icon: Icons.network_check,
            label: '测试连接',
            enabled: !busy,
            onTap: () => run((call) async {
              final probedAddress = serverAddress;
              final started = DateTime.now();
              final result = await cloud.probe(probedAddress, call);
              call.check();
              final probe = ProbeResult(
                address: probedAddress,
                apiVersion: result['apiVersion'] as String? ?? 'v1',
                latencyMs: DateTime.now().difference(started).inMilliseconds,
                at: DateTime.now(),
              );
              setState(() {
                _probe = probe;
                // 探测的地址若正是当前已保存的配置，则展示为“已连接 · Nms”，
                // 否则标注为未保存，避免把探测成功误读成正在使用该服务器。
                _probeSaved =
                    cloud.base != null &&
                    _sameAddress(cloud.base.toString(), probedAddress);
              });
              unawaited(_saveProbe(probe));
              message = _probeSaved ? '连接成功' : '连接成功（尚未保存）';
            }),
          ),
        ],
      ),
    ),
    const SizedBox(height: 28),
    _DangerCardButton(
      icon: Icons.delete_outline,
      label: '清除配置',
      enabled: !busy,
      onTap: () => run((call) async {
        if (!await confirm(
          '清除服务器配置',
          '清除后将断开与自定义云服务器的连接，但不会删除本机歌单。确定要清除吗？',
        )) {
          return;
        }
        await cloud.configure('');
        call.check();
        url.clear();
        _invalidateProbe();
        await cloud.store.remove(_probeBucket, _probeKey);
        message = '云配置已清除，本地音乐数据保留';
      }),
    ),
  ];

  /// 打开歌单编辑器并保存结果。弹窗期间同样校验取消信号与 generation，
  /// 防止导航取消或账号切换后把编辑结果写入错误分区。
  /// local 为 true 只存本地；否则写入待同步队列，由同步服务上传。
  Future<void> editPlaylist(
    ServiceCall call, {
    Map<String, dynamic>? item,
    bool local = false,
  }) async {
    final generation = cloud.generation;
    final value = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => PlaylistEditor(playlist: item),
    );
    call.check();
    cloud.checkGeneration(generation);
    if (value == null) return;
    if (local) {
      await cloud.saveLocalPlaylist(value);
    } else {
      await cloud.savePlaylist(value);
    }
    await reload(call);
    message = local ? '已保存到本地' : '已保存到本地，等待同步';
  }

  /// 同步状态到徽章文案与色调；错误码不再直出，改为可读文案。
  (String, NoraBadgeKind) _syncBadge(SyncSettings state, bool busy) =>
      switch (state.status) {
        SyncStatus.disconnected => ('未配置服务器', NoraBadgeKind.blocked),
        SyncStatus.waitingLogin => ('未登录', NoraBadgeKind.blocked),
        SyncStatus.waitingNetwork => ('等待网络', NoraBadgeKind.dev),
        SyncStatus.syncing => ('同步中…', NoraBadgeKind.plan),
        SyncStatus.synced => ('已同步', NoraBadgeKind.ok),
        SyncStatus.failed => (
          busy ? '同步中…' : '同步未成功',
          busy ? NoraBadgeKind.plan : NoraBadgeKind.blocked,
        ),
      };

  /// 同步分区：卡片 1 为开关与状态看板（含待处理量与唯一主按钮「立即同步」），
  /// 卡片 2 为结构化隐私说明，卡片 3 收纳降级后的次要/危险操作，均需二次确认。
  List<Widget> playlistWidgets() => [
    Consumer(
      builder: (context, ref, _) {
        final state = ref.watch(syncNotifierProvider);
        final sync = ref.read(syncNotifierProvider.notifier);
        final tokens = NoraTokens.of(context);
        final (badgeText, badgeKind) = _syncBadge(state, busy);
        return PanelCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ToggleRow(
                title: '开启云同步',
                description: '关闭后仍保留本地数据，重新开启会补传期间产生的内容。',
                value: state.enabled,
                enabled: !busy,
                onChanged: (value) => sync.setEnabled(value),
              ),
              const SizedBox(height: 6),
              _CardDivider(),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    '当前状态',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  NoraBadge(badgeText, kind: badgeKind),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    '最近同步',
                    style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                  ),
                  const Spacer(),
                  Text(
                    state.lastSyncedAt == null
                        ? '尚未同步'
                        : _fullTime(state.lastSyncedAt!),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                ],
              ),
              if (state.lastErrorCode != null) ...[
                const SizedBox(height: 10),
                // 失败原因用可读文案，不直出原始错误码。
                NoticeBar(
                  kind: NoticeBarKind.warn,
                  text: '上次同步未完成：${failureText(ServiceFailure(state.lastErrorCode!))}',
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _MetricBlock(
                      value: state.pendingOperations,
                      label: '待同步内容',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricBlock(
                      value: state.pendingEvents,
                      label: '待上传听歌事件',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // 立即同步是本分区唯一主按钮。
              NoraPrimaryButton(
                label: busy ? '同步中…' : '立即同步',
                icon: Icons.sync,
                fullWidth: true,
                loading: busy,
                gradientColors: [tokens.colors.accent, tokens.colors.accent],
                onPressed: busy ? null : () => run((_) => sync.synchronize()),
              ),
            ],
          ),
        );
      },
    ),
    const SizedBox(height: 14),
    PanelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ScopeRow(
            icon: Icons.check,
            color: NoraTokens.of(context).colors.success,
            title: '同步内容',
            detail: '收藏、关注、歌单、最近播放、用户设置及听歌行为。播放队列按设备分别备份，每台设备只恢复自己的记录。',
          ),
          const SizedBox(height: 14),
          _CardDivider(),
          const SizedBox(height: 14),
          _ScopeRow(
            icon: Icons.lock,
            color: NoraTokens.of(context).colors.textSecondary,
            title: '仅存本地（不上传）',
            detail: '启动自动播放开关、搜索原文、密码、令牌、本地文件及播放地址。',
          ),
        ],
      ),
    ),
    const SizedBox(height: 14),
    const _GroupLabel('同步管理'),
    const SizedBox(height: 10),
    PanelCard(
      padding: EdgeInsets.zero,
      hoverable: false,
      child: Column(
        children: [
          _CloudRow(
            icon: Icons.pause_circle_outline,
            tint: const Color(0xFFB45309),
            title: '退出同步并保留本地数据',
            subtitle: '停止与云端同步，本机歌单与数据完整保留',
            onTap: () => run((_) async {
              if (!await confirm(
                '退出云同步',
                '退出后将停止与云端同步，但完整保留本机已有歌单与数据。是否继续？',
              )) {
                return;
              }
              final sync = ref.read(syncNotifierProvider.notifier);
              await sync.stopAndKeepLocal();
              message = '已退出同步，本地数据已保留';
            }),
          ),
          _RowDivider(),
          _CloudRow(
            icon: Icons.delete_sweep,
            tint: NoraTokens.of(context).colors.danger,
            title: '清除云端听歌习惯',
            subtitle: '永久删除云端记录的听歌行为偏好，无法恢复',
            danger: true,
            onTap: () => run((_) async {
              if (!await confirm(
                '清除云端听歌习惯',
                '此操作将永久删除云端记录的听歌行为偏好，且无法恢复。确定要清除吗？',
              )) {
                return;
              }
              final sync = ref.read(syncNotifierProvider.notifier);
              await sync.clearRemoteHabits();
              message = '已清除云端听歌习惯';
            }),
          ),
        ],
      ),
    ),
  ];

  /// 云端备份记录的时间文案；服务端返回的是毫秒时间戳。
  String _backupTimeLabel(Object? createdAt) {
    final millis = (createdAt as num?)?.toInt();
    if (millis == null) return '时间未知';
    return _fullTime(DateTime.fromMillisecondsSinceEpoch(millis));
  }

  /// 备份文档的生成时间文案（存的是 ISO8601 字符串），去掉微秒与偏移量后缀。
  String _documentTimeLabel(String generatedAt) {
    final parsed = DateTime.tryParse(generatedAt);
    return parsed == null ? generatedAt : _fullTime(parsed);
  }

  /// 云端备份单行的副标题：只展示服务端确实返回的字段（大小与结构版本）。
  /// 服务端 `GET /backup` 不含歌单数、歌曲数与自动/手动来源，
  /// 因此这里不编造这两项信息。
  String _backupSubtitle(Map<String, dynamic> item) =>
      '${_sizeLabel((item['sizeBytes'] as num?)?.toInt() ?? 0)} · '
      '结构 v${item['schemaVersion']}';

  /// 恢复前的二次确认文案：说明差异数量与冲突项的处理方式。
  String _restoreConfirmText(Map<String, int> diff) =>
      '将新增 ${diff['added']} 个歌单，与本机冲突 ${diff['conflicts']} 个。'
      '${replace ? '冲突项会被备份内容覆盖。' : '冲突项保持本机内容不变。'}';

  /// 下载云端备份并比对差异，把结果暂存为「当前备份」卡片；
  /// 真正的写回由卡片内主按钮经二次确认后执行，确保用户先看到差异与冲突开关。
  Future<void> stageRemoteBackup(Map<String, dynamic> item) => run(
    (call) async {
      final value = await backups.download(item, call);
      final diff = await backups.preview(value);
      call.check();
      if (!mounted) return;
      setState(() {
        document = value;
        preview = diff;
        documentSource = '云端备份记录';
        replace = false;
      });
      message = '已读取云端备份：新增 ${diff['added']} · 冲突 ${diff['conflicts']}';
    },
    timeout: const Duration(minutes: 2),
  );

  /// 删除云端备份记录（含文件），不可恢复，因此强制二次确认。
  Future<void> deleteRemoteBackup(Map<String, dynamic> item) => run((call) async {
    if (!await confirm(
      '删除云端备份？',
      '${_backupTimeLabel(item['createdAt'])} 的备份将被永久删除，本机数据不受影响。',
    )) {
      return;
    }
    call.check();
    await cloud.request('DELETE', ['backup', item['backupId'] as String], call);
    if (!mounted) return;
    setState(() => remoteBackups.remove(item));
    message = '云端备份已删除';
  });

  /// 当前备份卡片：说明来源、生成时间与差异，给出覆盖冲突开关、
  /// 唯一主按钮「恢复到本地歌单」与浅粉底次按钮「上传到云端备份」。
  Widget stagedBackupCard() => PanelCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '当前备份',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: NoraTokens.of(context).colors.textPrimary,
                ),
              ),
            ),
            _MutedTime(_documentTimeLabel(document!.generatedAt)),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${document!.playlists.length} 个歌单 · 来源：$documentSource',
          style: TextStyle(
            fontSize: 12,
            color: NoraTokens.of(context).colors.textSecondary,
          ),
        ),
        if (preview != null) ...[
          const SizedBox(height: 12),
          NoticeBar(
            text:
                '与本机比对：将新增 ${preview!['added']} 个歌单，'
                '冲突 ${preview!['conflicts']} 个。',
          ),
        ],
        const SizedBox(height: 6),
        _CardDivider(),
        ToggleRow(
          title: '覆盖冲突项',
          description: '关闭时只新增缺失的歌单，本机已有的歌单保持不变。',
          value: replace,
          enabled: !busy,
          onChanged: (value) => setState(() => replace = value),
        ),
        const SizedBox(height: 14),
        // 恢复是本分区唯一主按钮，且必须二次确认后才写库。
        NoraPrimaryButton(
          label: '恢复到本地歌单',
          icon: Icons.restore,
          fullWidth: true,
          loading: busy,
          gradientColors: [
            NoraTokens.of(context).colors.accent,
            NoraTokens.of(context).colors.accent,
          ],
          onPressed: busy
              ? null
              : () => run((call) async {
                  final diff = preview ??= await backups.preview(document!);
                  call.check();
                  if (!await confirm(
                    '恢复本地歌单？',
                    _restoreConfirmText(diff),
                  )) {
                    return;
                  }
                  call.check();
                  await backups.restore(document!, call, replace: replace);
                  await reload(call);
                  message = '恢复完成';
                }),
        ),
        if (cloud.loggedIn) ...[
          const SizedBox(height: 10),
          _SoftPillButton(
            icon: Icons.cloud_upload_outlined,
            label: '上传到云端备份',
            enabled: !busy,
            onTap: () => run(
              (call) async {
                await backups.upload(document!, call);
                call.check();
                await loadRemoteBackups(call);
                message = '已上传到云端备份';
              },
              timeout: const Duration(minutes: 2),
            ),
          ),
        ],
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: _TextAction(
            icon: Icons.close,
            label: '移除',
            onTap: () => setState(() {
              document = null;
              preview = null;
            }),
          ),
        ),
      ],
    ),
  );

  /// 备份分区：三段卡片分组 —— 云端备份记录（时间+大小，右侧「恢复」浅粉底胶囊）、
  /// 本地备份与恢复（生成/选择文件为列表行，差异确认卡片内放唯一主按钮）、
  /// 其他操作（新建本地歌单与本机歌单列表）。
  /// 所有写回本地的恢复与云端删除都必须先比对差异或二次确认，防止误覆盖。
  List<Widget> backupWidgets() => [
    _GroupLabel(
      '云端备份记录',
      trailing: cloud.loggedIn
          ? _TextAction(
              icon: Icons.refresh,
              label: '刷新',
              enabled: !busy,
              onTap: () => run(
                loadRemoteBackups,
                timeout: const Duration(minutes: 1),
              ),
            )
          : null,
    ),
    const SizedBox(height: 10),
    PanelCard(
      padding: EdgeInsets.zero,
      hoverable: false,
      child: Column(
        children: [
          if (cloud.loggedIn && _readingRemoteBackups && remoteBackups.isEmpty)
            const SettingsListSkeleton(rowCount: 3, label: '加载云端备份记录')
          else if (!cloud.loggedIn)
            _EmptyRow('登录当前服务器账号后可查看云端备份记录。')
          else if (remoteBackups.isEmpty)
            const _EmptyRow('云端暂无备份记录。')
          else
            for (final item in remoteBackups) ...[
              _CloudRow(
                icon: Icons.history,
                tint: NoraTokens.of(context).colors.success,
                title: _backupTimeLabel(item['createdAt']),
                subtitle: _backupSubtitle(item),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MiniPillAccentButton(
                      label: '恢复',
                      enabled: !busy,
                      onTap: () => stageRemoteBackup(item),
                    ),
                    IconButton(
                      tooltip: '删除云端备份',
                      color: NoraTokens.of(context).colors.danger,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: busy
                          ? null
                          : () => deleteRemoteBackup(item),
                    ),
                  ],
                ),
              ),
              if (item != remoteBackups.last) _RowDivider(inset: 16),
            ],
        ],
      ),
    ),
    const SizedBox(height: 14),
    const _GroupLabel('本地备份与恢复'),
    const SizedBox(height: 10),
    PanelCard(
      padding: EdgeInsets.zero,
      hoverable: false,
      child: Column(
        children: [
          _CloudRow(
            icon: Icons.inventory_2_outlined,
            tint: NoraTokens.of(context).colors.accent,
            title: '生成本地备份',
            subtitle: '导出此页的本机歌单为备份文件',
            trailing: _MiniPillAccentButton(
              label: '导出',
              enabled: !busy,
              onTap: () => run((call) async {
                final generated = await backups.exportLocal();
                call.check();
                if (await backups.saveFile(generated, call)) {
                  message = '本地备份已导出：${generated.playlists.length} 个歌单';
                }
              }),
            ),
          ),
          _RowDivider(inset: 16),
          _CloudRow(
            icon: Icons.folder_open_outlined,
            tint: NoraTokens.of(context).colors.warning,
            title: '选择备份文件恢复',
            subtitle: '读取 JSON 备份并先比对差异',
            onTap: busy
                ? null
                : () => run((call) async {
                    final picked = await backups.pickFile(call);
                    if (picked == null) return;
                    final diff = await backups.preview(picked);
                    call.check();
                    if (!mounted) return;
                    setState(() {
                      document = picked;
                      preview = diff;
                      documentSource = '本机备份文件';
                      replace = false;
                    });
                    message = '已读取备份：新增 ${diff['added']} · 冲突 ${diff['conflicts']}';
                  }),
          ),
        ],
      ),
    ),
    if (document != null) ...[
      const SizedBox(height: 14),
      stagedBackupCard(),
    ],
    const SizedBox(height: 14),
    const _GroupLabel('其他操作'),
    const SizedBox(height: 10),
    PanelCard(
      padding: EdgeInsets.zero,
      hoverable: false,
      child: Column(
        children: [
          _CloudRow(
            icon: Icons.playlist_add,
            tint: NoraTokens.of(context).colors.accent,
            title: '新建本地歌单',
            subtitle: '创建一个仅保存在本机的离线歌单',
            onTap: busy ? null : () => run((call) => editPlaylist(call, local: true)),
          ),
          for (final p in localPlaylists) ...[
            _RowDivider(inset: 16),
            _CloudRow(
              icon: Icons.queue_music_outlined,
              tint: NoraTokens.of(context).colors.textSecondary,
              title: p['title'] as String,
              subtitle: '仅存本机 · ${(p['entries'] as List?)?.length ?? 0} 首',
              trailing: _MiniPillAccentButton(
                label: '上传',
                enabled: !busy && cloud.loggedIn,
                onTap: () => run((call) async {
                  if (!await confirm(
                    '上传歌单？',
                    '「${p['title']}」将作为新的云端歌单绑定到当前服务器和账号。',
                  )) {
                    return;
                  }
                  call.check();
                  await cloud.savePlaylist({
                    ...p,
                    'id': const Uuid().v4(),
                    'version': 0,
                  });
                  await cloud.synchronize(call);
                  await reload(call);
                  message = '已上传';
                }),
              ),
              onTap: busy
                  ? null
                  : () => run((call) => editPlaylist(call, item: p, local: true)),
            ),
          ],
        ],
      ),
    ),
  ];

  /// 更新分区：检查服务端发布的版本信息，下载并按 sha256 校验安装包后才允许安装；
  /// 下载超时按包大小动态计算。
  List<Widget> updateWidgets() => [
    Text('当前版本：${localVersion ?? '读取中'}'),
    Text('设备架构：${_abiLabel(localAbi)}'),
    button('检查更新', (call) async {
      final result = await UpdateRepository(cloud).check(call);
      call.check();
      update = result;
      packagePath = null;
      message = result['available'] == false
          ? '服务器尚未发布更新'
          : result['upToDate'] == true
          ? '已是最新版本'
          : '发现新版本';
    }, icon: Icons.system_update),
    if (update != null && update!['version'] != null) ...[
      Text('版本 ${update!['version']} · 下载架构：${_abiLabel(update!['abi'])}'),
      Text(update!['releaseNotes'] as String? ?? ''),
      SelectableText(update!['sha256'] as String),
      if (update!['upToDate'] != true)
        button(
          '下载并校验',
          (call) async {
            packagePath = await UpdateRepository(cloud).download(
              update!,
              call,
              onProgress: (progress) {
                if (mounted) setState(() => _downloadProgress = progress);
              },
            );
            call.check();
            _downloadProgress = null;
            message = '下载和校验完成';
          },
          icon: Icons.download,
          timeout: UpdateRepository.downloadTimeoutFor(update!['sizeBytes']),
        ),
      if (packagePath != null)
        button(
          '安装',
          (call) => UpdateRepository(cloud).install(packagePath!, call),
          icon: Icons.install_mobile,
        ),
    ],
  ];

  /// 把 ABI 标识转成中文可读标签；未识别或尚未读取时显示"读取中"。
  String _abiLabel(Object? abi) => switch (abi) {
    'armeabi-v7a' => 'ARM 32 位',
    'arm64-v8a' => 'ARM 64 位',
    'universal' => '通用包',
    _ => '读取中',
  };

  /// 诊断分区：汇总本地运行概况、最近应用错误与音源诊断；
  /// 管理员账号可额外拉取服务端诊断报告，并支持导出完整 JSON 供离线排查。
  List<Widget> diagnosticWidgets() => [
    const SectionTitle('运行概况'),
    const SizedBox(height: 10),
    PanelCard(
      child: report == null
          ? const Text('点击“刷新本地诊断”读取当前应用、数据库和权限状态。')
          : Column(
              children: [
                _diagnosticRow(
                  Icons.apps_outlined,
                  '应用版本',
                  '${report!['appVersion'] ?? '未知'} · ${_abiLabel(report!['abi'])}',
                ),
                _diagnosticRow(
                  Icons.android_outlined,
                  'Android SDK',
                  '${report!['androidSdk'] ?? '未知'}',
                ),
                _diagnosticRow(
                  Icons.phone_android_outlined,
                  '运行环境',
                  '${report!['target'] ?? 'android'}'
                      '${report!['debugMode'] == true ? ' · Debug' : ' · Release'}',
                ),
                _diagnosticRow(
                  Icons.storage_outlined,
                  '本地数据库',
                  'v${report!['databaseVersion'] ?? '?'} · '
                      '${report!['databaseHealthy'] == true ? '正常' : '需检查'}',
                  good: report!['databaseHealthy'] == true,
                ),
                _diagnosticRow(
                  Icons.cloud_outlined,
                  '云服务',
                  report!['cloudConfigured'] == true
                      ? (report!['signedIn'] == true ? '已连接并登录' : '已配置，未登录')
                      : '未配置',
                  good: report!['cloudConfigured'] == true,
                ),
                _diagnosticRow(
                  Icons.bug_report_outlined,
                  '诊断记录',
                  '${report!['sourceDiagnosticCount'] ?? 0} 条音源 · '
                      '${report!['applicationLogCount'] ?? 0} 条应用错误',
                ),
              ],
            ),
    ),
    const SizedBox(height: 10),
    button('刷新本地诊断', (call) async {
      final value = await UpdateRepository(cloud).diagnostics(call);
      call.check();
      final diagnostics = ref.read(sourceDiagnosticsProvider);
      await diagnostics.initialize();
      call.check();
      final sourceEntries = diagnostics.entries;
      final appLogs = ref.read(appLoggerProvider).debugEntries.value;
      setState(() {
        _sourceDiagnosticEntries = sourceEntries;
        report = {
          ...value,
          'sourceDiagnosticCount': sourceEntries.length,
          'applicationLogCount': appLogs.length,
          'target': defaultTargetPlatform.name,
          'debugMode': kDebugMode,
          'sourceDiagnostics': sourceEntries
              .map((entry) => entry.toJson())
              .toList(growable: false),
          'applicationErrors': appLogs,
        };
      });
    }, icon: Icons.health_and_safety_outlined),
    if (cloud.account?['role'] == 'admin')
      button('服务端诊断', (call) async {
        final value = object(await cloud.request('GET', ['diagnostics'], call));
        call.check();
        report = value;
      }, icon: Icons.dns_outlined),
    const SizedBox(height: 18),
    const SectionTitle('最近应用错误'),
    const SizedBox(height: 10),
    ValueListenableBuilder<List<String>>(
      valueListenable: ref.read(appLoggerProvider).debugEntries,
      builder: (context, entries, _) => PanelCard(
        child: entries.isEmpty
            ? const Text('暂无已捕获的应用错误。异常信息会自动脱敏后保留在这里。')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final entry in entries.reversed.take(8))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SelectableText(
                        entry,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
      ),
    ),
    const SizedBox(height: 18),
    const SectionTitle('最近音源诊断'),
    const SizedBox(height: 10),
    PanelCard(
      child: _sourceDiagnosticEntries.isEmpty
          ? const Text('暂无音源错误或换源记录。播放、搜索和音源激活产生的诊断会在这里汇总。')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in _sourceDiagnosticEntries.reversed.take(6))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SelectableText(
                      entry.text,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
    ),
    if (report != null)
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('查看完整诊断报告'),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: SelectableText(
              const JsonEncoder.withIndent('  ').convert(report),
            ),
          ),
        ],
      ),
    if (report != null)
      button('导出诊断报告', (call) {
        final diagnostics = ref.read(sourceDiagnosticsProvider);
        final appLogs = ref.read(appLoggerProvider).debugEntries.value;
        final export = <String, dynamic>{
          ...report!,
          'sourceDiagnostics': diagnostics
              .select()
              .map((entry) => entry.toJson())
              .toList(growable: false),
          'applicationErrors': appLogs,
        };
        return const SystemRepository().exportDiagnostic(export, call);
      }, icon: Icons.ios_share),
  ];

  /// 诊断信息的单行展示；good 非空时按健康状态把数值着绿/红色。
  Widget _diagnosticRow(
    IconData icon,
    String label,
    String value, {
    bool? good,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(label),
    trailing: Text(
      value,
      textAlign: TextAlign.right,
      style: TextStyle(
        color: good == null
            ? null
            : good
            ? Colors.green.shade700
            : Theme.of(context).colorScheme.error,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}


/// 分组标题：13px 次级文字，可选右侧轻量动作（如「刷新」）。
///
/// 典型位置：账号页「云端服务」、同步页「同步管理」、备份页三段分组之上。
class _GroupLabel extends StatelessWidget {
  /// 构造分组标题。
  const _GroupLabel(this.text, {this.trailing});

  /// 分组文案。
  final String text;

  /// 右侧轻量动作，通常为 [_TextAction]。
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: tokens.colors.textSecondary,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 次级时间文字：12px 次级色，用于列表行右侧的时间戳。
class _MutedTime extends StatelessWidget {
  /// 构造次级时间文字。
  const _MutedTime(this.text);

  /// 时间文案。
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Text(
      text,
      style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
    );
  }
}

/// 邮箱行：13px 次级色文字 + 极简复制图标，点击复制到剪贴板并轻提示。
class _EmailRow extends StatelessWidget {
  /// 构造邮箱行。
  const _EmailRow({required this.email});

  /// 要展示与复制的邮箱。
  final String email;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    void copy() {
      Clipboard.setData(ClipboardData(text: email));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('已复制邮箱')));
    }

    return Row(
      children: [
        Flexible(
          child: Text(
            email,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: tokens.colors.textSecondary),
          ),
        ),
        const SizedBox(width: 6),
        Semantics(
          button: true,
          label: '复制邮箱',
          child: InkWell(
            onTap: copy,
            borderRadius: tokens.shape.rXs,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(Icons.copy, size: 14, color: tokens.colors.textSecondary),
            ),
          ),
        ),
      ],
    );
  }
}

/// 卡片内列表行的缩进分割线：左侧留出图标列，右侧到卡片内边距。
class _RowDivider extends StatelessWidget {
  /// 构造缩进分割线；[inset] 为左侧缩进量。
  const _RowDivider({this.inset = 68});

  /// 左侧缩进，默认留出 38px 图标加行内边距的宽度。
  final double inset;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Container(
      height: 1,
      margin: EdgeInsets.only(left: inset, right: 16),
      color: tokens.colors.hairline,
    );
  }
}

/// 卡片内的全宽分割线，用于把卡片内部按语义拆成两段。
class _CardDivider extends StatelessWidget {
  /// 构造全宽分割线。
  const _CardDivider();

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Container(height: 1, color: tokens.colors.hairline);
  }
}

/// 带 38px 圆角图标底色的列表行：左图标 + 标题/副标题 + 右侧动作或状态 + 箭头。
///
/// 典型位置：账号页「云端服务」分组、同步页「同步管理」、备份页三段分组内的行。
class _CloudRow extends StatelessWidget {
  /// 构造列表行。
  const _CloudRow({
    required this.icon,
    required this.tint,
    required this.title,
    this.subtitle,
    this.trailing,
    this.danger = false,
    this.onTap,
  });

  /// 行图标。
  final IconData icon;

  /// 图标底色基调，底色按其 12% 透明度渲染。
  final Color tint;

  /// 行标题。
  final String title;

  /// 行副标题，过长时省略。
  final String? subtitle;

  /// 右侧组件，为空时仅显示箭头。
  final Widget? trailing;

  /// 危险行：标题与箭头改为 danger 色。
  final bool danger;

  /// 点击回调，为空表示不可点击。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final titleColor = danger ? tokens.colors.danger : tokens.colors.textPrimary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: tokens.shape.rSm,
              ),
              child: Icon(icon, size: 20, color: tint),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            ?trailing,
            Icon(
              Icons.chevron_right,
              color: danger
                  ? tokens.colors.danger
                  : tokens.colors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// 列表卡片内的空态说明行。
class _EmptyRow extends StatelessWidget {
  /// 构造空态说明行。
  const _EmptyRow(this.text);

  /// 说明文案。
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        text,
        style: TextStyle(fontSize: 12.5, color: tokens.colors.textSecondary),
      ),
    );
  }
}

/// 2 列数据块：浅灰底 + 大号数字 + 次级标签，用于待同步量这类统计。
class _MetricBlock extends StatelessWidget {
  /// 构造数据块。
  const _MetricBlock({required this.value, required this.label});

  /// 数值。
  final int value;

  /// 标签文案。
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: tokens.colors.surfaceVariant,
        borderRadius: tokens.shape.rSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: tokens.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// 隐私范围说明行：小圆底图标 + 标题 + 明细，用于「同步内容 / 仅存本地」两小节。
class _ScopeRow extends StatelessWidget {
  /// 构造说明行。
  const _ScopeRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
  });

  /// 行图标。
  final IconData icon;

  /// 图标与标题色调。
  final Color color;

  /// 小节标题。
  final String title;

  /// 明细说明。
  final String detail;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 13, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: tokens.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}


/// 轻量文字动作：小图标 + 文字，用于分组标题右侧的「刷新」这类次级操作。
class _TextAction extends StatelessWidget {
  /// 构造文字动作。
  const _TextAction({
    required this.label,
    this.icon,
    this.enabled = true,
    this.onTap,
  });

  /// 文案。
  final String label;

  /// 可选前置图标。
  final IconData? icon;

  /// 是否可用。
  final bool enabled;

  /// 点击回调。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final color = enabled
        ? tokens.colors.textSecondary
        : tokens.colors.textSecondary.withValues(alpha: 0.5);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: tokens.shape.rXs,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 行内浅粉底红字小胶囊按钮：用于「恢复 / 导出 / 上传」这类次级动作，
/// 绝不使用纯红实心，避免与页面主按钮抢焦点。
class _MiniPillAccentButton extends StatelessWidget {
  /// 构造小胶囊按钮。
  const _MiniPillAccentButton({
    required this.label,
    this.enabled = true,
    this.onTap,
  });

  /// 文案。
  final String label;

  /// 是否可用。
  final bool enabled;

  /// 点击回调。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return NoraGlassPillButton(
      label: label,
      accentTinted: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      onTap: enabled ? onTap : null,
    );
  }
}

/// 整行浅粉底红字胶囊按钮：次级动作（如「测试连接」），与纯红实心主按钮拉开权重差。
class _SoftPillButton extends StatelessWidget {
  /// 构造次级胶囊按钮。
  const _SoftPillButton({
    required this.label,
    this.icon,
    this.enabled = true,
    this.onTap,
  });

  /// 文案。
  final String label;

  /// 可选前置图标。
  final IconData? icon;

  /// 是否可用。
  final bool enabled;

  /// 点击回调。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return NoraGlassPillButton(
      label: label,
      icon: icon,
      iconSize: 18,
      accentTinted: true,
      fullWidth: true,
      height: 46,
      textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
      onTap: enabled ? onTap : null,
    );
  }
}

/// 页面底部的危险操作卡片按钮：白底红字 + 细描边，
/// 用于「退出登录 / 清除配置」这类必须二次确认的高危动作。
class _DangerCardButton extends StatelessWidget {
  /// 构造危险操作卡片按钮。
  const _DangerCardButton({
    required this.icon,
    required this.label,
    this.enabled = true,
    this.onTap,
  });

  /// 行图标。
  final IconData icon;

  /// 文案。
  final String label;

  /// 是否可用。
  final bool enabled;

  /// 点击回调。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final color = enabled
        ? tokens.colors.danger
        : tokens.colors.danger.withValues(alpha: 0.45);
    final radius = BorderRadius.circular(16);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: NoraLiquidGlassSurface(
        intensity: GlassIntensity.light,
        borderRadius: radius,
        height: 54,
        width: double.infinity,
        lite: !enabled,
        interactiveTouch: enabled,
        tint: tokens.colors.danger.withValues(alpha: isDark ? 0.14 : 0.08),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: radius,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 服务器连接状态徽章：未探测过为「未测试」，探测通过显示绿点与往返耗时；
/// 地址尚未保存时额外标注，避免把「能连通」读成「正在使用」。
class _ServerStatusBadge extends StatelessWidget {
  /// 构造状态徽章。
  const _ServerStatusBadge({required this.probe, this.saved = false});

  /// 最近一次探测结果，为空表示尚未探测。
  final ProbeResult? probe;

  /// 探测对应的地址是否已保存为当前配置。
  final bool saved;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final result = probe;
    if (result == null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusDot(color: tokens.colors.textTertiary, glow: false),
          const SizedBox(width: 6),
          Text(
            '未测试',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: tokens.colors.textSecondary,
            ),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StatusDot(color: tokens.colors.success),
        const SizedBox(width: 6),
        Text(
          '${saved ? '已连接' : '可连接'} · ${result.latencyMs}ms',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: tokens.colors.success,
          ),
        ),
      ],
    );
  }
}

/// 一次服务器连接探测的结果快照，按探测时的地址键持久化在本地。
class ProbeResult {
  /// 构造探测结果。
  ProbeResult({
    required this.address,
    required this.apiVersion,
    required this.latencyMs,
    required this.at,
  });

  /// 探测时使用的完整地址，用于判断结果是否仍适用于当前输入。
  final String address;

  /// 服务端上报的 API 版本。
  final String apiVersion;

  /// 往返耗时（毫秒）。
  final int latencyMs;

  /// 探测完成时间。
  final DateTime at;

  /// 从本地存储的行恢复；字段缺失或时间无法解析时返回 null。
  static ProbeResult? fromJson(Map<String, dynamic> json) {
    final address = json['address'] as String?;
    final latency = (json['latencyMs'] as num?)?.toInt();
    final at = DateTime.tryParse(json['at'] as String? ?? '');
    if (address == null || latency == null || at == null) return null;
    return ProbeResult(
      address: address,
      apiVersion: json['apiVersion'] as String? ?? 'v1',
      latencyMs: latency,
      at: at,
    );
  }

  /// 转成可写入本地 KV 的映射。
  Map<String, dynamic> toJson() => {
    'address': address,
    'apiVersion': apiVersion,
    'latencyMs': latencyMs,
    'at': at.toIso8601String(),
  };
}
