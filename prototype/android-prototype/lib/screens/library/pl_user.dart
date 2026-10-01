import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/dialog.dart';
import '../../widgets/icons.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';

class PlUserScreen extends StatefulWidget {
  const PlUserScreen({super.key});

  @override
  State<PlUserScreen> createState() => _PlUserScreenState();
}

class _PlUserScreenState extends State<PlUserScreen> {
  static const _sortNames = {'time': '按添加时间', 'title': '按歌名', 'artist': '按歌手'};
  String _sort = 'time';
  String _query = '';
  bool _menuOpen = false;
  final TextEditingController _ctl = TextEditingController();

  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
    _ctl.addListener(() {
      final q = _ctl.text.trim();
      if (q != _query) setState(() => _query = q);
    });
  }

  void _onState() => setState(() {});

  @override
  void dispose() {
    appState.removeListener(_onState);
    _ctl.dispose();
    super.dispose();
  }

  Playlist get _pl {
    final id = router.arguments as String?;
    return appState.userPl.firstWhere(
      (p) => p.id == id,
      orElse: () => appState.userPl.isNotEmpty
          ? appState.userPl.first
          : USER_PL_FALLBACK.first,
    );
  }

  List<String> get _ids => _pl.songIds;

  List<Song> get _songs {
    final ids = List<String>.of(_ids);
    if (_sort != 'time') {
      ids.sort((a, b) {
        final sa = findSong(a);
        final sb = findSong(b);
        final ka = _sort == 'title' ? (sa?.title ?? '') : (sa?.artist ?? '');
        final kb = _sort == 'title' ? (sb?.title ?? '') : (sb?.artist ?? '');
        return ka.compareTo(kb);
      });
    }
    var list = ids.map((id) => findSong(id)).whereType<Song>().toList();
    if (_query.isNotEmpty) {
      list = list
          .where((s) => s.title.contains(_query) || s.artist.contains(_query))
          .toList();
    }
    return list;
  }

  void _setSort(String k) => setState(() {
    _sort = k;
    _menuOpen = false;
    toast('已按「${_sortNames[k]}」排序');
  });

  // 编辑歌单信息(名称/简介),保存后替换 appState.userPl 中的条目
  void _edit() {
    showAppSheet(
      context,
      title: '编辑歌单信息',
      child: _PlEditBody(pl: _pl, onSave: _saveEdit),
    );
  }

  void _saveEdit(String name, String desc) {
    final pl = _pl;
    if (appState.userPl.any((p) => p.name == name && p.id != pl.id)) {
      toast('已有同名歌单');
      return;
    }
    final updated = Playlist(
      id: pl.id,
      name: name,
      desc: desc,
      plays: pl.plays,
      count: pl.count,
      creator: pl.creator,
      src: pl.src,
      cover: pl.cover,
      coverAsset: pl.coverAsset,
      songIds: pl.songIds,
    );
    final i = appState.userPl.indexWhere((p) => p.id == pl.id);
    if (i >= 0) {
      appState.userPl[i] = updated;
    } else {
      appState.userPl.add(updated);
    }
    appState.refresh();
    Navigator.of(context).pop();
    toast('歌单信息已更新');
  }

  void _share() {
    final pl = _pl;
    showAppSheet(
      context,
      title: '分享歌单',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetItem(
            icon: const AppSvg(
              '<path d="M10 14a5 5 0 0 0 7.1 0l3-3a5 5 0 0 0-7.1-7.1l-1.5 1.5M14 10a5 5 0 0 0-7.1 0l-3 3a5 5 0 0 0 7.1 7.1l1.5-1.5"/>',
              size: 18,
            ),
            label: '复制分享链接',
            onTap: () {
              Clipboard.setData(
                ClipboardData(text: 'https://noramusic.app/playlist/${pl.id}'),
              );
              Navigator.of(context).pop();
              toast('链接已复制,去粘贴给好友吧');
            },
          ),
          SheetItem(
            icon: const AppSvg(
              '<rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/>',
              size: 18,
            ),
            label: '复制歌单名',
            onTap: () {
              Clipboard.setData(ClipboardData(text: pl.name));
              Navigator.of(context).pop();
              toast('歌单名已复制');
            },
          ),
        ],
      ),
    );
  }

  void _more() {
    showAppSheet(
      context,
      title: '更多操作',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetItem(
            icon: const AppSvg('<path d="M4 6h16M4 12h16M4 18h10"/>', size: 18),
            label: '复制歌曲列表',
            onTap: () {
              final songs = _songs;
              if (songs.isEmpty) {
                Navigator.of(context).pop();
                toast('歌单还是空的,没有可复制的歌曲');
                return;
              }
              Clipboard.setData(
                ClipboardData(
                  text: songs.map((s) => '${s.title} - ${s.artist}').join('\n'),
                ),
              );
              Navigator.of(context).pop();
              toast('已复制 ${songs.length} 首歌曲');
            },
          ),
          SheetItem(
            icon: const AppSvg(
              '<path d="M4 7h16M9 7V5a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2M6.5 7l.8 12a2 2 0 0 0 2 1.9h5.4a2 2 0 0 0 2-1.9l.8-12"/>',
              size: 18,
            ),
            label: '删除歌单',
            color: C.danger,
            onTap: () {
              Navigator.of(context).pop();
              _delete();
            },
          ),
        ],
      ),
    );
  }

  Future<void> _delete() async {
    final pl = _pl;
    final ok = await showAppDialog(
      context,
      title: '删除歌单',
      message: '删除「${pl.name}」后不可恢复,歌单内的收藏不受影响。',
      okText: '删除',
      danger: true,
    );
    if (ok == true && mounted) {
      appState.userPl.removeWhere((p) => p.id == pl.id);
      appState.refresh();
      back();
      toast('已删除歌单「${pl.name}」');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pl = _pl;
    final ids = _ids;
    final songs = _songs;
    final desc = pl.desc.isNotEmpty ? pl.desc : '还没有简介,点编辑按钮补充。';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_menuOpen) setState(() => _menuOpen = false);
      },
      child: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            children: [
              const SubPageTop('自建歌单'),
              RiseIn(
                index: 0,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    CoverArt(
                      colors: pl.cover,
                      title: pl.name,
                      asset: pl.coverAsset,
                      size: 92,
                      radius: kRadiusM,
                      fontSize: 32,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pl.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(19, w: FontWeight.w800),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            desc,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: ts(12, color: C.text2, height: 1.6),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${ids.length} 首 · 更新于 3 天前',
                            style: numTs(11, color: C.text2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              RiseIn(
                index: 1,
                child: Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        '播放全部',
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        icon: const AppSvg(
                          '<path d="${AppIconPaths.play}"/>',
                          size: 15,
                          color: Colors.white,
                          filled: true,
                        ),
                        onTap: () {
                          if (songs.isEmpty) {
                            toast('歌单还是空的,先添加歌曲吧');
                            return;
                          }
                          if (songs.isNotEmpty) {
                            appState.playQueue(
                              songs,
                              contextId: 'playlist:${pl.id}',
                              contextTitle: pl.name,
                            );
                          }
                          toast('整单播放:${pl.name}');
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    _actBtn(
                      AppSvg(
                        '<path d="M17 3l4 4L8 20l-5 1 1-5L17 3z"/>',
                        size: 18,
                        color: C.text,
                      ),
                      _edit,
                    ),
                    const SizedBox(width: 10),
                    _actBtn(
                      AppSvg(AppIconPaths.share, size: 18, color: C.text),
                      _share,
                    ),
                    const SizedBox(width: 10),
                    _actBtn(
                      AppSvg(AppIconPaths.more, size: 18, color: C.text),
                      _more,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              RiseIn(
                index: 2,
                child: Row(
                  children: [
                    Pressable(
                      onTap: () => setState(() => _menuOpen = !_menuOpen),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: C.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: C.surfaceBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppSvg(
                              '<path d="M4 6h16M7 12h10M10 18h4"/>',
                              size: 14,
                              color: C.text,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _sortNames[_sort]!,
                              style: ts(12, w: FontWeight.w600),
                            ),
                            const SizedBox(width: 6),
                            AppSvg(
                              AppIconPaths.chevronDown,
                              size: 12,
                              color: C.text2,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: C.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: C.surfaceBorder),
                        ),
                        child: Row(
                          children: [
                            AppSvg(
                              AppIconPaths.search,
                              size: 14,
                              color: C.text2,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _ctl,
                                style: ts(13),
                                decoration: InputDecoration.collapsed(
                                  hintText: '搜索歌单内歌曲',
                                  hintStyle: ts(13, color: C.text2),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              if (ids.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 44,
                  ),
                  child: Column(
                    children: [
                      Opacity(
                        opacity: 0.45,
                        child: AppSvg(
                          '<path d="M9 18V6l12-3v12"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="15" r="3"/>',
                          size: 42,
                          color: C.text2,
                          strokeWidth: 1.6,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text('歌单还是空的', style: ts(15, w: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(
                        '去收藏里勾选歌曲,加入这个歌单',
                        style: ts(12, color: C.text2, height: 1.6),
                      ),
                      const SizedBox(height: 12),
                      AppButton(
                        '去添加歌曲',
                        fontSize: 13,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        onTap: () {
                          go('favorites');
                          toast('勾选歌曲后点「加入歌单」');
                        },
                      ),
                    ],
                  ),
                )
              else if (songs.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 44),
                  child: Center(
                    child: Text(
                      '歌单内未找到「$_query」',
                      style: ts(13, color: C.text2),
                    ),
                  ),
                )
              else
                for (var i = 0; i < songs.length; i++)
                  RiseIn(
                    index: i,
                    child: SongRow(
                      song: songs[i],
                      rank: i + 1,
                      showActions: true,
                      onTap: () {
                        appState.playQueue(
                          songs,
                          contextId: 'playlist:${pl.id}',
                          contextTitle: pl.name,
                          startIndex: i,
                        );
                        toast('正在播放:${songs[i].title}');
                      },
                    ),
                  ),
              if (pl.src.isNotEmpty)
                RiseIn(index: songs.length + 1, child: _refreshRow()),
            ],
          ),
          if (_menuOpen)
            Positioned(
              top: 300,
              left: 18,
              child: Glass(
                radius: kRadiusM,
                padding: const EdgeInsets.all(6),
                shadow: C.shadow,
                child: SizedBox(
                  width: 150,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final k in const ['time', 'title', 'artist'])
                        Pressable(
                          onTap: () => _setSort(k),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(kRadiusS),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _sortNames[k]!,
                                    style: ts(
                                      13,
                                      w: FontWeight.w500,
                                      color: _sort == k ? C.accent : C.text,
                                    ),
                                  ),
                                ),
                                Opacity(
                                  opacity: _sort == k ? 1 : 0,
                                  child: AppSvg(
                                    '<path d="M5 13l4 4L19 7"/>',
                                    size: 14,
                                    color: _sort == k ? C.accent : C.text,
                                    strokeWidth: 2.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _actBtn(Widget icon, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: C.surfaceBorder),
        ),
        alignment: Alignment.center,
        child: icon,
      ),
    );
  }

  Widget _refreshRow() {
    return Pressable(
      onTap: () => go('pl-refresh', arguments: _pl.id),
      child: Container(
        margin: const EdgeInsets.only(top: 18),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: C.warn.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: C.warn.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppSvg(
              '<path d="M21 12a9 9 0 1 1-2.6-6.4L21 8"/><path d="M21 3v5h-5"/>',
              size: 15,
              color: C.warn,
            ),
            const SizedBox(width: 8),
            Text(
              '检查更新 · 对比平台原版',
              style: ts(13, w: FontWeight.w600, color: C.warn),
            ),
            const SizedBox(width: 8),
            const AppBadge('开发中', kind: 'dev'),
          ],
        ),
      ),
    );
  }
}

// 编辑歌单信息弹层:封面预览 + 名称/简介输入
class _PlEditBody extends StatefulWidget {
  final Playlist pl;
  final void Function(String name, String desc) onSave;
  const _PlEditBody({required this.pl, required this.onSave});

  @override
  State<_PlEditBody> createState() => _PlEditBodyState();
}

class _PlEditBodyState extends State<_PlEditBody> {
  late final TextEditingController _name;
  late final TextEditingController _desc;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.pl.name);
    _desc = TextEditingController(text: widget.pl.desc);
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      toast('请输入歌单名称');
      return;
    }
    widget.onSave(name, _desc.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CoverArt(
              colors: widget.pl.cover,
              title: _name.text.trim().isEmpty ? widget.pl.name : _name.text,
              asset: widget.pl.coverAsset,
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
                  ),
                  const SizedBox(height: 10),
                  _field(
                    '<path d="M17 3l4 4L8 20l-5 1 1-5L17 3z"/>',
                    _desc,
                    '简介(选填)',
                    40,
                  ),
                ],
              ),
            ),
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
              Expanded(child: AppButton('保存', onTap: _save)),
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
              onChanged: (_) => setState(() {}),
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
