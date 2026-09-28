import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

class LxSyncPage extends StatefulWidget {
  const LxSyncPage({super.key});
  @override
  State<LxSyncPage> createState() => _LxSyncPageState();
}

class _LxSyncPageState extends State<LxSyncPage> {
  bool connected = false;
  bool busy = false;
  final address = TextEditingController(text: '192.168.1.8:23330');
  @override
  void dispose() {
    address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => SubPageScaffold(
    title: 'LX 同步',
    trailing: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const NoticeBar(
          kind: NoticeBarKind.warn,
          text: '加密连接等待真实服务接入，以下为交互演示。',
        ),
        const SizedBox(height: 18),
        PanelCard(
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: StatusDot(
                  color: connected ? Colors.green : Colors.grey,
                ),
                title: Text(connected ? '已连接' : '未连接'),
                subtitle: const Text('连接洛雪音乐桌面端的同步服务'),
              ),
              TextField(
                controller: address,
                decoration: const InputDecoration(labelText: '地址'),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          setState(() => busy = true);
                          await Future<void>.delayed(
                            const Duration(milliseconds: 500),
                          );
                          if (mounted) {
                            setState(() {
                              busy = false;
                              connected = true;
                            });
                          }
                        },
                  child: Text(busy ? '连接中…' : '连接'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('同步策略'),
        PanelCard(
          child: Row(
            children: [
              ChipSelector(
                options: const [
                  ('merge', '合并'),
                  ('phone', '以手机为准'),
                  ('desktop', '以桌面为准'),
                ],
                selected: 'merge',
                onChanged: (_) {},
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('差异预览'),
        PanelCard(child: Text(connected ? '连接后会展示待同步差异（演示数据）' : '连接后展示差异预览')),
      ],
    ),
  );
}

class DirectoriesPage extends StatefulWidget {
  const DirectoriesPage({super.key});
  @override
  State<DirectoriesPage> createState() => _DirectoriesPageState();
}

class _DirectoriesPageState extends State<DirectoriesPage> {
  bool watch = true;
  @override
  Widget build(BuildContext c) => SubPageScaffold(
    title: '目录监听',
    trailing: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PanelCard(
          child: ToggleRow(
            title: '自动监听目录变化',
            description: '目录内新增/删除音频时更新曲库',
            value: watch,
            onChanged: (v) => setState(() => watch = v),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('被监听的目录'),
        const PanelCard(
          child: Center(
            child: Padding(padding: EdgeInsets.all(12), child: Text('暂无监听目录')),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () => ScaffoldMessenger.of(c)
                .showSnackBar(const SnackBar(content: Text('SAF 目录授权 P2 接入'))),
            child: const Text('+ 添加目录'),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('重扫间隔'),
        PanelCard(
          child: ChipSelector(
            options: const [('15', '15 分钟'), ('60', '1 小时'), ('manual', '手动')],
            selected: '60',
            onChanged: (_) {},
          ),
        ),
      ],
    ),
  );
}
