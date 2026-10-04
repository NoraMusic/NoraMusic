import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/backup_repository.dart';
import 'package:noramusic/data/services/update_repository.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/features/cloud/presentation/action_page.dart';
import 'package:noramusic/features/cloud/presentation/playlist_editor.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

enum CloudSection {
  account,
  server,
  playlists,
  backup,
  share,
  update,
  diagnostics,
}

class CloudPage extends ConsumerStatefulWidget {
  const CloudPage({super.key, required this.section, this.shareId});
  final CloudSection section;
  final String? shareId;
  @override
  ConsumerState<CloudPage> createState() => _CloudPageState();
}

class _CloudPageState extends ActionPageState<CloudPage> {
  final url = TextEditingController();
  String serverScheme = 'https';
  final email = TextEditingController();
  final password = TextEditingController();
  final invite = TextEditingController();
  bool register = false;
  bool replace = false;
  bool loginRequired = false;
  int expiryDays = 7;
  late final CloudRepository cloud;
  late final BackupRepository backups;
  List<Map<String, dynamic>> playlists = [];
  List<Map<String, dynamic>> conflicts = [];
  List<Map<String, dynamic>> remoteBackups = [];
  List<Map<String, dynamic>> localPlaylists = [];
  List<Map<String, dynamic>> shareRequests = [];
  Map<String, dynamic>? selected;
  Map<String, dynamic>? share;
  Map<String, dynamic>? update;
  Map<String, dynamic>? report;
  BackupDocument? document;
  Map<String, int>? preview;
  String? packagePath;
  String? shareOperation;
  DateTime? shareExpiry;
  String? localVersion;
  String? localAbi;
  String? _partition;
  List<SourceDiagnosticEntry> _sourceDiagnosticEntries = const [];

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
          } else {
            url.text = cloud.base?.toString() ?? '';
          }
          if (widget.section == CloudSection.update) {
            final info = await UpdateRepository(cloud).appInfo(call);
            call.check();
            localVersion = info['version'] as String?;
            localAbi = info['abi'] as String?;
          }
          if (widget.shareId != null && cloud.base != null) {
            url.text = endpoint(cloud.base!, [
              'share',
              widget.shareId!,
            ]).toString();
            share = await backups.readShare(url.text, call);
          }
          await reload(call);
        });
      }
    });
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      if (_partition != cloud.partition) {
        _partition = cloud.partition;
        playlists = [];
        conflicts = [];
        remoteBackups = [];
        shareRequests = [];
        selected = null;
        share = null;
        report = null;
        update = null;
        packagePath = null;
        shareOperation = null;
      }
    });
  }

  Future<void> reload(ServiceCall call) async {
    final generation = cloud.generation;
    final local = await cloud.localPlaylists();
    final lists = cloud.loggedIn
        ? await cloud.playlists()
        : <Map<String, dynamic>>[];
    final pending = cloud.loggedIn
        ? await cloud.conflicts()
        : <Map<String, dynamic>>[];
    final requests = cloud.loggedIn
        ? await backups.shareRequests()
        : <Map<String, dynamic>>[];
    call.check();
    cloud.checkGeneration(generation);
    if (!mounted) return;
    setState(() {
      localPlaylists = local;
      playlists = lists;
      conflicts = pending;
      shareRequests = requests;
    });
  }

  @override
  void dispose() {
    cloud.removeListener(_changed);
    for (final c in [url, email, password, invite]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget button(
    String label,
    Future<void> Function(ServiceCall) fn, {
    IconData? icon,
    Duration timeout = const Duration(seconds: 30),
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: FilledButton.icon(
      onPressed: busy ? null : () => run(fn, timeout: timeout),
      icon: Icon(icon ?? Icons.check),
      label: Text(label),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.section) {
      CloudSection.account => '账号',
      CloudSection.server => '云服务器',
      CloudSection.playlists => '云歌单与同步',
      CloudSection.backup => '分享和备份',
      CloudSection.share => '分享',
      CloudSection.update => '更新',
      CloudSection.diagnostics => '维护诊断',
    };
    return SubPageScaffold(
      title: title,
      backFallback: '/profile',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          actionStatus(),
          ...switch (widget.section) {
            CloudSection.account => accountWidgets(),
            CloudSection.server => serverWidgets(),
            CloudSection.playlists => playlistWidgets(),
            CloudSection.backup => backupWidgets(),
            CloudSection.share => shareWidgets(),
            CloudSection.update => updateWidgets(),
            CloudSection.diagnostics => diagnosticWidgets(),
          },
        ],
      ),
    );
  }

  List<Widget> accountWidgets() => [
    if (cloud.loggedIn) ...[
      Text(
        cloud.account!['email'] as String,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      Text('权限：${cloud.account!['role']}'),
      button('退出登录', (call) async {
        final revoked = await cloud.logout();
        call.check();
        message = revoked ? '已退出登录' : '已在本机退出；远端会话未确认撤销';
      }, icon: Icons.logout),
    ] else ...[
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
      button(register ? '注册' : '登录', (call) async {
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
      }, icon: Icons.login),
    ],
    ListTile(
      title: const Text('云服务器'),
      subtitle: Text(cloud.base?.host ?? '未配置'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/account/server'),
    ),
    ListTile(
      title: const Text('云歌单与同步'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/account/sync'),
    ),
    ListTile(
      title: const Text('分享和备份'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/backup'),
    ),
  ];

  String get serverAddress => '$serverScheme://${url.text.trim()}';

  List<Widget> serverWidgets() => [
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: DropdownButtonFormField<String>(
              key: ValueKey(serverScheme),
              initialValue: serverScheme,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '协议',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'https', child: Text('HTTPS')),
                DropdownMenuItem(value: 'http', child: Text('HTTP')),
              ],
              onChanged: busy
                  ? null
                  : (value) => setState(() => serverScheme = value!),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: '服务器域名或地址',
                hintText: 'example.com:8080/noramusic',
                border: OutlineInputBorder(),
              ),
            ),
          ),
        ],
      ),
    ),
    if (serverScheme == 'http') const Text('HTTP 为明文连接，账号和数据可能被他人读取。'),
    button('测试连接', (call) async {
      final result = await cloud.probe(serverAddress, call);
      call.check();
      message = '连接成功 · ${result['apiVersion']}（尚未保存）';
    }, icon: Icons.network_check),
    button('保存服务器', (call) async {
      await cloud.configure(serverAddress);
      call.check();
      message = '配置已保存';
    }, icon: Icons.save_outlined),
    button('清除配置', (call) async {
      await cloud.configure('');
      call.check();
      url.clear();
      message = '云配置已清除，本地音乐数据保留';
    }, icon: Icons.delete_outline),
  ];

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

  List<Widget> playlistWidgets() => [
    if (!cloud.loggedIn) const Text('登录后可管理云歌单；本地备份无需账号。'),
    if (cloud.loggedIn) ...[
      if (message == failureText(const ServiceFailure('SYNC_CURSOR_EXPIRED')))
        button('重新拉取云端快照', (call) async {
          await cloud.rebuildMirror(call);
          await cloud.synchronize(call);
          await reload(call);
          message = '云端快照已重建，本地修改保留';
        }, icon: Icons.restore),
      button('同步', (call) async {
        await cloud.synchronize(call);
        await reload(call);
        message = conflicts.isEmpty ? '同步完成' : '同步完成，存在冲突';
      }, icon: Icons.sync),
      button('新建歌单', (call) => editPlaylist(call), icon: Icons.add),
      if (playlists.isEmpty) const Text('暂无云歌单'),
      for (final p in playlists)
        ListTile(
          title: Text(p['title'] as String),
          subtitle: Text(
            '${(p['entries'] as List).length} 首 · v${p['version']}',
          ),
          onTap: busy ? null : () => run((call) => editPlaylist(call, item: p)),
          trailing: IconButton(
            tooltip: '删除歌单',
            icon: const Icon(Icons.delete_outline),
            onPressed: busy
                ? null
                : () => run((call) async {
                    if (!await confirm('删除歌单？', p['title'] as String)) return;
                    call.check();
                    await cloud.savePlaylist(p, delete: true);
                    await reload(call);
                  }),
          ),
        ),
      for (final c in conflicts)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('冲突：${c['entityId']} · 云版本 ${c['serverVersion']}'),
            Wrap(
              spacing: 8,
              children: [
                button('保留本地', (call) async {
                  await cloud.resolveConflict(c, keepLocal: true);
                  await reload(call);
                }),
                button('使用云端', (call) async {
                  await cloud.resolveConflict(c, keepLocal: false);
                  await reload(call);
                }),
              ],
            ),
          ],
        ),
    ],
    TextButton(
      onPressed: () => context.push('/backup'),
      child: const Text('本地歌单与备份'),
    ),
  ];

  List<Widget> backupWidgets() => [
    button(
      '新建本地歌单',
      (call) => editPlaylist(call, local: true),
      icon: Icons.add,
    ),
    for (final p in localPlaylists)
      ListTile(
        title: Text(p['title'] as String),
        onTap: busy
            ? null
            : () => run((call) => editPlaylist(call, item: p, local: true)),
        trailing: IconButton(
          tooltip: '上传到当前账号',
          icon: const Icon(Icons.cloud_upload_outlined),
          onPressed: busy || !cloud.loggedIn
              ? null
              : () => run((call) async {
                  if (!await confirm('上传歌单？', '将此歌单绑定到当前服务器和账号。')) return;
                  call.check();
                  await cloud.savePlaylist({
                    ...p,
                    'id': const Uuid().v4(),
                    'version': 0,
                  });
                  await cloud.synchronize(call);
                  message = '已上传';
                }),
        ),
      ),
    button('生成本地备份', (call) async {
      document = await backups.exportLocal();
      call.check();
      message = '备份已生成：${document!.playlists.length} 个歌单';
    }, icon: Icons.inventory_2_outlined),
    button('选择备份文件', (call) async {
      final picked = await backups.pickFile(call);
      if (picked == null) return;
      final result = await backups.preview(picked);
      call.check();
      document = picked;
      preview = result;
    }, icon: Icons.file_open_outlined),
    if (document != null) ...[
      Text('备份时间：${document!.generatedAt}'),
      if (preview != null)
        Text('新增 ${preview!['added']} · 冲突 ${preview!['conflicts']}'),
      CheckboxListTile(
        value: replace,
        title: const Text('覆盖冲突项'),
        onChanged: busy ? null : (v) => setState(() => replace = v!),
      ),
      button('预览恢复', (call) async {
        preview = await backups.preview(document!);
        call.check();
      }),
      button('确认恢复', (call) async {
        if (preview == null) {
          preview = await backups.preview(document!);
          return;
        }
        if (!await confirm(
          '恢复本地歌单？',
          '新增 ${preview!['added']}，冲突 ${preview!['conflicts']}。',
        )) {
          return;
        }
        call.check();
        await backups.restore(document!, call, replace: replace);
        await reload(call);
        message = '恢复完成';
      }, icon: Icons.restore),
      button(
        '导出文件',
        (call) => backups.saveFile(document!, call),
        icon: Icons.save_alt,
      ),
      if (cloud.loggedIn)
        button('上传云备份', (call) async {
          final id = await backups.upload(document!, call);
          call.check();
          message = '已上传 $id';
        }, icon: Icons.cloud_upload_outlined),
    ],
    if (cloud.loggedIn)
      button('刷新云备份', (call) async {
        final result = (await cloud.request('GET', ['backup'], call) as List)
            .map(object)
            .toList();
        call.check();
        remoteBackups = result;
      }, icon: Icons.refresh),
    for (final item in remoteBackups)
      ListTile(
        title: Text(item['backupId'] as String),
        subtitle: Text('${item['sizeBytes']} bytes'),
        onTap: busy
            ? null
            : () => run((call) async {
                final value = await backups.download(item, call);
                final diff = await backups.preview(value);
                call.check();
                document = value;
                preview = diff;
              }),
        trailing: IconButton(
          tooltip: '删除云备份',
          icon: const Icon(Icons.delete_outline),
          onPressed: busy
              ? null
              : () => run((call) async {
                  if (!await confirm('删除云备份？', item['backupId'] as String)) {
                    return;
                  }
                  call.check();
                  await cloud.request('DELETE', [
                    'backup',
                    item['backupId'] as String,
                  ], call);
                  remoteBackups.remove(item);
                }),
        ),
      ),
  ];

  List<Widget> shareWidgets() => [
    serviceField(url, '分享链接'),
    button('读取分享', (call) async {
      final value = await backups.readShare(url.text, call);
      call.check();
      share = value;
    }, icon: Icons.link),
    DropdownButtonFormField<String>(
      decoration: const InputDecoration(labelText: '分享歌单'),
      items: [
        for (final p in [...localPlaylists, ...playlists])
          DropdownMenuItem(
            value: p['id'] as String,
            child: Text(p['title'] as String),
          ),
      ],
      onChanged: busy
          ? null
          : (id) => setState(() {
              selected = [
                ...localPlaylists,
                ...playlists,
              ].firstWhere((p) => p['id'] == id);
              shareOperation = null;
              shareExpiry = null;
            }),
    ),
    DropdownButtonFormField<int>(
      initialValue: expiryDays,
      decoration: const InputDecoration(labelText: '有效期'),
      items: [
        for (final day in [1, 7, 30])
          DropdownMenuItem(value: day, child: Text('$day 天')),
      ],
      onChanged: busy
          ? null
          : (v) => setState(() {
              expiryDays = v!;
              shareOperation = null;
              shareExpiry = null;
            }),
    ),
    CheckboxListTile(
      value: loginRequired,
      title: const Text('访问者需要登录'),
      onChanged: busy
          ? null
          : (v) => setState(() {
              loginRequired = v!;
              shareOperation = null;
              shareExpiry = null;
            }),
    ),
    if (selected != null)
      button('分享歌单文本', (call) {
        final p = selected!;
        final text =
            '${p['title']}\n${(p['entries'] as List).map((entry) => '${entry['snapshot']['title']} - ${(entry['snapshot']['artistNames'] as List).join(' / ')}').join('\n')}';
        return const SystemRepository().shareText(text, call);
      }, icon: Icons.ios_share),
    if (selected != null)
      button('创建分享', (call) async {
        shareOperation ??= const Uuid().v4();
        shareExpiry ??= DateTime.now().add(Duration(days: expiryDays));
        share = await backups.sharePlaylist(
          selected!,
          call,
          operationId: shareOperation!,
          expiresAt: shareExpiry!,
          requireLogin: loginRequired,
        );
        call.check();
        await reload(call);
      }, icon: Icons.share_outlined),
    for (final request in shareRequests)
      ListTile(
        title: Text(request['title'] as String),
        subtitle: Text(request['result'] == null ? '等待确认创建结果' : '已创建'),
        trailing: IconButton(
          tooltip: request['result'] == null ? '重试创建' : '查看分享',
          icon: Icon(request['result'] == null ? Icons.refresh : Icons.link),
          onPressed: busy
              ? null
              : () => run((call) async {
                  share = request['result'] != null
                      ? object(request['result'])
                      : await backups.retryShare(
                          request['operationId'] as String,
                          call,
                        );
                  call.check();
                  await reload(call);
                }),
        ),
      ),
    if (share != null) ...[
      if (share!['title'] != null) Text(share!['title'] as String),
      SelectableText(share!['publicUrl'] as String? ?? ''),
      if (share!['snapshot'] != null)
        ...snapshotWidgets(object(share!['snapshot'])),
      button(
        '系统分享',
        (call) => const SystemRepository().shareText(
          share!['publicUrl'] as String,
          call,
        ),
        icon: Icons.share,
      ),
      if (cloud.loggedIn &&
          shareRequests.any(
            (request) =>
                request['result']?['shareId'] == share!['shareId'] &&
                request['result']?['publicUrl'] == share!['publicUrl'],
          ))
        button('撤销分享', (call) async {
          if (!await confirm('撤销分享？', '撤销后此分享链接将无法访问。')) return;
          await backups.revokeShare(share!['shareId'] as String, call);
          call.check();
          share = null;
          shareOperation = null;
          await reload(call);
          message = '分享已撤销';
        }, icon: Icons.link_off),
    ],
  ];

  List<Widget> snapshotWidgets(Map<String, dynamic> snapshot) {
    final tracks = snapshot['tracks'] is List
        ? (snapshot['tracks'] as List)
              .map((entry) => object(entry['snapshot']))
              .toList()
        : [snapshot];
    return [
      for (final track in tracks)
        ListTile(
          leading: const Icon(Icons.music_note_outlined),
          title: Text(track['title'] as String),
          subtitle: Text((track['artistNames'] as List).join(' / ')),
        ),
    ];
  }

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
            packagePath = await UpdateRepository(cloud).download(update!, call);
            call.check();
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

  String _abiLabel(Object? abi) => switch (abi) {
    'armeabi-v7a' => 'ARM 32 位',
    'arm64-v8a' => 'ARM 64 位',
    'universal' => '通用包',
    _ => '读取中',
  };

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
                  Icons.mic_none_outlined,
                  '麦克风权限',
                  report!['microphonePermission'] == true ? '已允许' : '未允许',
                  good: report!['microphonePermission'] == true,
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
      final sourceEntries = ref.read(sourceDiagnosticsProvider).entries;
      final appLogs = ref.read(appLoggerProvider).debugEntries.value;
      setState(() {
        _sourceDiagnosticEntries = sourceEntries;
        report = {
          ...value,
          'sourceDiagnosticCount': sourceEntries.length,
          'applicationLogCount': appLogs.length,
          'target': defaultTargetPlatform.name,
          'debugMode': kDebugMode,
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
      button(
        '导出诊断报告',
        (call) => const SystemRepository().exportDiagnostic(report!, call),
        icon: Icons.ios_share,
      ),
  ];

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
