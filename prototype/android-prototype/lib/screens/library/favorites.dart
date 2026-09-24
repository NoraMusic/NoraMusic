import 'package:flutter/material.dart';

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
import '../sheets/sheet_registry.dart';
import '../discover/discover_sheets.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  bool _selecting = false;
  final Set<String> _sel = {};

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

  List<Song> get _favs {
    final list = <Song>[];
    for (final id in appState.favorites) {
      final s = findSong(id);
      if (s != null) list.add(s);
    }
    if (list.isEmpty) return list;
    final order = <String, int>{};
    for (var i = 0; i < PLU_ORDER.length; i++) {
      order[findSong(PLU_ORDER[i])!.id] = i;
    }
    list.sort((a, b) => (order[a.id] ?? 999).compareTo(order[b.id] ?? 999));
    return list;
  }

  void _exitSelect() => setState(() {
    _selecting = false;
    _sel.clear();
  });

  void _toggleSelectAll() => setState(() {
    if (_sel.length == _favs.length) {
      _sel.clear();
    } else {
      _sel
        ..clear()
        ..addAll(_favs.map((s) => s.id));
    }
  });

  void _batch(String action) {
    if (_sel.isEmpty) {
      toast('请先勾选歌曲');
      return;
    }
    if (action == '加入歌单') {
      _openPlPick();
      return;
    }
    final n = _sel.length;
    appState.addDownloads(_sel);
    _exitSelect();
    toast('已添加 $n 首到下载任务');
  }

  void _unfav() async {
    if (_sel.isEmpty) {
      toast('请先勾选歌曲');
      return;
    }
    final n = _sel.length;
    final ok = await showAppDialog(
      context,
      title: '取消收藏',
      message: '将取消收藏已选的 $n 首歌曲。',
    );
    if (ok == true && mounted) {
      appState.removeFavorites(_sel);
      _exitSelect();
      toast('已取消收藏 $n 首');
    }
  }

  void _openPlPick() {
    final n = _sel.length;
    showAppSheet(
      context,
      title: '加入歌单',
      child: Builder(
        builder: (ctx) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('已选 $n 首', style: numTs(12, color: C.text2)),
              const SizedBox(height: 6),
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
                  trailing: Text(
                    '${pl.songIds.length} 首',
                    style: numTs(12, color: C.text2),
                  ),
                  onTap: () {
                    appState.addSongsToPlaylist(pl.id, _sel);
                    Navigator.of(ctx).pop();
                    toast('已加入歌单「${pl.name}」');
                    _exitSelect();
                  },
                ),
              SheetItem(
                label: '新建歌单',
                onTap: () {
                  final ids = List<String>.of(_sel);
                  Navigator.of(ctx).pop();
                  _exitSelect();
                  sheetPlCreate(context, songIds: ids);
                },
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final favs = _favs;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop(
          '我的收藏',
          onBack: () {
            if (_selecting) {
              _exitSelect();
            } else {
              back();
            }
          },
          trailing: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              if (_selecting) {
                _selecting = false;
                _sel.clear();
              } else {
                _selecting = true;
              }
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _selecting ? '完成' : '多选',
                textAlign: TextAlign.center,
                style: ts(13, w: FontWeight.w600, color: C.accent),
              ),
            ),
          ),
        ),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShaderMask(
                    shaderCallback: (r) => C.accentGrad.createShader(r),
                    child: Text(
                      '${appState.favorites.length}',
                      style: numTs(22, w: FontWeight.w800, color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '共收藏 ${appState.favorites.length} 首',
                    style: ts(11, color: C.text2),
                  ),
                ],
              ),
              const Spacer(),
              AppButton(
                '整单播放',
                fontSize: 13,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                icon: const AppSvg(
                  '<path d="${AppIconPaths.play}"/>',
                  size: 14,
                  color: Colors.white,
                  filled: true,
                ),
                onTap: () {
                  if (favs.isEmpty) {
                    toast('暂无收藏歌曲');
                    return;
                  }
                  appState.playQueue(
                    favs,
                    contextId: 'favorites',
                    contextTitle: '我的收藏',
                  );
                  toast('整单播放:我的收藏');
                },
              ),
            ],
          ),
        ),
        if (_selecting)
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(kRadiusM),
              border: Border.all(color: C.surfaceBorder),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 46,
                  child: Text(
                    '已选 ${_sel.length}',
                    textAlign: TextAlign.center,
                    style: numTs(12, color: C.text2),
                  ),
                ),
                const SizedBox(width: 6),
                _barBtn('全选', _toggleSelectAll),
                const SizedBox(width: 6),
                _barBtn('加入歌单', () => _batch('加入歌单')),
                const SizedBox(width: 6),
                _barBtn('下载', () => _batch('下载')),
                const SizedBox(width: 6),
                _barBtn('取消收藏', _unfav, danger: true),
              ],
            ),
          ),
        for (var i = 0; i < favs.length; i++)
          RiseIn(
            index: i,
            child: _FavRow(
              song: favs[i],
              selecting: _selecting,
              selected: _sel.contains(favs[i].id),
              onTap: () {
                if (!_selecting) {
                  appState.playQueue(
                    favs,
                    contextId: 'favorites',
                    contextTitle: '我的收藏',
                    startIndex: i,
                  );
                  toast('正在播放:${favs[i].title}');
                  return;
                }
                setState(() {
                  if (_sel.contains(favs[i].id)) {
                    _sel.remove(favs[i].id);
                  } else {
                    _sel.add(favs[i].id);
                  }
                });
              },
              onLongPress: () {
                if (_selecting) return;
                setState(() {
                  _selecting = true;
                  _sel.add(favs[i].id);
                });
                toast('已进入多选');
              },
            ),
          ),
        if (favs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 44),
            child: Center(
              child: Text('还没有收藏歌曲', style: ts(13, color: C.text2)),
            ),
          ),
      ],
    );
  }

  Widget _barBtn(String label, VoidCallback onTap, {bool danger = false}) {
    return Expanded(
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: C.surface2,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: ts(
              12,
              w: FontWeight.w600,
              color: danger ? C.danger : C.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _FavRow extends StatelessWidget {
  final Song song;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const _FavRow({
    required this.song,
    required this.selecting,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        decoration: BoxDecoration(
          gradient: selected
              ? const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0x1F3B82F6), Color(0x003B82F6)],
                )
              : null,
          borderRadius: BorderRadius.circular(kRadiusS),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: Row(
          children: [
            if (selecting) ...[
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  gradient: selected ? C.accentGrad : null,
                  color: selected ? null : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? Colors.transparent : C.text2,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: selected
                    ? const AppSvg(
                        '<path d="M5 13l4 4L19 7"/>',
                        size: 12,
                        color: Colors.white,
                        strokeWidth: 3,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
            ],
            CoverArt(song: song, size: 44, fontSize: 17),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(15, w: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${song.artist} · ${song.album}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(12, color: C.text2),
                  ),
                ],
              ),
            ),
            if (appState.isDownloaded(song.id))
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: C.ok.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const AppSvg(
                  '<path d="M5 13l4 4L19 7"/>',
                  size: 11,
                  color: Color(0xFF34D399),
                  strokeWidth: 3,
                ),
              )
            else if (selecting)
              Text(song.durationText, style: numTs(12, color: C.text2)),
            if (!selecting) ...[
              const SizedBox(width: 8),
              Pressable(
                onTap: () {
                  appState.actionSong = song;
                  openSheet(context, 'song-ops');
                },
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: AppSvg(AppIconPaths.more, size: 16, color: C.text2),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
