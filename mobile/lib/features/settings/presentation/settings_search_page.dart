import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';

/// 设置搜索索引项:[title] 标题、[group] 分组名、[route] 目标路由、
/// [keywords] 额外匹配关键词。
class SettingsSearchItem {
  const SettingsSearchItem({
    required this.title,
    required this.group,
    required this.route,
    required this.keywords,
    required this.icon,
  });

  final String title;
  final String group;
  final String route;
  final String keywords;
  final IconData icon;

  bool matches(String normalizedQuery) =>
      _normalize(title).contains(normalizedQuery) ||
      _normalize(keywords).contains(normalizedQuery);

  static String _normalize(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
}

const settingsSearchIndex = <SettingsSearchItem>[
  SettingsSearchItem(
    title: '主题模式',
    group: '外观与主题',
    route: '/settings',
    keywords: '主题 深色 浅色 跟随系统 外观',
    icon: Icons.brightness_6_outlined,
  ),
  SettingsSearchItem(
    title: '背景光效',
    group: '外观与主题',
    route: '/settings',
    keywords: '背景 光效 氛围',
    icon: Icons.blur_on,
  ),
  SettingsSearchItem(
    title: '音质偏好',
    group: '播放',
    route: '/settings/effects',
    keywords: '音质 无损 流畅 高品',
    icon: Icons.music_note_outlined,
  ),
  SettingsSearchItem(
    title: '均衡器与音效',
    group: '播放',
    route: '/settings/effects',
    keywords: '均衡器 音效 DSP 低音 混响',
    icon: Icons.equalizer,
  ),
  SettingsSearchItem(
    title: '淡入淡出',
    group: '播放',
    route: '/settings',
    keywords: '淡入淡出 过渡',
    icon: Icons.graphic_eq,
  ),
  SettingsSearchItem(
    title: '自动换源',
    group: '播放',
    route: '/settings/sources',
    keywords: '自动换源 换源 失败',
    icon: Icons.refresh,
  ),
  SettingsSearchItem(
    title: '存储与缓存',
    group: '下载与存储',
    route: '/settings/storage',
    keywords: '下载 存储 缓存 清理',
    icon: Icons.download_rounded,
  ),
  SettingsSearchItem(
    title: '下载管理',
    group: '音乐库',
    route: '/library/downloads',
    keywords: '下载管理 任务',
    icon: Icons.download_for_offline_outlined,
  ),
  SettingsSearchItem(
    title: '悬浮歌词',
    group: '歌词',
    route: '/settings/floating-lyrics',
    keywords: '悬浮歌词 桌面歌词',
    icon: Icons.lyrics_outlined,
  ),
  SettingsSearchItem(
    title: '蓝牙歌词',
    group: '歌词',
    route: '/settings/bluetooth-lyrics',
    keywords: '蓝牙歌词 车机 蓝牙',
    icon: Icons.bluetooth,
  ),
  SettingsSearchItem(
    title: '音源管理',
    group: '音源与插件',
    route: '/settings/sources',
    keywords: '音源 插件 自定义源 洛雪',
    icon: Icons.settings_input_antenna,
  ),
  SettingsSearchItem(
    title: '云同步',
    group: '备份与同步',
    route: '/account/sync',
    keywords: '云同步 备份 恢复 导出 导入',
    icon: Icons.cloud_sync_outlined,
  ),
  SettingsSearchItem(
    title: 'LX 同步',
    group: '备份与同步',
    route: '/settings/lx-sync',
    keywords: 'LX 同步 桌面端 洛雪同步',
    icon: Icons.sync,
  ),
  SettingsSearchItem(
    title: '全局字号',
    group: '导航与交互',
    route: '/settings/navigation',
    keywords: '字号 字体大小',
    icon: Icons.format_size,
  ),
  SettingsSearchItem(
    title: '导航与交互',
    group: '导航与交互',
    route: '/settings/navigation',
    keywords: '导航 底部 侧边 手势 预加载 滑动',
    icon: Icons.tune,
  ),
  SettingsSearchItem(
    title: '权限与后台运行',
    group: '系统',
    route: '/settings/permissions',
    keywords: '权限 悬浮窗 通知 后台 电池',
    icon: Icons.shield_outlined,
  ),
  SettingsSearchItem(
    title: 'DLNA 投屏',
    group: '系统',
    route: '/cast',
    keywords: '投屏 DLNA 电视 音箱',
    icon: Icons.cast,
  ),
  SettingsSearchItem(
    title: '维护与诊断',
    group: '系统',
    route: '/settings/maintenance',
    keywords: '日志 诊断 维护 迁移',
    icon: Icons.build_outlined,
  ),
  SettingsSearchItem(
    title: '检查更新与关于',
    group: '关于',
    route: '/settings/update',
    keywords: '更新 版本 关于',
    icon: Icons.system_update_alt_outlined,
  ),
  SettingsSearchItem(
    title: '听歌识曲',
    group: '功能',
    route: '/recognition',
    keywords: '听歌识曲 识别',
    icon: Icons.mic_outlined,
  ),
  SettingsSearchItem(
    title: 'AI 助手',
    group: '功能',
    route: '/assistant',
    keywords: 'AI 助手 模型 推荐',
    icon: Icons.auto_awesome,
  ),
  SettingsSearchItem(
    title: 'AI 设置',
    group: '功能',
    route: '/assistant/settings',
    keywords: 'API Key 模型 服务商',
    icon: Icons.key_outlined,
  ),
  SettingsSearchItem(
    title: '导入平台歌单',
    group: '音乐库',
    route: '/library/playlists/import',
    keywords: '歌单导入 导入 链接',
    icon: Icons.playlist_add,
  ),
  SettingsSearchItem(
    title: '目录监听',
    group: '音乐库',
    route: '/settings/directories',
    keywords: '目录监听 本地 扫描',
    icon: Icons.folder_outlined,
  ),
  SettingsSearchItem(
    title: '账号与登录',
    group: '账号',
    route: '/account',
    keywords: '账号 登录 资料',
    icon: Icons.person_outline,
  ),
];

/// 设置搜索页,与原型 SettingsSearchScreen 一致:
/// 标题或关键词包含输入即命中(去空格、大小写不敏感),空输入显示全部。
class SettingsSearchPage extends StatefulWidget {
  const SettingsSearchPage({
    super.key,
    this.initialQuery = '',
    this.backFallback = '/settings',
  });

