import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/dialog.dart';
import '../../widgets/toast.dart';
import '../together/d_widgets.dart';
import 'cloud_server.dart' show CsDot;

class CloudSyncScreen extends StatefulWidget {
  const CloudSyncScreen({super.key});

  @override
  State<CloudSyncScreen> createState() => _CloudSyncScreenState();
}

class _SyncCat {
  final String name;
  final String unit;
  int local;
  int cloud;
  String at;
  final List<Color> grad;
  final Widget icon;
  bool auto;
  bool syncing = false;
  _SyncCat(
    this.name,
    this.unit,
    this.local,
    this.cloud,
    this.at,
    this.grad,
    this.icon,
    this.auto,
  );
}

class _CloudSyncScreenState extends State<CloudSyncScreen> {
  String _lastSync = '10 分钟前';
  bool _auto = false;
  String _backup = '每日';

  late final Map<String, _SyncCat> _cats = {
    'fav': _SyncCat(
      '我喜欢的歌曲',
      '首',
      128,
      128,
      '10 分钟前',
      const [Color(0xFFF472B6), Color(0xFFEF4444)],
      const AppSvg(
        '<path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/>',
        size: 20,
        filled: true,
      ),
      true,
    ),
    'pl': _SyncCat(
      '收藏的歌单',
      '个',
      appState.userPl.length,
      appState.userPl.length,
      '10 分钟前',
      const [Color(0xFF1D4ED8), Color(0xFF22D3EE)],
      const AppSvg(
        '<path d="M9 18V6l12-3v12"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="15" r="3"/>',
        size: 20,
      ),
      true,
    ),
    'recent': _SyncCat(
      '最近播放',
      '首',
      86,
      64,
      '昨天 21:30',
      const [Color(0xFF0EA5E9), Color(0xFF34D399)],
      const AppSvg(
        '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
        size: 20,
      ),
      false,
    ),
    'queue': _SyncCat(
      '播放队列',
      '首',
      16,
      16,
      '10 分钟前',
      const [Color(0xFF8B5CF6), Color(0xFF6366F1)],
      const AppSvg(
        '<path d="M4 6h11M4 12h11M4 18h7"/><path d="M18 15v6l4-3z"/>',
        size: 20,
      ),
      true,
    ),
    'settings': _SyncCat(
      '应用设置',
      '项',
      12,
      12,
      '3 天前',
      const [Color(0xFF64748B), Color(0xFF334155)],
      const AppSvg(
        '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9l2.1 2.1M17 17l2.1 2.1M4.9 19.1L7 17M17 7l2.1-2.1"/>',
        size: 20,
      ),
      false,
    ),
  };
  static const _order = ['fav', 'pl', 'recent', 'queue', 'settings'];

  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() => setState(() {});

  @override
  void dispose() {
    appState.removeListener(_onState);
    super.dispose();
  }

  void _run(String k, String label, void Function() done) {
    final c = _cats[k]!;
    if (c.syncing) return;
    setState(() => c.syncing = true);
    // 进度条动画结束后收尾(syncBar 回调 _finishRun)
    _labels[k] = label;
    _doneCbs[k] = done;
  }

  final _labels = <String, String>{};
  final _doneCbs = <String, void Function()>{};

