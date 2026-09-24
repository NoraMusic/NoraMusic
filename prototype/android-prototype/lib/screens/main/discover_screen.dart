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
import '../../widgets/toast.dart';
import '../discover/discover_sheets.dart';
import '../sheets/sheet_registry.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  String _cat = '热门';
  bool _expanded = false;

  static const _cats = [
    ('热门', ''),
    ('流行', '流行|情歌|回忆|R&B|粤语|爱'),
    ('摇滚', '摇滚|乐队'),
    ('电子', '电子|电音|BGM|魔性'),
    ('民谣', '民谣|田园|乡村|校园'),
    ('说唱', '说唱|嘻哈|Rap'),
    ('古风', '古风|国风|诗意|逍遥|酒'),
    ('轻音乐', '轻音乐|纯音乐|学习|工作|白噪音'),
  ];

  List<Playlist> get _playlists {
    var list = REAL_PLAYLISTS.isNotEmpty ? REAL_PLAYLISTS : PLAYLISTS;
    if (appState.discoverSrc != 'all') {
      list = list.where((p) => p.src == appState.discoverSrc).toList();
    }
    final cat = _cats.firstWhere((c) => c.$1 == _cat);
    if (cat.$2.isNotEmpty) {
      final re = RegExp(cat.$2, caseSensitive: false);
      final matched = list.where((p) => re.hasMatch(p.name)).toList();
      if (matched.isNotEmpty) list = matched;
    }
    if (!_expanded) list = list.take(4).toList();
    return list;
  }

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

  @override
  Widget build(BuildContext context) {
    final pls = _playlists;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        PageHead(
          '发现',
          sub: '晚上好,来听点新鲜的',
          trailing: IconBtn(
            icon: AppSvg(
              '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
              size: 18,
              color: C.text,
            ),
            onTap: () {
              appState.setTheme(C.isDark ? 'light' : 'dark');
              toast('已切换至${C.isDark ? '浅色' : '深色'}模式');
            },
          ),
        ),
        // 搜索框
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: C.surfaceBorder),
          ),
          child: Row(
            children: [
              SrcChip(
                value: appState.discoverSrc,
                onTap: () {
                  srcPickFor = 'discover';
                  openSheet(context, 'src-pick');
                },
              ),
              const SizedBox(width: 9),
              Expanded(
                child: GestureDetector(
                  onTap: () => go('search'),
                  child: Text(
                    '搜索歌曲、歌手、歌单…',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(14, color: C.text2),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // 分类胶囊
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 6),
            children: [
              for (final c in _cats)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _cat = c.$1;
                        _expanded = false;
                      });
                      toast(c.$1 == '热门' ? '已展示热门歌单' : '已切换到「${c.$1}」分类');
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: kEase,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        // 未选中用同色渐变,保证 BoxDecoration 可平滑插值
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: _cat == c.$1
                              ? C.accentGrad.colors
                              : [C.surface, C.surface],
                        ),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _cat == c.$1
                              ? Colors.transparent
                              : C.surfaceBorder,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: C.accent.withValues(
                              alpha: _cat == c.$1 ? 0.35 : 0,
                            ),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 220),
                        curve: kEase,
                        style: ts(
                          13,
                          w: FontWeight.w600,
                          color: _cat == c.$1 ? Colors.white : C.text2,
                        ),
                        child: Text(c.$1),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SectionTitle(
          '推荐歌单',
          trailing: GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Text(
              _expanded ? '收起 ›' : '更多 ›',
              style: ts(12, w: FontWeight.w500, color: C.text2),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (pls.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 28),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: C.surfaceBorder,
                style: BorderStyle.solid,
              ),
            ),
            child: Text(
              '「${SRC_NAMES[appState.discoverSrc] ?? appState.discoverSrc}」暂无可展示的歌单',
              textAlign: TextAlign.center,
              style: ts(12.5, color: C.text2),
            ),
          )
        else
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.78,
            children: [
              for (var i = 0; i < pls.length; i++)
                RiseIn(index: i, child: _PlCard(pls[i])),
            ],
          ),
        const SizedBox(height: 24),
        SectionTitle(
          '排行榜',
          trailing: GestureDetector(
            onTap: () => openSheet(context, 'chart-list'),
            child: Text(
              '全部榜单 ›',
              style: ts(12, w: FontWeight.w500, color: C.text2),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final ch in (REAL_CHARTS.isNotEmpty ? REAL_CHARTS : CHARTS))
          _ChartCard(ch),
      ],
    );
  }
}