  final String initialQuery;
  final String backFallback;

  @override
  State<SettingsSearchPage> createState() => _SettingsSearchPageState();
}

class _SettingsSearchPageState extends State<SettingsSearchPage> {
  late final TextEditingController _ctl;
  late String _query;

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery;
    _ctl = TextEditingController(text: widget.initialQuery);
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final q = SettingsSearchItem._normalize(_query);
    final results = q.isEmpty
        ? settingsSearchIndex
        : settingsSearchIndex.where((e) => e.matches(q)).toList();
    return SubPageScaffold(
      title: '设置搜索',
      backFallback: widget.backFallback,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: ext.border),
              boxShadow: NoraColors.cardShadow,
            ),
            child: Row(
              children: [
                Icon(Icons.search, size: 16, color: ext.textSecondary),
                const SizedBox(width: 9),
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    autofocus: true,
                    onChanged: (v) => setState(() => _query = v),
                    style: TextStyle(fontSize: 14, color: ext.textPrimary),
                    cursorColor: ext.accent,
                    decoration: InputDecoration(
                      hintText: '输入关键词,如「歌词」「缓存」',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        color: ext.textSecondary,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (results.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: EmptyState(
                title: '没有匹配的设置项',
                description: '换个关键词试试',
              ),
            )
          else
            for (final item in results) _ResultRow(item),
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow(this.item);

  final SettingsSearchItem item;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        label: item.title,
        child: InkWell(
          onTap: () => context.push(item.route),
          borderRadius: NoraRadii.medium,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(color: ext.border),
              boxShadow: NoraColors.cardShadow,
            ),
            child: Row(
              children: [
                Icon(item.icon, size: 16, color: ext.textSecondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: ext.textPrimary,
                    ),
                  ),
                ),
                Text(
                  item.group,
                  style: TextStyle(fontSize: 11, color: ext.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