  void _finishRun(String k) {
    Timer(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      final c = _cats[k]!;
      final label = _labels[k]!;
      setState(() {
        c.syncing = false;
        _doneCbs[k]!();
        _lastSync = '刚刚';
      });
      toast('$label完成(演示)');
    });
  }

  void _syncUpload(String k) => _run(k, '已上传到云端', () {
    final c = _cats[k]!;
    if (k == 'pl') c.local = appState.userPl.length;
    c.cloud = c.local;
    c.at = '刚刚';
  });

  void _syncDownload(String k) => _run(k, '已同步到本地', () {
    final c = _cats[k]!;
    if (k != 'pl') c.local = c.cloud;
    c.at = '刚刚';
  });

  void _syncAll() {
    setState(() {
      for (final k in _order) {
        final c = _cats[k]!;
        if (k == 'pl') c.local = appState.userPl.length;
        c.cloud = c.local;
        c.at = '刚刚';
      }
      _lastSync = '刚刚';
    });
    toast('已把本地内容全部同步到云端(演示)');
  }

  Future<void> _import() async {
    final ok = await showAppDialog(
      context,
      title: '从文件恢复',
      message: '选择 nova-backup.json 备份文件,将覆盖本地对应的同步内容。恢复采用事务导入,失败自动回滚。',
    );
    if (ok == true) toast('请选择 nova-backup.json 备份文件(演示)');
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        const SubPageTop('云同步'),
        if (!appState.loggedIn) ..._empty() else ..._main(),
      ],
    );
  }

  List<Widget> _empty() {
    return [
      const SizedBox(height: 40),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 44),
        child: Column(
          children: [
            Opacity(
              opacity: 0.45,
              child: AppSvg(
                '<path d="M21 12a9 9 0 1 1-2.6-6.4L21 8"/><path d="M21 3v5h-5"/>',
                size: 42,
                color: C.text2,
                strokeWidth: 1.6,
              ),
            ),
            const SizedBox(height: 12),
            Text('登录后开启云同步', style: ts(15, w: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              '登录自建账号后,音乐库里「我喜欢的歌曲」「收藏的歌单」「最近播放」会自动同步到云端;换设备登录也可把云端内容同步回本地。',
              textAlign: TextAlign.center,
              style: ts(12, color: C.text2, height: 1.6),
            ),
            const SizedBox(height: 24),
            Center(
              child: SizedBox(
                width: 220,
                child: AppButton('去登录', onTap: () => go('account')),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _main() {
    return [
      NoticeBar(
        warn: true,
        margin: const EdgeInsets.only(bottom: 18),
        icon: const AppSvg(
          '<path d="M17.5 19a4.5 4.5 0 0 0 .4-9A7 7 0 0 0 4.3 8.5 5 5 0 0 0 6 19h11.5z"/>',
          size: 15,
        ),
        children: [
          Expanded(
            child: Text('依赖自建云服务,当前为演示数据', style: ts(12, color: C.text2)),
          ),
          const AppBadge('开发中', kind: 'dev'),
        ],
      ),
      CardBox(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            CsDot(color: C.ok),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('同步正常', style: ts(13.5, w: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('上次同步 $_lastSync', style: numTs(11.5, color: C.text2)),
                ],
              ),
            ),
            AppButton(
              '立即同步',
              ghost: true,
              fontSize: 12.5,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              onTap: _syncAll,
            ),
          ],
        ),
      ),
      const SizedBox(height: 24),
      const SectionTitle('自动同步'),
      const SizedBox(height: 12),
      CardBox(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          children: [
            DspRow(
              title: '实时自动同步',
              desc: _auto ? '内容变化时立即同步到云端' : '关闭时仅手动同步',
              trailing: AppSwitch(
                value: _auto,
                onChanged: (v) {
                  setState(() => _auto = v);
                  toast(v ? '实时自动同步已开启 · 3 类内容' : '实时自动同步已关闭');
                },
              ),
            ),
            Container(height: 1, color: C.surfaceBorder),
            const DspRow(title: '定时备份', desc: '按频率自动把已选内容备份到云端'),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  for (final f in const ['关闭', '每日', '每周']) ...[
                    _chip(f),
                    if (f != '每周') const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      if (_auto)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                for (final k in _order)
                  DspRow(
                    title: _cats[k]!.name,
                    desc: _cats[k]!.auto ? '变化时实时同步' : '不自动同步,仅手动',
                    trailing: AppSwitch(
                      value: _cats[k]!.auto,
                      onChanged: (v) {
                        setState(() => _cats[k]!.auto = v);
                        toast('${_cats[k]!.name} ${v ? '已加入实时同步' : '已退出实时同步'}');
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 24),
      const SectionTitle('同步内容'),
      const SizedBox(height: 12),
      for (final k in _order) _syncCard(k),
      const SizedBox(height: 12),
      const SectionTitle('本地备份'),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: AppButton(
          '导出备份文件',
          icon: const AppSvg(
            '<path d="M12 3v12M6 9l6-6 6 6M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2"/>',
            size: 15,
            color: Colors.white,
          ),
          onTap: () =>
              toast('已导出 ${_order.length} 类内容到 Downloads/nova-backup.json(演示)'),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: EntryRow(
          icon: const AppSvg(
            '<path d="M12 3v12M6 11l6 6 6-6M4 21h16"/>',
            size: 19,
          ),
          grad: const [Color(0xFF34D399), Color(0xFF0EA5E9)],
          title: '从文件恢复',
          sub: '选择 nova-backup.json 备份文件',
          arrow: true,
          onTap: _import,
        ),
      ),
      NoticeBar(
        warn: true,
        margin: const EdgeInsets.only(top: 14),
        icon: const AppSvg(
          '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
          size: 15,
        ),
        children: [
          Expanded(
            child: Text(
              '备份仅导出数据与设置,不含已下载的音频文件;恢复采用事务导入,失败自动回滚。',
              style: ts(12, color: C.text2, height: 1.5),
            ),
          ),
        ],
      ),
    ];
  }

  Widget _chip(String f) {
    final active = _backup == f;
    return Pressable(
      onTap: () {
        if (active) return;
        setState(() => _backup = f);
        toast('定时备份:$f');
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: active ? C.accentGrad : null,
          color: active ? null : C.surface2,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.transparent),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: C.accent.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          f,
          style: ts(
            13,
            w: FontWeight.w600,
            color: active ? Colors.white : C.text2,
          ),
        ),
      ),
    );
  }

  Widget _syncCard(String k) {
    final c = _cats[k]!;
    final local = k == 'pl' ? appState.userPl.length : c.local;
    final synced = local == c.cloud;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              EntryIcon(colors: c.grad, child: c.icon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(14.5, w: FontWeight.w700),
                          ),
                        ),
                        if (_auto && c.auto) ...[
                          const SizedBox(width: 6),
                          const AppBadge('实时', kind: 'ok'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '本地 $local ${c.unit} · 云端 ${c.cloud} ${c.unit} · ${c.at}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: numTs(11.5, color: C.text2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                synced ? '已同步' : '待同步',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: synced ? const Color(0xFF22C55E) : C.accent,
                ),
              ),
            ],
          ),
          if (c.syncing)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _SyncBar(onEnd: () => _finishRun(k)),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Expanded(
                  child: AppButton(
                    '上传到云端',
                    ghost: true,
                    fontSize: 12.5,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    icon: AppSvg(
                      '<path d="M12 20V7M6 12l6-6 6 6"/>',
                      size: 14,
                      color: C.text,
                    ),
                    onTap: () => _syncUpload(k),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    '同步到本地',
                    fontSize: 12.5,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    icon: const AppSvg(
                      '<path d="M12 4v13M6 12l6 6 6-6"/>',
                      size: 14,
                      color: Colors.white,
                    ),
                    onTap: () => _syncDownload(k),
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

// csync-bar:4px 进度条,transition width .18s linear;完成回调模拟原型 110ms 递增节奏
class _SyncBar extends StatelessWidget {
  final VoidCallback onEnd;
  const _SyncBar({required this.onEnd});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 4,
      decoration: BoxDecoration(
        color: C.surface2,
        borderRadius: BorderRadius.circular(3),
      ),
      clipBehavior: Clip.hardEdge,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 800),
        onEnd: onEnd,
        builder: (context, v, _) => FractionallySizedBox(
          widthFactor: v,
          child: Container(
            decoration: BoxDecoration(
              gradient: C.accentGrad,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ),
    );
  }
}
