import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 音源管理页(/settings/sources),对应原型 SourcesScreen。
///
/// doc09 §10:自动换源开关的唯一入口在本页,绑定
/// [settingsProvider.autoSourceSwitchEnabled];P0 未接入脚本沙箱运行时,
/// 导入走「校验中→暂不可用」演示流程,不生成假 ready 源。
class SourcesPage extends ConsumerStatefulWidget {
  const SourcesPage({super.key, this.returnTo});

  /// 非空表示从播放流程跳转而来,顶部展示引导提示。
  final String? returnTo;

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

  static const _builtIn = [
    ('kw', '酷我'),
    ('kg', '酷狗'),
    ('tx', 'QQ'),
    ('wy', '网易'),
    ('mg', '咪咕'),
  ];

  bool _checking = false;
  Timer? _checkTimer;

  @override
  void dispose() {
    _checkTimer?.cancel();
    super.dispose();
  }

  void _startDemoCheck() {
    if (_checking) return;
    setState(() => _checking = true);
    _checkTimer?.cancel();
    _checkTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() => _checking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('P1 接入脚本校验与沙箱运行时后开放')),
      );
    });
  }

  void _showImportSheet() {
    if (_checking) return;
    showNoraSheet(
      context,
      title: '导入自定义源',
      child: Builder(
        builder: (sheetContext) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SheetItemRow(
              icon: Icons.insert_drive_file_outlined,
              label: '本地文件(.js)',
              onTap: () {
                Navigator.of(sheetContext).pop();
                _startDemoCheck();
              },
            ),
            const SizedBox(height: 8),
            _SheetItemRow(
              icon: Icons.link,
              label: '在线 URL',
              onTap: () {
                Navigator.of(sheetContext).pop();
                _startDemoCheck();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return SubPageScaffold(
      title: '音源与插件',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.returnTo != null && widget.returnTo!.isNotEmpty) ...[
            const NoticeBar(
              kind: NoticeBarKind.info,
              text: '播放需要可用音源,激活后返回继续',
            ),
            const SizedBox(height: 10),
          ],
          const NoticeBar(
            kind: NoticeBarKind.info,
            text: '自定义源基于洛雪 JS 协议,运行在受限沙箱中,仅暴露声明的桥接能力。',
          ),
          const SizedBox(height: 16),
          const SectionTitle('默认平台'),
          const SizedBox(height: 10),
          PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '设置后,发现首页默认展示该平台的推荐歌单与榜单;仍可在发现页搜索框临时切换。',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: tokens.colors.textSecondary,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                ChipSelector<String>(
                  options: _platforms,
                  selected: settings.defaultPlatform,
                  onChanged: notifier.setDefaultPlatform,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('内置平台'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < _builtIn.length; i++)
                  _BuiltInPlatformRow(
                    code: _builtIn[i].$1,
                    name: _builtIn[i].$2,
                    showDivider: i < _builtIn.length - 1,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: ToggleRow(
              title: '自动换源',
              description: '当前源播放失败时自动尝试其他平台 · 默认关闭,超时/限流不触发',
              value: settings.autoSourceSwitchEnabled,
              onChanged: notifier.setAutoSourceSwitchEnabled,
            ),
          ),
          const SizedBox(height: 18),
          SectionTitle(
            '自定义源',
            trailing: Text(
              '0/20',
              style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
            ),
          ),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 22),
            child: Center(
              child: Text(
                '尚未导入自定义源',
                style: TextStyle(fontSize: 13, color: tokens.colors.textSecondary),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _checking ? null : _showImportSheet,
              icon: const Icon(Icons.add, size: 18),
              label: Text(_checking ? '校验中…' : '导入自定义源'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Center(
              child: Text(
                '最多可导入 20 个自定义源,当前已用 0 个',
                style: TextStyle(fontSize: 11.5, color: tokens.colors.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BuiltInPlatformRow extends StatelessWidget {
  const _BuiltInPlatformRow({
    required this.code,
    required this.name,
    required this.showDivider,
  });

  final String code;
  final String name;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: showDivider
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: tokens.colors.hairline)),
            )
          : null,
      child: Row(
        children: [
          SourceLogo(code: code),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$code · 搜索 / 歌单 / 排行 / 播放',
                  style: TextStyle(fontSize: 11.5, color: tokens.colors.textSecondary),
                ),
              ],
            ),
          ),
          const NoraBadge('正常', kind: NoraBadgeKind.ok),
        ],
      ),
    );
  }
}

class _SheetItemRow extends StatelessWidget {
  const _SheetItemRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: tokens.colors.surfaceVariant,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tokens.colors.hairline),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: tokens.colors.textPrimary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: tokens.colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
