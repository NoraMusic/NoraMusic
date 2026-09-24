import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/icons.dart';
import '../sheets/sheet_registry.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with TickerProviderStateMixin {
  bool _showLyric = false;
  int _lyrFsIndex = 1;
  late final AnimationController _halo; // 16s linear infinite
  late final AnimationController _breath; // 4.5s ease-in-out infinite
  final ScrollController _lyrCtl = ScrollController();

  static const _lyrFs = [12.0, 15.0, 19.0];

  @override
  void initState() {
    super.initState();
    _halo = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    )..repeat();
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    )..repeat(reverse: true);
    appState.addListener(_onState);
  }

  void _onState() {
    if (!mounted) return;
    setState(() {});
    if (_showLyric) _scrollLyric();
  }

  void _scrollLyric() {
    final s = appState.currentSong;
    if (s == null) return;
    final idx = _curLyricIndex();
    if (!_lyrCtl.hasClients) return;
    final target = (idx * 40.0) - 150;
    _lyrCtl.animateTo(
      target.clamp(0.0, _lyrCtl.position.maxScrollExtent),
      duration: const Duration(milliseconds: 350),
      curve: kEase,
    );
  }

  int _curLyricIndex() {
    final p = appState.progress;
    var idx = 0;
    for (var i = 0; i < LYRICS.length; i++) {
      if (LYRICS[i].seconds <= p) idx = i;
    }
    return idx;
  }

  @override
  void dispose() {
    appState.removeListener(_onState);
    _halo.dispose();
    _breath.dispose();
    _lyrCtl.dispose();
    super.dispose();
  }

  String _fmt(double sec) {
    final m = (sec ~/ 60), s = (sec % 60).toInt();
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final s = appState.currentSong ?? SONGS.first;
    final playing = appState.playing;
    final dur = s.duration.toDouble();
    final cur = appState.progress;
    final rate = appState.rate;
    if (playing && !_halo.isAnimating) {
      _halo.repeat();
      _breath.repeat(reverse: true);
    } else if (!playing) {
      _halo.stop();
      _breath.stop();
    }

    return Stack(
      children: [
        // 背景:封面模糊 70 + 暗色遮罩
        Positioned.fill(child: _PlayerBg(song: s)),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
            child: Column(
              children: [
                // 顶行
                SizedBox(
                  height: 40,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _Tbtn(
                        icon: AppSvg(
                          '<path d="M7.41 8.59L12 13.17l4.59-4.58L18 10l-6 6-6-6z"/>',
                          size: 20,
                          color: C.text,
                          filled: true,
                        ),
                        onTap: back,
                      ),
                      GestureDetector(
                        onTap: _cycleRate,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '正在播放',
                              style: ts(14, w: FontWeight.w700, ls: 1),
                            ),
                            if (rate != 1.0) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: C.warn.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: C.warn.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  '${rate}x',
                                  style: numTs(
                                    10,
                                    w: FontWeight.w600,
                                    color: C.warn,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      _Tbtn(
                        icon: AppSvg(
                          '<circle cx="5" cy="12" r="2" fill="currentColor"/><circle cx="12" cy="12" r="2" fill="currentColor"/><circle cx="19" cy="12" r="2" fill="currentColor"/>',
                          size: 18,
                          color: C.text,
                          filled: true,
                        ),
                        onTap: () => openSheet(context, 'player-more'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                // 舞台:封面 ⇄ 歌词
                Expanded(
                  child: _showLyric
                      ? _buildLyricView(s)
                      : _buildCoverView(s, playing),
                ),
                // 信息
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ts(20, w: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            GestureDetector(
                              onTap: () {
                                go('artist', arguments: s.artist);
                              },
                              child: Text(
                                s.artist,
                                style: ts(13, color: C.text2),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Pressable(
                        onTap: () => go('audio-effects'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: C.ok.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: C.ok.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            '无损',
                            style: ts(10, w: FontWeight.w600, color: C.ok),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // 进度
                Row(
                  children: [
                    Text(_fmt(cur), style: numTs(11, color: C.text2)),
                    Expanded(
                      child: SizedBox(
                        height: 18,
                        child: LayoutBuilder(
                          builder: (context, cons) {
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapDown: (d) => appState.seekTo(
                                (d.localPosition.dx / cons.maxWidth).clamp(
                                  0.0,
                                  1.0,
                                ),
                              ),
                              onHorizontalDragUpdate: (d) => appState.seekTo(
                                (d.localPosition.dx / cons.maxWidth).clamp(
                                  0.0,
                                  1.0,
                                ),
                              ),
                              child: Center(
                                child: SizedBox(
                                  height: 4,
                                  child: Stack(
                                    children: [
                                      Container(
                                        decoration: BoxDecoration(
                                          color: C.isDark
                                              ? C.surface2
                                              : const Color(0x1F1A2230),
                                          borderRadius: BorderRadius.circular(
                                            2,
                                          ),
                                        ),
                                      ),
                                      FractionallySizedBox(
                                        widthFactor: dur == 0
                                            ? 0
                                            : (cur / dur).clamp(0.0, 1.0),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            gradient: C.accentGrad,
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    Text(_fmt(dur), style: numTs(11, color: C.text2)),
                  ],
                ),
                const SizedBox(height: 16),
                // 控制
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        onTap: _cycleMode,
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: Center(
                            child: AppSvg(
                              AppIconPaths.modeIcons[appState.mode],
                              size: 22,
                              color: C.text,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: appState.prev,
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: Center(
                            child: AppSvg(
                              '<path d="M6 5h2.5v14H6z"/><path d="M19 5.5v13a1 1 0 0 1-1.53.85L8.5 12.85a1 1 0 0 1 0-1.7l8.97-6.5A1 1 0 0 1 19 5.5z"/>',
                              size: 24,
                              color: C.text,
                              filled: true,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: appState.togglePlay,
                        child: Container(
                          width: 70,
                          height: 70,
                          decoration: BoxDecoration(
                            gradient: C.accentGrad,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: C.accent.withValues(alpha: 0.45),
                                blurRadius: 26,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: AppSvg(
                            '<path d="${playing ? AppIconPaths.pause : AppIconPaths.play}"/>',
                            size: 28,
                            color: Colors.white,
                            filled: true,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: appState.next,
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: Center(
                            child: AppSvg(
                              '<path d="M15.5 5H18v14h-2.5z"/><path d="M5 5.5v13a1 1 0 0 0 1.53.85l8.97-6.5a1 1 0 0 0 0-1.7L5 5.5z"/>',
                              size: 24,
                              color: C.text,
                              filled: true,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => openSheet(context, 'queue'),
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: Center(
                            child: AppSvg(
                              '<path d="M4 6h16M4 12h16M4 18h7"/><path d="M17 16v5M14.5 18.5h5"/>',
                              size: 22,
                              color: C.text,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                // 底行
                Container(
                  padding: const EdgeInsets.only(top: 14),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: C.surfaceBorder)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _BItem(
                        icon: AppSvg(
                          '<path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/>',
                          size: 21,
                          color: appState.isFav(s.id)
                              ? AppColors.favPink
                              : C.text2,
                          filled: appState.isFav(s.id),
                        ),
                        label: '收藏',
                        faved: appState.isFav(s.id),
                        onTap: () => appState.toggleFav(s.id),
                      ),
                      _BItem(
                        icon: AppSvg(
                          '<path d="M21 11.5a8.38 8.38 0 0 1-.9 3.8 8.5 8.5 0 0 1-7.6 4.7 8.38 8.38 0 0 1-3.8-.9L3 21l1.9-5.7a8.38 8.38 0 0 1-.9-3.8 8.5 8.5 0 0 1 4.7-7.6 8.38 8.38 0 0 1 3.8-.9h.5a8.48 8.48 0 0 1 8 8v.5z"/>',
                          size: 21,
                          color: C.text2,
                        ),
                        label: '评论',
                        count: '8',
                        onTap: () => openSheet(context, 'comments'),
                      ),
                      _BItem(
                        icon: AppSvg(
                          '<path d="M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3M1.5 14h5M9.5 8h5M17.5 16h5"/>',
                          size: 21,
                          color: C.text2,
                        ),
                        label: '音效',
                        onTap: () => go('audio-effects'),
                      ),
                      _BItem(
                        icon: AppSvg(
                          '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="M8.6 10.5l6.8-4M8.6 13.5l6.8 4"/>',
                          size: 21,
                          color: C.text2,
                        ),
                        label: '分享',
                        onTap: () => openSheet(context, 'share-menu'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _cycleRate() {
    const rates = RATE_OPTIONS;
    final i = rates.indexOf(appState.rate);
    final next = rates[(i + 1) % rates.length];
    appState.setRate(next);
  }

  void _cycleMode() {
    appState.cycleMode();
  }

  // 封面舞台:262 封面 + 光环 + 呼吸
  Widget _buildCoverView(Song s, bool playing) {
    final haloA = C.isDark ? (playing ? 0.55 : 0.2) : (playing ? 0.32 : 0.12);
    return Center(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _showLyric = true;
            Future.delayed(const Duration(milliseconds: 60), _scrollLyric);
          });
        },
        child: SizedBox(
          width: 262,
          height: 262,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 光环:conic 旋转 blur 24,暂停冻结+降透明度
              AnimatedBuilder(
                animation: _halo,
                builder: (context, _) {
                  return Transform.rotate(
                    angle: _halo.value * 2 * 3.1415926,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                      child: Container(
                        width: 294,
                        height: 294,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(34),
                          gradient: SweepGradient(
                            colors: [
                              s.cover[0].withValues(alpha: haloA),
                              s.cover[1].withValues(alpha: haloA),
                              s.cover[0].withValues(alpha: haloA),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              // 封面呼吸 1→1.025
              AnimatedBuilder(
                animation: _breath,
                builder: (context, _) {
                  final t = Curves.easeInOut.transform(_breath.value);
                  final scale = 1 + 0.025 * t;
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 262,
                      height: 262,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: C.isDark
                                ? const Color(0x66000000)
                                : const Color(0x331E283C),
                            blurRadius: C.isDark ? 60 : 44,
                            offset: Offset(0, C.isDark ? 24 : 16),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _coverContent(s, 74),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _coverContent(Song s, double fs) {
    final asset = coverAssetOf(s);
    if (asset != null) {
      return Image.asset(
        asset,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _gradCover(s, fs),
      );
    }
    return _gradCover(s, fs);
  }

  Widget _gradCover(Song s, double fs) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: s.cover,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        s.title.characters.first,
        style: TextStyle(
          fontSize: fs,
          fontWeight: FontWeight.w800,
          color: Colors.white.withValues(alpha: 0.95),
          shadows: const [
            Shadow(
              color: Color(0x4D000000),
              blurRadius: 10,
              offset: Offset(0, 2),
            ),
          ],
        ),
      ),
    );
  }

  // 歌词视图:渐隐 mask 滚动列表
  Widget _buildLyricView(Song s) {
    final idx = _curLyricIndex();
    final fs = _lyrFs[_lyrFsIndex];
    return Column(
      children: [
        Expanded(
          child: ShaderMask(
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [0, 0.16, 0.84, 1],
            ).createShader(rect),
            child: ListView.builder(
              controller: _lyrCtl,
              padding: const EdgeInsets.symmetric(vertical: 46),
              itemCount: LYRICS.length,
              itemBuilder: (context, i) {
                final cur = i == idx;
                return GestureDetector(
                  onTap: () {
                    setState(() => _showLyric = false);
                  },
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 350),
                    curve: kEase,
                    style: TextStyle(
                      fontSize: cur ? fs + 5 : fs,
                      fontWeight: cur ? FontWeight.w800 : FontWeight.w400,
                      color: cur
                          ? C.text
                          : (C.isDark
                                ? const Color(0xFF8A94A6)
                                : const Color(0xFF4E586A)),
                      height: 1.5,
                      decoration: TextDecoration.none,
                      shadows: cur
                          ? [
                              Shadow(
                                color: C.accent.withValues(alpha: 0.45),
                                blurRadius: 24,
                              ),
                            ]
                          : null,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      child: Text(LYRICS[i].text, textAlign: TextAlign.center),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        // 工具条
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _lyrTool('译', () {}),
              _lyrTool('音', () {}),
              _lyrTool('字号', () {
                setState(() => _lyrFsIndex = (_lyrFsIndex + 1) % _lyrFs.length);
              }),
              _lyrTool('校正', () {}),
            ],
          ),
        ),
      ],
    );
  }

  Widget _lyrTool(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          children: [
            Text(label, style: ts(11, color: C.text2)),
            const SizedBox(height: 3),
          ],
        ),
      ),
    );
  }
}

class _Tbtn extends StatelessWidget {
  final Widget icon;
  final VoidCallback onTap;
  const _Tbtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: C.surface,
          shape: BoxShape.circle,
          border: Border.all(color: C.surfaceBorder),
        ),
        alignment: Alignment.center,
        child: icon,
      ),
    );
  }
}

class _BItem extends StatelessWidget {
  final Widget icon;
  final String label;
  final VoidCallback onTap;
  final bool faved;
  final String? count;
  const _BItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.faved = false,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    final color = faved ? AppColors.favPink : C.text2;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 64,
        child: Column(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                IconTheme(
                  data: IconThemeData(color: color),
                  child: icon,
                ),
                if (count != null)
                  Positioned(
                    top: -4,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: C.surface2,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(count!, style: numTs(9, color: C.text2)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(label, style: ts(10, color: C.text2)),
          ],
        ),
      ),
    );
  }
}

// 播放器背景:封面模糊 + 遮罩
class _PlayerBg extends StatelessWidget {
  final Song song;
  const _PlayerBg({required this.song});

  @override
  Widget build(BuildContext context) {
    final asset = coverAssetOf(song);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (asset != null)
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
            child: Opacity(
              opacity: C.isDark ? 0.55 : 0.6,
              child: Image.asset(
                asset,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _radial(),
              ),
            ),
          )
        else
          _radial(),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: C.isDark
                  ? const [Color(0xBD06090E), Color(0xEB06090E)]
                  : const [Color(0x8CF7F6F3), Color(0xDBF7F6F3)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _radial() {
    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-0.6, -0.7),
          radius: 1.4,
          colors: [song.cover[0].withValues(alpha: 0.55), Colors.transparent],
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.7, 0.8),
            radius: 1.4,
            colors: [song.cover[1].withValues(alpha: 0.55), Colors.transparent],
          ),
        ),
      ),
    );
  }
}
