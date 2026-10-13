import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_search_history.dart';

/// 设置搜索索引项:[title] 标题、[group] 分组名、[route] 目标路由、
/// [keywords] 额外匹配关键词。
class SettingsSearchItem {
  /// 构造一条设置搜索索引项，各参数含义见类注释。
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

  /// 标题或关键词包含查询词即命中；[normalizedQuery] 需先经 _normalize 去空格并转小写。
  bool matches(String normalizedQuery) =>
      _normalize(title).contains(normalizedQuery) ||
      _normalize(keywords).contains(normalizedQuery);

  static String _normalize(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
}

/// 设置搜索索引表：覆盖外观、播放、系统、音乐库、账号等可跳转的设置入口；
/// 新增条目时 [SettingsSearchItem.route] 必须与 go_router 中的实际路由保持一致，否则点击会跳转失败。
const settingsSearchIndex = <SettingsSearchItem>[
  SettingsSearchItem(
    title: '主题模式',
    group: '外观与主题',
    route: '/settings',
    keywords: '主题 深色 浅色 跟随系统 外观',
    icon: Icons.brightness_6_outlined,
  ),
  SettingsSearchItem(
    title: '字体设置',
    group: '外观与主题',
    route: '/settings/theme/font',
    keywords: '字体 字体库 自定义字体 TTF OTF',
    icon: Icons.font_download_outlined,
  ),
  SettingsSearchItem(
    title: '播放模式',
    group: '外观与主题',
    route: '/settings/theme/playback',
    keywords: '沉浸模式 黑胶模式 封面渐变 纯封面 歌曲封面 播放器 外观',
    icon: Icons.album_outlined,
  ),
  SettingsSearchItem(
    title: '背景图片',
    group: '外观与主题',
    route: '/settings/theme/background',
    keywords: '背景 图片 JPG WebP 动图 壁纸',
    icon: Icons.wallpaper_outlined,
  ),
  SettingsSearchItem(
    title: '最高音质',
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
    title: '打开软件自动播放',
    group: '播放',
    route: '/settings',
    keywords: '启动 自动播放 队列 恢复 继续播放',
    icon: Icons.play_circle_outline,
  ),
  SettingsSearchItem(
    title: '自动换源',
    group: '播放',
    route: '/settings',
    keywords: '自动换源 换源 失败',
    icon: Icons.refresh,
  ),
  SettingsSearchItem(
    title: '失败继续下一首',
    group: '播放',
    route: '/settings',
    keywords: '失败 跳过 下一首 自动播放',
    icon: Icons.skip_next,
  ),
  SettingsSearchItem(
    title: 'Agent 配置',
    group: '智能助手',
    route: '/settings/agent',
    keywords: 'Agent 助手 AI 模型 API Key 语音 搜歌 播放 歌单',
    icon: Icons.auto_awesome_outlined,
  ),
  SettingsSearchItem(
    title: '音源管理',
    group: '播放',
    route: '/settings/sources',
    keywords: '音源 平台 自定义源 源管理',
    icon: Icons.settings_input_antenna,
  ),
  SettingsSearchItem(
    title: '存储与缓存',
    group: '下载与存储',
    route: '/settings/storage',
    keywords: '存储 缓存 清理',
    icon: Icons.download_rounded,
  ),
  SettingsSearchItem(
    title: '下载管理',
    group: '下载与存储',
    route: '/library/downloads',
    keywords: '下载 下载管理 任务 文件名格式 标签写入 歌词文件',
    icon: Icons.download_for_offline_outlined,
  ),
  SettingsSearchItem(
    title: 'NAS 备份',
    group: '设置',
    route: '/settings/nas-backup',
    keywords: 'NAS SMB 局域网 备份 同步 共享目录 自动备份',
    icon: Icons.cloud_upload_outlined,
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
    keywords: '导航 手势 预加载 滑动',
    icon: Icons.tune,
  ),
  SettingsSearchItem(
    title: '通知设置',
    group: '系统',
    route: '/settings/notifications',
    keywords: '通知 一起听 聊天 点歌 审批 消息',
    icon: Icons.notifications_outlined,
  ),
  SettingsSearchItem(
    title: '权限与后台运行',
    group: '系统',
    route: '/settings/permissions',
    keywords: '权限 悬浮窗 通知 后台 电池',
    icon: Icons.shield_outlined,
  ),
  SettingsSearchItem(
    title: '维护与诊断',
    group: '系统',
    route: '/settings/maintenance',
    keywords: '日志 诊断 维护 迁移',
    icon: Icons.build_outlined,
  ),
  SettingsSearchItem(
    title: '关于',
    group: '关于',
    route: '/settings/about',
    keywords: '更新 版本 关于',
    icon: Icons.system_update_alt_outlined,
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
class SettingsSearchPage extends ConsumerStatefulWidget {
  /// [initialQuery] 为进入页面时预填的查询词，[backFallback] 为返回栈为空时的兜底路由。
  const SettingsSearchPage({
    super.key,
    this.initialQuery = '',
    this.backFallback = '/settings',
  });

  final String initialQuery;
  final String backFallback;

  @override
  ConsumerState<SettingsSearchPage> createState() => _SettingsSearchPageState();
}

/// 设置搜索页状态：输入实时过滤索引，提交的查询写入搜索历史；历史仅在空输入时展示。
class _SettingsSearchPageState extends ConsumerState<SettingsSearchPage> {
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

  void _recordHistory(String query) {
    ref.read(settingsSearchHistoryProvider.notifier).add(query);
  }

  /// 回填历史词：手动同步输入框文本与光标位置（TextField 不受 setState 驱动），再刷新查询。
  void _applyHistory(String entry) {
    _recordHistory(entry);
    _ctl.value = TextEditingValue(
      text: entry,
      selection: TextSelection.collapsed(offset: entry.length),
    );
    setState(() => _query = entry);
  }

  /// 跳转结果页前先把当前查询写入历史，保证从设置页返回后历史不丢失。
  void _openResult(SettingsSearchItem item) {
    _recordHistory(_query);
    context.push(item.route);
  }

  void _clearHistory() {
    ref.read(settingsSearchHistoryProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final history = ref.watch(settingsSearchHistoryProvider);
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
              color: tokens.colors.surface,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: tokens.colors.hairline),
              boxShadow: tokens.elevation.raised,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.search,
                  size: 16,
                  color: tokens.colors.textSecondary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    autofocus: true,
                    onChanged: (v) => setState(() => _query = v),
                    onSubmitted: _recordHistory,
                    style: TextStyle(
                      fontSize: 14,
                      color: tokens.colors.textPrimary,
                    ),
                    cursorColor: tokens.colors.accent,
                    decoration: InputDecoration(
                      hintText: '输入关键词,如「歌词」「缓存」',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        color: tokens.colors.textSecondary,
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (q.isEmpty && history.isNotEmpty) ...[
            SectionTitle(
              '搜索历史',
              trailing: IconButton(
                tooltip: '清空搜索历史',
                icon: const Icon(Icons.delete_outline, size: 18),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                color: tokens.colors.textSecondary,
                onPressed: _clearHistory,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final entry in history)
                  ActionChip(
                    key: ValueKey('settings-search-history-$entry'),
                    avatar: Icon(
                      Icons.history,
                      size: 16,
                      color: tokens.colors.textSecondary,
                    ),
                    label: Text(entry),
                    onPressed: () => _applyHistory(entry),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (results.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: EmptyState(title: '没有匹配的设置项', description: '换个关键词试试'),
            )
          else
            for (final item in results)
              _ResultRow(item, onTap: () => _openResult(item)),
        ],
      ),
    );
  }
}

/// 单条搜索结果行：图标 + 标题 + 所属分组，点击跳转对应设置页。
class _ResultRow extends StatelessWidget {
  /// [onTap] 未提供时默认直接跳转条目路由。
  const _ResultRow(this.item, {this.onTap});

  final SettingsSearchItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        label: item.title,
        child: InkWell(
          onTap: onTap ?? () => context.push(item.route),
          borderRadius: BorderRadius.circular(tokens.shape.md),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: tokens.colors.surface,
              borderRadius: BorderRadius.circular(tokens.shape.md),
              border: Border.all(color: tokens.colors.hairline),
              boxShadow: tokens.elevation.raised,
            ),
            child: Row(
              children: [
                Icon(item.icon, size: 16, color: tokens.colors.textSecondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  item.group,
                  style: TextStyle(
                    fontSize: 11,
                    color: tokens.colors.textSecondary,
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
