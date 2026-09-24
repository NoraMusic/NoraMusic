import 'dart:ui';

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
import '../../widgets/icons.dart';
import '../../widgets/toast.dart';
import '../sheets/sheet_registry.dart';

const _heartPath =
    'M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z';

class PlDetailScreen extends StatefulWidget {
  const PlDetailScreen({super.key});

  @override
  State<PlDetailScreen> createState() => _PlDetailScreenState();
}

class _PlDetailScreenState extends State<PlDetailScreen> {
  PlaylistTarget? get _target => router.arguments as PlaylistTarget?;
  bool get _faved => appState.savedCollections.containsKey(_contextId);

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

  Chart? get _chart {
    final target = _target;
    final id = target?.isChart == true ? target!.id : null;
    if (id == null) return null;
    final list = REAL_CHARTS.isNotEmpty ? REAL_CHARTS : CHARTS;
    for (final c in list) {
      if (c.id == id) return c;
    }
    return null;
  }

  Playlist? get _pl {
    final list = REAL_PLAYLISTS.isNotEmpty ? REAL_PLAYLISTS : PLAYLISTS;
    final id = _target?.id;
    if (id != null) {
      final saved = appState.savedCollections[id];
      if (saved != null) return saved;
      if (_target?.snapshot != null) return _target!.snapshot;
      for (final p in list) {
        if (p.id == id) return p;
      }
    }
    return id == null && list.isNotEmpty ? list.first : null;
  }

  bool get _isChart => _chart != null;
  String get _name => _chart?.name ?? _pl?.name ?? '—';
  List<Color> get _coverColors =>
      _chart?.grad ??
      _pl?.cover ??
      const [Color(0xFF334155), Color(0xFF38BDF8)];
  String? get _coverAsset => _chart?.coverAsset ?? _pl?.coverAsset;
  String get _plays => _chart?.plays ?? _pl?.plays ?? '';
  String get _srcCode => _chart?.src ?? _pl?.src ?? '';
  String get _creator => _chart?.creator ?? _pl?.creator ?? '';
  String get _desc => _chart?.desc ?? _pl?.desc ?? '';

  List<String> get _ids {
    final ch = _chart;
    if (ch != null) return ch.songIds.isNotEmpty ? ch.songIds : ch.topIds;
    final p = _pl;
    if (p == null) return const [];
    return p.songIds;
  }

