import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';

class _SsItem {
  final String title;
  final String group;
  final String target;
  final String kw;
  final String icon;
  const _SsItem(this.title, this.group, this.target, this.kw, this.icon);
}

const _ssIndex = <_SsItem>[
  _SsItem(
    '主题模式',
    '外观与主题',
    'settings',
    '主题 深色 浅色 跟随系统 外观',
    '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2"/>',
  ),
  _SsItem(
    '背景光效',
    '外观与主题',
    'settings',
    '背景 光效 氛围',
    '<circle cx="12" cy="12" r="9"/><path d="M8 12h8"/>',
  ),
  _SsItem(
    '音质偏好',
    '播放',
    'audio-effects',
    '音质 无损 流畅 高品',
    '<path d="M9 18V6l12-3v12"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="15" r="3"/>',
  ),
  _SsItem(
    '均衡器与音效',
    '播放',
    'audio-effects',
    '均衡器 音效 DSP 低音 混响',
    '<path d="M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3"/>',
  ),
  _SsItem(
    '淡入淡出',
    '播放',
    'settings',
    '淡入淡出 过渡',
    '<path d="M3 12h4l2-7 4 14 2-7h6"/>',
  ),
  _SsItem(
    '自动换源',
    '播放',
    'settings',
    '自动换源 换源 失败',
    '<path d="M21 12a9 9 0 1 1-2.6-6.4L21 8"/><path d="M21 3v5h-5"/>',
  ),
  _SsItem(
    '存储与缓存',
    '下载与存储',
    'storage',
    '下载 存储 缓存 清理',
    '<path d="M12 3v12M6 11l6 6 6-6M4 21h16"/>',
  ),
  _SsItem(
    '下载管理',
    '音乐库',
    'downloads',
    '下载管理 任务',
    '<path d="M12 3v12M6 11l6 6 6-6M4 21h16"/>',
  ),
  _SsItem(
    '悬浮歌词',
    '歌词',
    'floating-lyrics',
    '悬浮歌词 桌面歌词',
    '<path d="M4 6h16M4 12h10M4 18h14"/>',
  ),
  _SsItem(
    '蓝牙歌词',
    '歌词',
    'bt-lyrics',
    '蓝牙歌词 车机 蓝牙',
    '<path d="M7 8l10 8-5 4V4l5 4L7 16"/>',
  ),
  _SsItem(
    '音源管理',
    '音源与插件',
    'sources',
    '音源 插件 自定义源 洛雪',
    '<circle cx="12" cy="12" r="5"/><path d="M12 2v4M12 18v4M2 12h4M18 12h4"/>',
  ),
  _SsItem(
    '云同步',
    '备份与同步',
    'cloud-sync',
    '云同步 备份 恢复 导出 导入',
    '<path d="M21 12a9 9 0 1 1-2.6-6.4L21 8"/><path d="M21 3v5h-5"/>',
  ),
  _SsItem(
    'LX 同步',
    '备份与同步',
    'lx-sync',
    'LX 同步 桌面端 洛雪同步',
    '<path d="M4 9a8 8 0 0 1 14.9-3M20 15a8 8 0 0 1-14.9 3"/>',
  ),
  _SsItem(
    '全局字号',
    '导航与交互',
    'nav-settings',
    '字号 字体大小',
    '<path d="M4 20h16M6 16l6-12 6 12"/>',
  ),
  _SsItem(
    '导航与交互',
    '导航与交互',
    'nav-settings',
    '导航 底部 侧边 手势 预加载 滑动',
    '<path d="M4 6h16M4 12h16M4 18h10"/>',
  ),
  _SsItem(
    '权限与后台运行',
    '系统',
    'system-access',
    '权限 悬浮窗 通知 后台 电池',
    '<path d="M12 3l7 3v5c0 4.5-3 8.5-7 10-4-1.5-7-5.5-7-10V6l7-3z"/>',
  ),
  _SsItem(
    'DLNA 投屏',
    '系统',
    'cast',
    '投屏 DLNA 电视 音箱',
    '<rect x="2" y="4" width="20" height="13" rx="2"/><path d="M8 21h8M12 17v4"/>',
  ),
  _SsItem(
    '维护与诊断',
    '系统',
    'maintenance',
    '日志 诊断 维护 迁移',
    '<path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 0 0 5.4-5.4L14 13l-3-3 3.7-3.7z"/>',
  ),
  _SsItem(
    '检查更新与关于',
    '关于',
    'update',
    '更新 版本 关于',
    '<path d="M12 3l8 4.5v9L12 21l-8-4.5v-9L12 3z"/>',
  ),
  _SsItem(
    '听歌识曲',
    '功能',
    'recognition',
    '听歌识曲 识别',
    '<path d="M12 15a3 3 0 0 0 3-3V6a3 3 0 1 0-6 0v6a3 3 0 0 0 3 3z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2M12 19v3"/>',
  ),
  _SsItem(
    'AI 助手',
    '功能',
    'assistant',
    'AI 助手 模型 推荐',
    '<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9L12 3z"/>',
  ),
  _SsItem(
    'AI 设置',
    '功能',
    'assistant-settings',
    'API Key 模型 服务商',
    '<circle cx="8" cy="15" r="4"/><path d="M10.8 12.2L20 3M15 5l3 3M18 2l2 2"/>',
  ),
  _SsItem(
    '分享创建',
    '功能',
    'share-create',
    '分享 链接 海报',
    '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="M8.6 10.5l6.8-4M8.6 13.5l6.8 4"/>',
  ),
  _SsItem(
    '导入平台歌单',
    '音乐库',
    'pl-import',
    '歌单导入 导入 链接',
    '<path d="M12 3v12M6 9l6-6 6 6M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2"/>',
  ),
  _SsItem(
    '目录监听',
    '音乐库',
    'dir-monitor',
    '目录监听 本地 扫描',
    '<path d="M3 7a2 2 0 0 1 2-2h4l2 3h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7z"/>',
  ),
  _SsItem(
    '账号与登录',
    '账号',
    'account',
    '账号 登录 资料',
    '<circle cx="12" cy="8" r="4"/><path d="M4 21v-1a8 8 0 0 1 16 0v1"/>',
  ),
];

