import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../data/real_data.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';

/// 当前「本地歌曲操作」弹层的目标歌曲(由 local_music 打开前赋值)
Song? localSheetSong;

/// 音源选择弹层上下文:'discover' / 'search' / 'lt'(一起听点歌)
String srcPickFor = 'discover';

const _discoverSrcs = [
  ('all', '聚合'),
  ('kw', '酷我'),
  ('kg', '酷狗'),
  ('tx', 'QQ'),
  ('wy', '网易'),
  ('mg', '咪咕'),
];

/// 平台圆形 logo(与导入歌单页一致)
Widget srcLogo(String code, {double size = 26}) {
  Widget brandMark(String bg, Widget mark) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AppSvg(
            '<circle cx="15" cy="15" r="13.5" fill="$bg"/>',
            viewBox: '0 0 30 30',
            size: size,
          ),
          mark,
        ],
      ),
    );
  }

  switch (code) {
    case 'all':
      return AppSvg(
        '<circle cx="15" cy="15" r="13.5" fill="#3B82F6"/>'
        '<g stroke="#fff" stroke-width="2.2" fill="none">'
        '<rect x="9.2" y="9.2" width="4.6" height="4.6" rx="1.2"/>'
        '<rect x="16.2" y="9.2" width="4.6" height="4.6" rx="1.2"/>'
        '<rect x="9.2" y="16.2" width="4.6" height="4.6" rx="1.2"/>'
        '<rect x="16.2" y="16.2" width="4.6" height="4.6" rx="1.2"/></g>',
        viewBox: '0 0 30 30',
        size: size,
      );
    case 'kw':
    case 'kg':
      final isKw = code == 'kw';
      return brandMark(
        isKw ? '#FFD100' : '#2E6BE6',
        Text(
          'K',
          style: TextStyle(
            fontSize: size * 0.46,
            fontWeight: FontWeight.w800,
            color: isKw ? const Color(0xFFE62117) : Colors.white,
            decoration: TextDecoration.none,
            height: 1,
          ),
        ),
      );
    case 'tx':
      return brandMark(
        '#31C27C',
        AppSvg(
          '<path d="M12.5 7.5v9a3.4 3.4 0 1 0 2 3.1V12h3.5v-2.7h-3.5V8z" fill="#FFEB3B"/>',
          viewBox: '0 0 30 30',
          size: size,
        ),
      );
    case 'wy':
      return brandMark(
        '#EC4141',
        AppSvg(
          '<path d="M8.5 17.5a6.5 6.5 0 0 1 13 0" stroke="#fff" stroke-width="1.7" fill="none" stroke-linecap="round"/><path d="M11.5 17.5a3.5 3.5 0 0 1 7 0" stroke="#fff" stroke-width="1.7" fill="none" stroke-linecap="round"/><circle cx="15" cy="18.4" r="1.4" fill="#fff"/>',
          viewBox: '0 0 30 30',
          size: size,
        ),
      );
    case 'mg':
      return brandMark(
        '#E60026',
        AppSvg(
          '<path d="M12.6 8.5v8.2a3.1 3.1 0 1 0 2 2.8V13h3.4v-2.3h-3.4V8.6z" fill="#fff"/>',
          viewBox: '0 0 30 30',
          size: size,
        ),
      );
    default:
      return brandMark(
        '#121216',
        AppSvg(
          '<rect x="7.5" y="12" width="2.6" height="7" rx="1.3" fill="#2EE6A8"/><rect x="11.7" y="9" width="2.6" height="10" rx="1.3" fill="#22D3EE"/><rect x="15.9" y="12.5" width="2.6" height="6.5" rx="1.3" fill="#5B8CFF"/><rect x="20.1" y="10.5" width="2.6" height="8.5" rx="1.3" fill="#2EE6A8"/>',
          viewBox: '0 0 30 30',
          size: size,
        ),
      );
  }
}

String srcNameOf(String code) => _discoverSrcs
    .firstWhere((s) => s.$1 == code, orElse: () => ('all', '聚合'))
    .$2;