  @override
  Widget build(BuildContext context) {
    final songs = _ids.map(findSong).whereType<Song>().toList();
    final plat = _srcCode.isNotEmpty
        ? '${SRC_NAMES[_srcCode] ?? _srcCode}音乐'
        : 'NovaMusic';
    final author = '$plat · ${_creator.isNotEmpty ? _creator : '官方精选'}';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          child: Glass(
            radius: kRadiusL,
            padding: const EdgeInsets.all(6),
            shadow: C.shadow,
            child: Row(
              children: [
                IconBtn(
                  icon: AppSvg(
                    '<path d="M15 6l-6 6 6 6"/>',
                    size: 18,
                    color: C.text,
                  ),
                  onTap: back,
                ),
                Expanded(
                  child: Text(
                    _isChart ? '排行榜' : '歌单',
                    textAlign: TextAlign.center,
                    style: ts(15, w: FontWeight.w700),
                  ),
                ),
                IconBtn(
                  icon: AppSvg(
                    '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="M8.6 10.5l6.8-4M8.6 13.5l6.8 4"/>',
                    size: 18,
                    color: C.text,
                  ),
                  onTap: () => openSheet(context, 'share-menu'),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 190),
            children: [
              RiseIn(index: 0, child: _hero(plat, author)),
              const SizedBox(height: 18),
              RiseIn(index: 1, child: _actions(songs)),
              const SizedBox(height: 6),
              if (songs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text('暂无曲目', style: ts(13, color: C.text2)),
                ),
              for (var i = 0; i < songs.length; i++)
                RiseIn(
                  index: i + 2,
                  child: SongRow(
                    song: songs[i],
                    rank: i + 1,
                    showActions: true,
                    onTap: () {
                      appState.playQueue(
                        songs,
                        contextId: _contextId,
                        contextTitle: _name,
                        startIndex: i,
                      );
                      toast('正在播放:${songs[i].title}');
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _hero(String plat, String author) {
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [0, 0.12, 0.7, 1],
            ).createShader(r),
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => const LinearGradient(
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0, 0.14, 0.86, 1],
              ).createShader(r),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    left: -40,
                    right: -40,
                    top: -40,
                    bottom: -40,
                    child: Opacity(
                      opacity: C.isDark ? 0.55 : 0.22,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 46, sigmaY: 46),
                        child: _heroBg(),
                      ),
                    ),
                  ),
                  // 深色模式下压暗模糊背景,保证标题/作者行可读
                  Container(
                    color: C.bg.withValues(alpha: C.isDark ? 0.45 : 0.08),
                  ),
                ],
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(kRadiusM),
                    boxShadow: C.shadow,
                  ),
                  child: CoverArt(
                    colors: _coverColors,
                    title: _name,
                    asset: _coverAsset,
                    size: 118,
                    radius: kRadiusM,
                    fontSize: 38,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ts(19, w: FontWeight.w800, height: 1.35),
                      ),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              gradient: C.accentGrad,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              plat.characters.first,
                              style: ts(
                                10,
                                w: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ts(12, color: C.text2),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${_plays.isEmpty ? '—' : _plays} 次播放',
                            style: numTs(11, color: C.text2),
                          ),
                          _srcTag(
                            _srcCode.isEmpty
                                ? '聚合'
                                : (SRC_NAMES[_srcCode] ?? _srcCode),
                          ),
                          const AppBadge('已收录', kind: 'ok'),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Glass(
              radius: kRadiusM,
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              child: Text(
                _desc.isNotEmpty ? _desc : 'NovaMusic 灵感歌单。',
                style: ts(12.5, color: C.text2, height: 1.65),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _heroBg() {
    final asset = _coverAsset;
    if (asset != null) {
      return Image.asset(
        asset,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _gradBg(),
      );
    }
    return _gradBg();
  }

  Widget _gradBg() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _coverColors,
        ),
      ),
    );
  }

  Widget _actions(List<Song> songs) {
    return Row(
      children: [
        Expanded(
          child: AppButton(
            '播放全部 (${songs.length})',
            padding: const EdgeInsets.symmetric(vertical: 12),
            icon: const AppSvg(
              '<path d="${AppIconPaths.play}"/>',
              size: 15,
              color: Colors.white,
              filled: true,
            ),
            onTap: () {
              if (songs.isEmpty) {
                toast('暂无可播放曲目');
                return;
              }
              appState.playQueue(
                songs,
                contextId: _contextId,
                contextTitle: _name,
              );
              toast('整单播放:$_name');
            },
          ),
        ),
        const SizedBox(width: 10),
        _actBtn(
          AppSvg(
            '<path d="$_heartPath"/>',
            size: 19,
            color: _faved ? AppColors.favPink : C.text,
            filled: _faved,
          ),
          () => setState(() {
            final wasFaved = _faved;
            appState.toggleCollection(
              Playlist(
                id: _contextId,
                name: _name,
                cover: _coverColors,
                coverAsset: _coverAsset,
                creator: _creator,
                desc: _desc,
                src: _srcCode,
                songIds: _ids,
              ),
            );
            toast(wasFaved ? '已取消收藏' : '已收藏');
          }),
        ),
        const SizedBox(width: 10),
        _actBtn(
          AppSvg(
            '<path d="M12 3v13M7 8l5-5 5 5M5 15v4a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-4"/>',
            size: 19,
            color: C.text,
          ),
          () => go('share-create'),
        ),
        const SizedBox(width: 10),
        _actBtn(
          AppSvg(
            '<path d="M12 3v12M6 11l6 6 6-6M4 21h16"/>',
            size: 19,
            color: C.text,
          ),
          () => go('downloads'),
        ),
      ],
    );
  }

  String get _contextId {
    final chart = _chart;
    if (chart != null) return 'chart:${chart.id}';
    final id = _pl?.id ?? _target?.id ?? 'unknown';
    return id.contains(':') ? id : 'playlist:$id';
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

  Widget _srcTag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: C.surface2,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: ts(10, color: C.text2)),
    );
  }
}
