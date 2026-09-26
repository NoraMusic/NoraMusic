import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';
import 'package:noramusic/routing/route_pages.dart';

const _modeIcons = {
  PlaybackMode.sequence: Icons.repeat_one,
  PlaybackMode.listLoop: Icons.repeat,
  PlaybackMode.shuffle: Icons.shuffle,
  PlaybackMode.singleLoop: Icons.repeat_one,
};

const _rateOptions = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage>
    with TickerProviderStateMixin {
  bool _showLyric = false;
  int _lyricFontIndex = 1;
  late final AnimationController _haloController;
  late final AnimationController _breathController;
  final _lyricScroll = ScrollController();

  static const _lyricFontSizes = [12.0, 15.0, 19.0];

  @override
  void initState() {
    super.initState();
    _haloController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    )..repeat();
    _breathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _haloController.dispose();
    _breathController.dispose();
    _lyricScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final state = ref.watch(playerProvider);
    final track = state.currentTrack ?? MockDiscoverData.tracks.first;
    final catalogTrack = state.catalogTrack;
    final cover = catalogTrack?.coverUrl == null
        ? null
        : NetworkImage(catalogTrack!.coverUrl.toString());
    final title = catalogTrack?.title ?? track.title;
    final artist = catalogTrack == null
        ? track.artist
        : catalogTrack.artists.map((item) => item.name).join(' / ');
    final playing = state.isPlaying;
    final dur = (catalogTrack?.duration ?? track.duration).inSeconds;
    final cur = state.progress;
    final rate = state.rate;

    if (playing && !_haloController.isAnimating) {
      _haloController.repeat();
      _breathController.repeat(reverse: true);
    } else if (!playing) {
      _haloController.stop();
      _breathController.stop();
    }

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: _PlayerBackground(track: track, image: cover),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
              child: Column(
                children: [
                  SizedBox(
                    height: 40,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _TopButton(
                          icon: Icons.expand_more,
                          onTap: () => routeBack(context, '/discover'),
                        ),
                        GestureDetector(
                          onTap: _cycleRate,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '正在播放',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: ext.textPrimary,
                                  letterSpacing: 1,
                                ),
                              ),
                              if (rate != 1.0) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ext.warning.withValues(alpha: 0.12),
                                    borderRadius: NoraRadii.full,
                                    border: Border.all(
                                      color: ext.warning.withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Text(
                                    '${rate}x',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: ext.warning,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        _TopButton(
                          icon: Icons.more_vert,
                          onTap: () => _showMoreSheet(context),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _showLyric
                        ? _LyricView(
                            track: track,
                            lyrics: state.lyrics,
                            lyricsLoading: state.lyricsLoading,
                            lyricsError: state.lyricsError,
                            hasLyrics: catalogTrack == null,
                            progress: cur,
                            fontSize: _lyricFontSizes[_lyricFontIndex],
                            controller: _lyricScroll,
                            onTapCover: () =>
                                setState(() => _showLyric = false),
                            onFontSize: () => setState(
                              () => _lyricFontIndex =
                                  (_lyricFontIndex + 1) %
                                  _lyricFontSizes.length,
                            ),
                          )
                        : _CoverView(
                            track: track,
                            playing: playing,
                            haloController: _haloController,
                            breathController: _breathController,
                            image: cover,
                            onTapLyric: () {
                              setState(() => _showLyric = true);
                              Future.delayed(
                                const Duration(milliseconds: 60),
                                _scrollLyric,
                              );
                            },
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: ext.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              GestureDetector(
                                onTap: () => _goArtist(context, track),
                                child: Text(
                                  artist,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: ext.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: ext.success.withValues(alpha: 0.12),
                            borderRadius: NoraRadii.full,
                            border: Border.all(
                              color: ext.success.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            catalogTrack == null
                                ? '无损'
                                : catalogTrack.sourceLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: ext.success,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _ProgressBar(
                    current: cur,
                    duration: dur,
                    onSeek: (f) => ref.read(playerProvider.notifier).seekTo(f),
                  ),
                  if (state.playbackError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        state.playbackError!,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: ext.warning, fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GestureDetector(
                          onTap: () =>
                              ref.read(playerProvider.notifier).cycleMode(),
                          child: SizedBox(
                            width: 46,
                            height: 46,
                            child: Center(
                              child: Icon(
                                _modeIcons[state.mode],
                                size: 22,
                                color: ext.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => ref.read(playerProvider.notifier).prev(),
                          child: SizedBox(
                            width: 46,
                            height: 46,
                            child: Center(
                              child: Icon(
                                Icons.skip_previous,
                                size: 24,
                                color: ext.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: state.isLoading
                              ? null
                              : () => ref
                                    .read(playerProvider.notifier)
                                    .togglePlay(),
                          child: Container(
                            width: 70,
                            height: 70,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [ext.accent, ext.accentSecondary],
                              ),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: ext.accent.withValues(alpha: 0.45),
                                  blurRadius: 26,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              playing ? Icons.pause : Icons.play_arrow,
                              size: 28,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => ref.read(playerProvider.notifier).next(),
                          child: SizedBox(
                            width: 46,
                            height: 46,
                            child: Center(
                              child: Icon(
                                Icons.skip_next,
                                size: 24,
                                color: ext.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => showQueueSheet(context),
                          child: SizedBox(
                            width: 46,
                            height: 46,
                            child: Center(
                              child: Icon(
                                Icons.queue_music,
                                size: 22,
                                color: ext.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.only(top: 14),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: ext.border)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _BottomAction(
                          icon:
                              state.favorites.contains(
                                catalogTrack?.key.toString() ?? track.id,
                              )
                              ? Icons.favorite
                              : Icons.favorite_border,
                          label: '收藏',
                          color:
                              state.favorites.contains(
                                catalogTrack?.key.toString() ?? track.id,
                              )
                              ? NoraColors.favPink
                              : ext.textSecondary,
                          onTap: () => ref
                              .read(playerProvider.notifier)
                              .toggleFav(
                                catalogTrack?.key.toString() ?? track.id,
                              ),
                        ),
                        _BottomAction(
                          icon: Icons.chat_bubble_outline,
                          label: '评论',
                          count: catalogTrack == null
                              ? '${MockDiscoverData.comments.length}'
                              : state.comments == null
                              ? null
                              : '${state.comments!.total}',
                          onTap: () => showCommentsSheet(context, track),
                        ),
                        _BottomAction(
                          icon: Icons.equalizer,
                          label: '音效',
                          onTap: () => context.push('/player/effects'),
                        ),
                        _BottomAction(
                          icon: Icons.share,
                          label: '分享',
                          onTap: () => showShareMenuSheet(context, track),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _cycleRate() {
    final currentRate = ref.read(playerProvider).rate;
    final i = _rateOptions.indexOf(currentRate);
    final next = _rateOptions[(i + 1) % _rateOptions.length];
    ref.read(playerProvider.notifier).setRate(next);
  }

  void _goArtist(BuildContext context, MockTrack track) {
    final artist = MockDiscoverData.artists.firstWhere(
      (a) => a.name == track.artist,
      orElse: () => MockArtist(
        id: 'kw:artist-${track.artist}',
        name: track.artist,
        fans: '—',
        trackIds: const [],
        albumIds: const [],
      ),
    );
    context.push('/artist/${Uri.encodeComponent(artist.id)}');
  }

  int _currentLyricIndex(int progress) {
    final mockLyrics = MockDiscoverData.lyrics;
    var idx = 0;
    for (var i = 0; i < mockLyrics.length; i++) {
      if (mockLyrics[i].seconds <= progress) idx = i;
    }
    return idx;
  }

  void _scrollLyric() {
    if (!_lyricScroll.hasClients) return;
    final idx = _currentLyricIndex(ref.read(playerProvider).progress);
    final target = (idx * 40.0) - 150;
    _lyricScroll.animateTo(
      target.clamp(0.0, _lyricScroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  void _showMoreSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => const _PlayerMoreSheet(),
    );
  }
}

class _TopButton extends StatelessWidget {
  const _TopButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: ext.surface,
          shape: BoxShape.circle,
          border: Border.all(color: ext.border),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 20, color: ext.textPrimary),
      ),
    );
  }
}

class _PlayerBackground extends StatelessWidget {
  const _PlayerBackground({required this.track, this.image});

  final MockTrack track;
  final ImageProvider? image;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
          child: image == null
              ? Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: track.coverGradient,
                    ),
                  ),
                )
              : Image(
                  image: image!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: track.coverGradient),
                    ),
                  ),
                ),
        ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? const [Color(0xBD06090E), Color(0xEB06090E)]
                  : const [Color(0x8CF7F6F3), Color(0xDBF7F6F3)],
            ),
          ),
        ),
      ],
    );
  }
}

class _CoverView extends StatelessWidget {
  const _CoverView({
    required this.track,
    required this.playing,
    required this.haloController,
    required this.breathController,
    required this.onTapLyric,
    this.image,
  });

  final MockTrack track;
  final bool playing;
  final AnimationController haloController;
  final AnimationController breathController;
  final VoidCallback onTapLyric;
  final ImageProvider? image;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final haloAlpha = isDark ? (playing ? 0.55 : 0.2) : (playing ? 0.32 : 0.12);
    return Center(
      child: GestureDetector(
        onTap: onTapLyric,
        child: SizedBox(
          width: 262,
          height: 262,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: haloController,
                builder: (context, _) {
                  return Transform.rotate(
                    angle: haloController.value * 2 * 3.1415926,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                      child: Container(
                        width: 294,
                        height: 294,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(34),
                          gradient: SweepGradient(
                            colors: [
                              track.coverGradient[0].withValues(
                                alpha: haloAlpha,
                              ),
                              track.coverGradient[1].withValues(
                                alpha: haloAlpha,
                              ),
                              track.coverGradient[0].withValues(
                                alpha: haloAlpha,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              AnimatedBuilder(
                animation: breathController,
                builder: (context, _) {
                  final t = Curves.easeInOut.transform(breathController.value);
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
                            color: isDark
                                ? const Color(0x66000000)
                                : const Color(0x331E283C),
                            blurRadius: isDark ? 60 : 44,
                            offset: Offset(0, isDark ? 24 : 16),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: CoverImage(
                        semanticLabel: '${track.title} 封面',
                        size: 262,
                        image: image,
                        gradientColors: track.coverGradient,
                        title: track.title,
                        borderRadius: BorderRadius.zero,
                      ),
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
}

class _LyricView extends StatelessWidget {
  const _LyricView({
    required this.track,
    required this.progress,
    required this.fontSize,
    required this.controller,
    required this.onTapCover,
    required this.onFontSize,
    this.hasLyrics = true,
    this.lyrics,
    this.lyricsLoading = false,
    this.lyricsError,
  });

  final MockTrack track;
  final int progress;
  final double fontSize;
  final ScrollController controller;
  final VoidCallback onTapCover;
  final VoidCallback onFontSize;
  final bool hasLyrics;
  final LyricsDocument? lyrics;
  final bool lyricsLoading;
  final String? lyricsError;

  int _currentIndex() {
    if (lyrics != null) {
      var idx = 0;
      for (var i = 0; i < lyrics!.lines.length; i++) {
        if (lyrics!.lines[i].start.inSeconds <= progress) idx = i;
      }
      return idx;
    }
    final mockLyrics = MockDiscoverData.lyrics;
    var idx = 0;
    for (var i = 0; i < mockLyrics.length; i++) {
      if (mockLyrics[i].seconds <= progress) idx = i;
    }
    return idx;
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final idx = _currentIndex();
    final lines = lyrics?.lines ?? const <LyricLine>[];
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
              controller: controller,
              padding: const EdgeInsets.symmetric(vertical: 46),
              itemCount: lyricsLoading || lyricsError != null
                  ? 1
                  : hasLyrics
                  ? MockDiscoverData.lyrics.length
                  : lines.isEmpty
                  ? 1
                  : lines.length,
              itemBuilder: (context, i) {
                if (lyricsLoading) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 80),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (lyricsError != null) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 80),
                    child: Center(
                      child: Text(
                        lyricsError!,
                        style: TextStyle(color: ext.textSecondary),
                      ),
                    ),
                  );
                }
                if (!hasLyrics) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 80),
                    child: Center(
                      child: Text(
                        '暂无歌词',
                        style: TextStyle(color: ext.textSecondary),
                      ),
                    ),
                  );
                }
                final cur = i == idx;
                return GestureDetector(
                  onTap: onTapCover,
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 350),
                    style: TextStyle(
                      fontSize: cur ? fontSize + 5 : fontSize,
                      fontWeight: cur ? FontWeight.w800 : FontWeight.w400,
                      color: cur
                          ? ext.textPrimary
                          : (isDark
                                ? const Color(0xFF8A94A6)
                                : const Color(0xFF4E586A)),
                      height: 1.5,
                      decoration: TextDecoration.none,
                      shadows: cur
                          ? [
                              Shadow(
                                color: ext.accent.withValues(alpha: 0.45),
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
                      child: Text(
                        hasLyrics
                            ? MockDiscoverData.lyrics[i].text
                            : lines[i].text,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _LyrTool(label: '译', onTap: () {}),
              _LyrTool(label: '音', onTap: () {}),
              _LyrTool(label: '字号', onTap: onFontSize),
              _LyrTool(label: '校正', onTap: () {}),
            ],
          ),
        ),
      ],
    );
  }
}

class _LyrTool extends StatelessWidget {
  const _LyrTool({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          label,
          style: TextStyle(fontSize: 11, color: ext.textSecondary),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({
    required this.current,
    required this.duration,
    required this.onSeek,
  });

  final int current;
  final int duration;
  final ValueChanged<double> onSeek;

  String _fmt(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Row(
      children: [
        Text(
          _fmt(current),
          style: TextStyle(fontSize: 11, color: ext.textSecondary),
        ),
        Expanded(
          child: SizedBox(
            height: 18,
            child: LayoutBuilder(
              builder: (context, cons) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => onSeek(
                    (d.localPosition.dx / cons.maxWidth).clamp(0.0, 1.0),
                  ),
                  onHorizontalDragUpdate: (d) => onSeek(
                    (d.localPosition.dx / cons.maxWidth).clamp(0.0, 1.0),
                  ),
                  child: Center(
                    child: SizedBox(
                      height: 4,
                      child: Stack(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color:
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? ext.surfaceVariant
                                  : const Color(0x1F1A2230),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          FractionallySizedBox(
                            widthFactor: duration == 0
                                ? 0
                                : (current / duration).clamp(0.0, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [ext.accent, ext.accentSecondary],
                                ),
                                borderRadius: BorderRadius.circular(2),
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
        Text(
          _fmt(duration),
          style: TextStyle(fontSize: 11, color: ext.textSecondary),
        ),
      ],
    );
  }
}

class _BottomAction extends StatelessWidget {
  const _BottomAction({
    required this.icon,
    required this.label,
    this.color,
    this.count,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color? color;
  final String? count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final actionColor = color ?? ext.textSecondary;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 64,
        child: Column(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, color: actionColor, size: 21),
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
                        color: ext.surfaceVariant,
                        borderRadius: NoraRadii.full,
                      ),
                      child: Text(
                        count!,
                        style: TextStyle(fontSize: 9, color: ext.textSecondary),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(fontSize: 10, color: ext.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerMoreSheet extends ConsumerWidget {
  const _PlayerMoreSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final rate = ref.watch(playerProvider).rate;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '播放选项',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: ext.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '倍速播放',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: ext.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in _rateOptions)
                  _RateChip(
                    label: r == 2.0 ? '2.0x' : '${r}x',
                    active: rate == r,
                    onTap: () => ref.read(playerProvider.notifier).setRate(r),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.time_to_leave),
              title: const Text('驾驶模式'),
              onTap: () {
                Navigator.of(context).pop();
                context.push('/drive-mode');
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('歌曲信息'),
              onTap: () {
                Navigator.of(context).pop();
                final track = ref.read(playerProvider).currentTrack;
                if (track != null) {
                  context.push('/song/${track.id}/info');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _RateChip extends StatelessWidget {
  const _RateChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: active
              ? LinearGradient(colors: [ext.accent, ext.accentSecondary])
              : null,
          color: active ? null : ext.surfaceVariant,
          borderRadius: NoraRadii.full,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: ext.accent.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : ext.textSecondary,
          ),
        ),
      ),
    );
  }
}