/* ---------- 音源选择 ---------- */
Future<void> sheetSrcPick(BuildContext context) {
  final cur = switch (srcPickFor) {
    'search' => appState.searchSrc,
    'lt' => appState.ltSrc,
    _ => appState.discoverSrc,
  };
  return showAppSheet(
    context,
    title: '选择音源',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in _discoverSrcs)
          SheetItem(
            icon: srcLogo(s.$1),
            label: s.$2,
            trailing: cur == s.$1
                ? AppSvg(
                    '<path d="M4 12.5l5 5L20 6.5"/>',
                    size: 16,
                    color: C.accent,
                    strokeWidth: 3,
                  )
                : null,
            onTap: () {
              switch (srcPickFor) {
                case 'search':
                  appState.searchSrc = s.$1;
                case 'lt':
                  appState.ltSrc = s.$1;
                default:
                  appState.discoverSrc = s.$1;
              }
              appState.refresh();
              Navigator.of(context).pop();
              toast('已切换至「${s.$2}」音源');
            },
          ),
      ],
    ),
  );
}

/* ---------- 全部榜单 ---------- */
void sheetChartList(BuildContext context) {
  final charts = REAL_CHARTS.isNotEmpty ? REAL_CHARTS : CHARTS;
  showAppSheet(
    context,
    title: '全部榜单',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in charts)
          Pressable(
            onTap: () {
              Navigator.of(context).pop();
              go('pl-detail', arguments: PlaylistTarget(c.id, isChart: true));
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    c.grad[0].withValues(alpha: 0.28),
                    c.grad[1].withValues(alpha: 0.08),
                  ],
                ),
                borderRadius: BorderRadius.circular(kRadiusM),
                border: Border.all(color: c.grad[0].withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name, style: ts(15, w: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(
                          c.update +
                              (c.plays.isNotEmpty ? ' · ${c.plays} 次播放' : ''),
                          style: ts(11.5, color: C.text2),
                        ),
                      ],
                    ),
                  ),
                  AppSvg(
                    '<path d="M9 6l6 6-6 6"/>',
                    size: 18,
                    color: C.text.withValues(alpha: 0.9),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/* ---------- 新建歌单 ---------- */
const plcCovers = [
  ['#3B82F6', '#22D3EE'],
  ['#8B5CF6', '#EC4899'],
  ['#F59E0B', '#EF4444'],
  ['#34D399', '#0EA5E9'],
  ['#1E3A8A', '#38BDF8'],
  ['#64748B', '#334155'],
];

void sheetPlCreate(BuildContext context, {List<String> songIds = const []}) {
  showAppSheet(context, title: '新建歌单', child: _PlCreateBody(songIds));
}

class _PlCreateBody extends StatefulWidget {
  final List<String> songIds;
  const _PlCreateBody(this.songIds);

  @override
  State<_PlCreateBody> createState() => _PlCreateBodyState();
}

class _PlCreateBodyState extends State<_PlCreateBody> {
  final _name = TextEditingController();
  final _desc = TextEditingController();
  int _coverIdx = 0;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _create() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      toast('请输入歌单名称');
      return;
    }
    if (appState.userPl.any((p) => p.name == name)) {
      toast('已有同名歌单');
      return;
    }
    final pl = Playlist(
      id: 'u${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      desc: _desc.text.trim(),
      songIds: songIdsOf(widget.songIds),
      count: songIdsOf(widget.songIds).length,
      cover: [
        hexColor(plcCovers[_coverIdx][0]),
        hexColor(plcCovers[_coverIdx][1]),
      ],
    );
    appState.userPl.insert(0, pl);
    appState.refresh();
    Navigator.of(context).pop();
    toast('已创建歌单「$name」');
    go('pl-user', arguments: pl.id);
  }

  @override
  Widget build(BuildContext context) {
    final colors = [
      hexColor(plcCovers[_coverIdx][0]),
      hexColor(plcCovers[_coverIdx][1]),
    ];
    final name = _name.text.trim();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CoverArt(
              colors: colors,
              title: name.isEmpty ? '新' : name,
              size: 64,
              radius: 16,
              fontSize: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: [
                  _field(
                    '<path d="M9 18V6l12-3v12"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="15" r="3"/>',
                    _name,
                    '歌单名称(必填)',
                    30,
                    () => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  _field(
                    '<path d="M17 3l4 4L8 20l-5 1 1-5L17 3z"/>',
                    _desc,
                    '简介(选填)',
                    40,
                    () => setState(() {}),
                  ),
                ],
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Text(
            '封面颜色',
            style: ts(12, w: FontWeight.w600, color: C.text2),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < plcCovers.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Pressable(
                onTap: () => setState(() => _coverIdx = i),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        hexColor(plcCovers[i][0]),
                        hexColor(plcCovers[i][1]),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: i == _coverIdx
                        ? Border.all(color: Colors.white, width: 2.5)
                        : null,
                    boxShadow: i == _coverIdx
                        ? [
                            BoxShadow(
                              color: hexColor(plcCovers[i][0])
                                  .withValues(alpha: 0.5),
                              blurRadius: 10,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(
            children: [
              Expanded(
                child: AppButton(
                  '取消',
                  ghost: true,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: AppButton('创建歌单', onTap: _create)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _field(
    String icon,
    TextEditingController ctrl,
    String hint,
    int maxLen,
    VoidCallback onChange,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Row(
        children: [
          AppSvg(icon, size: 16, color: C.text2),
          const SizedBox(width: 9),
          Expanded(
            child: TextField(
              controller: ctrl,
              maxLength: maxLen,
              onChanged: (_) => onChange(),
              style: ts(13.5),
              cursorColor: C.accent,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: ts(13.5, color: C.text2),
                border: InputBorder.none,
                isDense: true,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/* ---------- 加入歌单 Picker ---------- */
void sheetPlPick(BuildContext context) {
  final song = appState.actionSong ?? appState.currentSong;
  if (song == null) {
    toast('请先选择歌曲');
    return;
  }
  showAppSheet(
    context,
    title: '加入歌单',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final pl in appState.userPl)
          SheetItem(
            icon: CoverArt(
              colors: pl.cover,
              title: pl.name,
              asset: pl.coverAsset,
              size: 44,
              fontSize: 17,
            ),
            label: pl.name,
            trailing: AppSvg(
              '<path d="M12 5v14M5 12h14"/>',
              size: 18,
              color: C.text2,
            ),
            onTap: () {
              appState.addSongsToPlaylist(pl.id, [song.id]);
              Navigator.of(context).pop();
              toast('已加入歌单「${pl.name}」');
            },
          ),
        SheetItem(
          icon: AppSvg('<path d="M12 5v14M5 12h14"/>', size: 18, color: C.text),
          label: '新建歌单',
          onTap: () {
            Navigator.of(context).pop();
            sheetPlCreate(context, songIds: [song.id]);
          },
        ),
      ],
    ),
  );
}

/* ---------- 本地歌曲操作 ---------- */
void sheetLocalSongActions(BuildContext context) {
  final s = localSheetSong;
  showAppSheet(
    context,
    title: s == null ? '本地歌曲' : '${s.title} - ${s.artist}',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetItem(
          icon: AppSvg(
            '<path d="M3 12V4a1 1 0 0 1 1-1h8l9 9-9 9-9-9z"/><circle cx="8" cy="8" r="1.5"/>',
            size: 18,
            color: C.text,
          ),
          label: '标签编辑',
          trailing: const AppBadge('开发中', kind: 'dev'),
          onTap: () {
            Navigator.of(context).pop();
            toast('标签编辑功能开发中');
          },
        ),
        SheetItem(
          icon: AppSvg(
            '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7z"/>',
            size: 18,
            color: C.text,
          ),
          label: '查看路径',
          onTap: () {
            Navigator.of(context).pop();
            toast('/storage/emulated/0/Music/${s?.title ?? ''}.flac');
          },
        ),
        SheetItem(
          icon: AppSvg(
            '<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9L12 3z"/>',
            size: 18,
            color: C.text,
          ),
          label: '在线匹配封面歌词',
          trailing: const AppBadge('开发中', kind: 'dev'),
          onTap: () {
            Navigator.of(context).pop();
            toast('在线匹配封面歌词功能开发中');
          },
        ),
        SheetItem(
          icon: AppSvg(
            '<path d="M4 7h16M9 7V5a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2M6 7l1 13a1 1 0 0 0 1 1h8a1 1 0 0 0 1-1l1-13"/>',
            size: 18,
            color: C.danger,
          ),
          label: '从列表移除',
          color: C.danger,
          onTap: () {
            Navigator.of(context).pop();
            toast('已从列表移除「${s?.title ?? ''}」(不删除文件)');
          },
        ),
      ],
    ),
  );
}