class SettingsSearchScreen extends StatefulWidget {
  const SettingsSearchScreen({super.key});

  @override
  State<SettingsSearchScreen> createState() => _SettingsSearchScreenState();
}

class _SettingsSearchScreenState extends State<SettingsSearchScreen> {
  final _ctl = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final results = q.isEmpty
        ? _ssIndex
        : _ssIndex
              .where(
                (e) =>
                    ('${e.title} ${e.group} ${e.kw}').toLowerCase().contains(q),
              )
              .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('设置搜索'),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: C.surfaceBorder),
          ),
          child: Row(
            children: [
              AppSvg(
                '<circle cx="11" cy="11" r="7"/><path d="M21 21l-4.3-4.3"/>',
                size: 16,
                color: C.text2,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: TextField(
                  controller: _ctl,
                  autofocus: true,
                  onChanged: (v) => setState(() => _q = v),
                  style: ts(14),
                  cursorColor: C.accent,
                  decoration: InputDecoration(
                    hintText: '输入关键词,如「歌词」「缓存」',
                    hintStyle: ts(14, color: C.text2),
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
          Padding(
            padding: const EdgeInsets.only(top: 60),
            child: Column(
              children: [
                Text(
                  '没有匹配的设置项',
                  style: ts(14, w: FontWeight.w600, color: C.text2),
                ),
                const SizedBox(height: 6),
                Text('换个关键词试试,如「歌词」「缓存」', style: ts(11, color: C.text2)),
              ],
            ),
          )
        else
          for (var i = 0; i < results.length; i++)
            RiseIn(index: i, child: _SsRow(results[i])),
      ],
    );
  }
}

class _SsRow extends StatelessWidget {
  final _SsItem item;
  const _SsRow(this.item);

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => go(item.target),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Row(
          children: [
            AppSvg(item.icon, size: 16, color: C.text2),
            const SizedBox(width: 12),
            Expanded(
              child: Text(item.title, style: ts(14, w: FontWeight.w600)),
            ),
            Text(item.group, style: ts(11, color: C.text2)),
          ],
        ),
      ),
    );
  }
}