// 歌单卡片:封面(方形,右下播放钮)+名称(2行)+播放量+音源tag
class _PlCard extends StatelessWidget {
  final Playlist pl;
  const _PlCard(this.pl);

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
                  _PlCover(pl: pl),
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
                          '<path d="M8 5.5v13a1 1 0 0 0 1.5.87l11-6.5a1 1 0 0 0 0-1.74l-11-6.5A1 1 0 0 0 8 5.5z"/>',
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
}

class _PlCover extends StatelessWidget {
  final Playlist pl;
  const _PlCover({required this.pl});

  @override
  Widget build(BuildContext context) {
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

// 榜单卡片:渐变 banner + 前三名(金银铜)
class _ChartCard extends StatelessWidget {
  final Chart chart;
  const _ChartCard(this.chart);

  @override
  Widget build(BuildContext context) {
    final ids = chart.songIds.isNotEmpty ? chart.songIds : chart.topIds;
    final top = ids.take(3).map(findSong).whereType<Song>().toList();
    // 浅色:完整渐变罩 62% 白(原型 .chart-banner::after),文字用深色;
    // 深色:保持饱和渐变 + 白字
    final grad = C.isDark
        ? chart.grad
        : [
            Color.lerp(chart.grad[0], Colors.white, 0.62)!,
            Color.lerp(chart.grad[1], Colors.white, 0.62)!,
          ];
    final nameColor = C.isDark ? Colors.white : C.text;
    final subColor = C.isDark
        ? Colors.white.withValues(alpha: 0.85)
        : C.text.withValues(alpha: 0.72);
    final barColor = C.isDark
        ? Colors.white.withValues(alpha: 0.85)
        : chart.grad[0];
    return CardBox(
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(bottom: 12),
      onTap: null,
      child: Column(
        children: [
          Pressable(
            onTap: () {
              go(
                'pl-detail',
                arguments: PlaylistTarget(chart.id, isChart: true),
              );
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: grad,
                ),
                borderRadius: BorderRadius.circular(kRadiusM),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        chart.name,
                        style: ts(17, w: FontWeight.w800, color: nameColor),
                      ),
                      const SizedBox(height: 3),
                      Text(chart.update, style: ts(11, color: subColor)),
                    ],
                  ),
                  SpectrumBars(playing: true, color: barColor, height: 14),
                ],
              ),
            ),
          ),
          for (var i = 0; i < top.length; i++)
            Pressable(
              onTap: () {
                appState.playSong(top[i]);
                toast('正在播放:${top[i].title}');
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    _Medal(i + 1),
                    const SizedBox(width: 12),
                    CoverArt(song: top[i], size: 44, fontSize: 17),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            top[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(15, w: FontWeight.w600),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            top[i].artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(12, color: C.text2),
                          ),
                        ],
                      ),
                    ),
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
                        SRC_NAMES[top[i].source] ?? top[i].source,
                        style: ts(10, color: C.text2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _Medal extends StatelessWidget {
  final int rank;
  const _Medal(this.rank);

  static const _grads = [
    AppColors.medalGold,
    AppColors.medalSilver,
    AppColors.medalBronze,
  ];
  static const _shadows = [
    Color(0xFFF6C453),
    Color(0xFF96A3B5),
    Color(0xFFD08A5A),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _grads[rank - 1],
        ),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: _shadows[rank - 1].withValues(alpha: 0.4),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        '$rank',
        style: numTs(12, w: FontWeight.w800, color: Colors.white),
      ),
    );
  }
}

// 音源选择 chip(搜索框内嵌)
class SrcChip extends StatelessWidget {
  final String value;
  final VoidCallback onTap;
  const SrcChip({super.key, required this.value, required this.onTap});

  static const _brand = {
    'kw': Color(0xFFFFD100),
    'kg': Color(0xFF2E6BE6),
    'tx': Color(0xFF31C27C),
    'wy': Color(0xFFEC4141),
    'mg': Color(0xFFE60026),
  };

  @override
  Widget build(BuildContext context) {
    final isAll = value == 'all';
    final name = isAll ? '聚合' : (SRC_NAMES[value] ?? value);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 4, 9, 4),
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 15,
              height: 15,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: isAll ? C.accentGrad : null,
                color: isAll ? null : _brand[value],
              ),
              alignment: Alignment.center,
              child: Text(
                isAll ? '聚' : name.characters.first,
                style: const TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Text(name, style: ts(11.5, w: FontWeight.w600)),
            const SizedBox(width: 2),
            AppSvg(
              '<path d="M6 9l6 6 6-6"/>',
              size: 9,
              color: C.text.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}
