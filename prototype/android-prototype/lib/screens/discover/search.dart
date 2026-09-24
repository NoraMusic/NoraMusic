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
import '../../widgets/dialog.dart';
import '../../widgets/icons.dart';
import '../../widgets/toast.dart';
import '../main/discover_screen.dart';
import 'discover_sheets.dart';
import '../sheets/sheet_registry.dart';

const _kSearchPageSize = 6;

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _ctl = TextEditingController();
  final FocusNode _focus = FocusNode();

  String _state = 'default'; // default | suggest | result
  String _seg = 'song'; // song | pl | artist
  String _sugQ = '';
  int _page = 1;

  List<Song> get _allSongs =>
      allSongs.where((s) => s.source != 'local').toList();

  List<Playlist> get _allPls =>
      REAL_PLAYLISTS.isNotEmpty ? REAL_PLAYLISTS : PLAYLISTS;

  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() => setState(() {});

  @override
  void dispose() {
    appState.removeListener(_onState);
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _addHist(String kw) {
    appState.searchHistory = [
      kw,
      ...appState.searchHistory.where((h) => h != kw),
    ].take(10).toList();
  }

  void _onInput(String v) {
    final q = v.trim();
    setState(() {
      if (q.isEmpty) {
        _state = 'default';
      } else {
        _state = 'suggest';
        _sugQ = q;
      }
    });
  }

  void _search(String raw) {
    final q = raw.trim();
    if (q.isEmpty) return;
    final kw = q.split(' - ').first.split('(').first;
    _ctl.text = kw;
    _ctl.selection = TextSelection.collapsed(offset: kw.length);
    _addHist(kw);
    _focus.unfocus();
    setState(() {
      _state = 'result';
      _page = 1;
    });
  }

  void _clearInput() {
    _ctl.clear();
    setState(() => _state = 'default');
  }

  Future<void> _clearHist() async {
    final ok = await showAppDialog(
      context,
      title: '清空搜索历史',
      message: '将删除全部 ${appState.searchHistory.length} 条搜索记录,该操作不可恢复。',
      danger: true,
    );
    if (ok != true || !mounted) return;
    setState(() => appState.searchHistory = []);
    toast('搜索历史已清空');
  }

  void _playResult(Song s) {
    final results = _filtered;
    appState.playQueue(
      results,
      contextId: 'search:${_ctl.text.trim()}',
      contextTitle: '搜索结果',
      startIndex: results.indexOf(s),
    );
    toast('正在播放:${s.title}');
    final kw = _ctl.text.trim();
    if (kw.isNotEmpty) setState(() => _addHist(kw));
  }

  List<Song> get _filtered {
    final q = _ctl.text.trim();
    var list = _allSongs
        .where(
          (s) =>
              q.isEmpty ||
              s.title.contains(q) ||
              s.artist.contains(q) ||
              s.album.contains(q),
        )
        .toList();
    if (appState.searchSrc != 'all') {
      list = list.where((s) => s.source == appState.searchSrc).toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        _bar(),
        if (_state == 'default') ..._defaultPane(),
        if (_state == 'suggest') ..._suggestPane(),
        if (_state == 'result') ..._resultPane(),
      ],
    );
  }

  Widget _bar() {
    final hasText = _ctl.text.isNotEmpty;
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: C.accent),
              boxShadow: [
                BoxShadow(
                  color: C.accent.withValues(alpha: 0.14),
                  blurRadius: 0,
                  spreadRadius: 3,
                ),
              ],
            ),
            child: Row(
              children: [
                SrcChip(
                  value: appState.searchSrc,
                  onTap: () {
                    srcPickFor = 'search';
                    openSheet(context, 'src-pick');
                  },
                ),
                const SizedBox(width: 9),
                AppSvg(AppIconPaths.search, size: 16, color: C.text2),
                const SizedBox(width: 9),
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    focusNode: _focus,
                    autofocus: true,
                    style: ts(14),
                    cursorColor: C.accent,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration.collapsed(
                      hintText: '搜索歌曲、歌手、歌单…',
                      hintStyle: ts(14, color: C.text2),
                    ),
                    onChanged: _onInput,
                    onSubmitted: _search,
                  ),
                ),
                if (hasText) ...[
                  const SizedBox(width: 9),
                  Pressable(
                    onTap: _clearInput,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: C.surface2,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: AppSvg(
                        '<path d="M6 6l12 12M18 6L6 18"/>',
                        size: 11,
                        color: C.text2,
                        strokeWidth: 2.5,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Pressable(
          onTap: back,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Text('取消', style: ts(14, color: C.text2)),
          ),
        ),
      ],
    );
  }

  List<Widget> _defaultPane() {
    return [
      const SizedBox(height: 18),
      const SectionTitle('热门搜索'),
      const SizedBox(height: 12),
      Wrap(
        spacing: 9,
        runSpacing: 9,
        children: [for (final (w, hot) in HOT_WORDS) _tag(w, hot)],
      ),
      const SizedBox(height: 14),
      SectionTitle(
        '搜索历史',
        trailing: Pressable(
          onTap: _clearHist,
          child: Text(
            '清空',
            style: ts(12, w: FontWeight.w500, color: C.text2),
          ),
        ),
      ),
      const SizedBox(height: 4),
      if (appState.searchHistory.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Text('暂无搜索历史', style: ts(12, color: C.text2)),
        )
      else
        for (final h in appState.searchHistory) _histRow(h),
    ];
  }

  Widget _tag(String w, bool hot) {
    return Pressable(
      onTap: () => _search(w),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hot) ...[
              Container(
                width: 15,
                height: 15,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: AppColors.hotDot,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                alignment: Alignment.center,
                child: Text(
                  '热',
                  style: ts(
                    9,
                    w: FontWeight.w800,
                    color: Colors.white,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            Text(w, style: ts(13, w: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _histRow(String h) {
    return Pressable(
      onTap: () => _search(h),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
        child: Row(
          children: [
            AppSvg(AppIconPaths.clock, size: 15, color: C.text2),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                h,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(14),
              ),
            ),
            Pressable(
              onTap: () {
                setState(
                  () => appState.searchHistory = appState.searchHistory
                      .where((x) => x != h)
                      .toList(),
                );
                toast('已删除该条记录');
              },
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                child: AppSvg(
                  '<path d="M6 6l12 12M18 6L6 18"/>',
                  size: 13,
                  color: C.text2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _suggestPane() {
    final q = _sugQ;
    final rows = <(String, String)>[('搜索 “$q”', q)];
    var pool = <String>[];
    for (final e in SUGGEST.entries) {
      if (e.key.contains(q) || q.contains(e.key)) pool.addAll(e.value);
    }
    for (final s in _allSongs) {
      if (s.title.contains(q)) {
        pool.add('${s.title} - ${s.artist}');
      } else if (s.artist.contains(q)) {
        pool.add(s.artist);
      }
    }
    pool = pool.toSet().take(7).toList();
    rows.addAll([for (final p in pool) (p, p)]);
    return [
      const SizedBox(height: 8),
      for (final (label, kw) in rows) _sugRow(label, kw),
    ];
  }

  Widget _sugRow(String label, String kw) {
    return Pressable(
      onTap: () => _search(kw),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
        child: Row(
          children: [
            AppSvg(AppIconPaths.search, size: 15, color: C.text2),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(14.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _resultPane() {
    final q = _ctl.text.trim();
    final out = <Widget>[
      const SizedBox(height: 8),
      SegControl(
        items: const ['单曲', '歌单', '歌手'],
        index: const ['song', 'pl', 'artist'].indexOf(_seg),
        onChanged: (i) => setState(() {
          _seg = const ['song', 'pl', 'artist'][i];
          _page = 1;
        }),
      ),
      const SizedBox(height: 6),
    ];
    if (_seg == 'song') {
      final list = _filtered;
      final show = list.take(_page * _kSearchPageSize).toList();
      if (show.isEmpty) {
        out.add(_empty('未找到「$q」相关单曲', '试试切换搜索框内的音源'));
      } else {
        for (var i = 0; i < show.length; i++) {
          final s = show[i];
          out.add(
            RiseIn(
              index: i,
              child: SongRow(song: s, onTap: () => _playResult(s)),
            ),
          );
        }
      }
      if (list.length > show.length) {
        out.add(const SizedBox(height: 16));
        out.add(
          SizedBox(
            width: double.infinity,
            child: AppButton(
              '加载更多',
              ghost: true,
              onTap: () {
                setState(() => _page += 1);
                toast('已加载更多结果（演示）');
              },
            ),
          ),
        );
      }
    } else if (_seg == 'pl') {
      final pls = _resultPls(q);
      if (pls.isEmpty) {
        out.add(_empty('未找到「$q」相关歌单', '试试切换搜索框内的音源'));
        return out;
      }
      out.add(const SizedBox(height: 10));
      out.add(
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.78,
          children: [
            for (var i = 0; i < pls.length; i++)
              RiseIn(index: i, child: _PlResultCard(pls[i])),
          ],
        ),
      );
    } else {
      final seen = <String>{};
      final artists = _filtered.where((s) => seen.add(s.artist)).toList();
      if (artists.isEmpty) {
        out.add(_empty('未找到相关歌手', null));
      } else {
        for (var i = 0; i < artists.length; i++) {
          out.add(RiseIn(index: i, child: _artistRow(artists[i])));
        }
      }
    }
    return out;
  }

  List<Playlist> _resultPls(String q) =>
      searchPlaylists(_allPls, q, source: appState.searchSrc);

  Widget _artistRow(Song s) {
    return Pressable(
      onTap: () {
        go('artist', arguments: s.artist);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: Row(
          children: [
            CoverArt(
              colors: s.cover,
              title: s.artist,
              size: 44,
              radius: 22,
              fontSize: 17,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(15, w: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text('歌手 · 近似匹配', style: ts(12, color: C.text2)),
                ],
              ),
            ),
            AppSvg(AppIconPaths.chevronRight, size: 17, color: C.text2),
          ],
        ),
      ),
    );
  }

  Widget _empty(String title, String? sub) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 44),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: ts(13, color: C.text2),
          ),
          if (sub != null) ...[
            const SizedBox(height: 6),
            Text(
              sub,
              textAlign: TextAlign.center,
              style: ts(11, color: C.text2),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlResultCard extends StatelessWidget {
  final Playlist pl;
  const _PlResultCard(this.pl);

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () {
        go('pl-detail', arguments: PlaylistTarget(pl.id));
      },
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _cover(),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        width: 28,
                        height: 28,
                        color: Colors.black.withValues(alpha: 0.4),
                        alignment: Alignment.center,
                        child: const AppSvg(
                          '<path d="${AppIconPaths.play}"/>',
                          size: 13,
                          color: Colors.white,
                          filled: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 3),
              child: Text(
                pl.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: ts(13, w: FontWeight.w600, height: 1.4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 0, 11, 11),
              child: Row(
                children: [
                  AppSvg(
                    '<path d="M12 5v14M5 12l7-7 7 7" transform="rotate(90 12 12)"/>',
                    size: 11,
                    color: C.text2,
                  ),
                  const SizedBox(width: 5),
                  Text(pl.plays, style: numTs(11, color: C.text2)),
                  if (pl.src.isNotEmpty) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: C.surface2,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        SRC_NAMES[pl.src] ?? pl.src,
                        style: ts(10, color: C.text2),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cover() {
    if (pl.coverAsset != null) {
      return Image.asset(
        pl.coverAsset!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _grad(),
      );
    }
    return _grad();
  }

  Widget _grad() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: pl.cover,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        pl.name.characters.first,
        style: const TextStyle(
          fontSize: 40,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          shadows: [
            Shadow(
              color: Color(0x40000000),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
    );
  }
}
