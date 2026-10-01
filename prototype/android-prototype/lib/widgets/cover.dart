import 'package:flutter/material.dart';

import '../data/mock_data.dart';
import '../data/models.dart';
import '../screens/sheets/sheet_registry.dart';
import '../state/app_state.dart';
import '../theme/tokens.dart';
import 'app_svg.dart';
import 'common.dart';
import 'icons.dart';
import 'toast.dart';

// 封面:135° 双色渐变 + 首字白字;有真实封面时用图片
class CoverArt extends StatelessWidget {
  final Song? song;
  final List<Color>? colors;
  final String? title;
  final String? asset;
  final double size;
  final double radius;
  final double? fontSize;
  const CoverArt({
    super.key,
    this.song,
    this.colors,
    this.title,
    this.asset,
    this.size = 44,
    this.radius = 10,
    this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final cs =
        colors ?? song?.cover ?? const [Color(0xFF334155), Color(0xFF38BDF8)];
    final t = title ?? song?.title ?? '';
    final a = asset ?? (song == null ? null : coverAssetOf(song!));
    final fs = fontSize ?? size * 0.38;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: a != null
            ? Image.asset(
                a,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _grad(cs, t, fs),
              )
            : _grad(cs, t, fs),
      ),
    );
  }

  Widget _grad(List<Color> cs, String t, double fs) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: cs,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        t.isEmpty ? '' : t.characters.first,
        style: TextStyle(
          fontSize: fs,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          decoration: TextDecoration.none,
          shadows: const [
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

// 5 根起伏频谱条(playing=false 时暂停)
class SpectrumBars extends StatefulWidget {
  final bool playing;
  final Color color;
  final double height;
  const SpectrumBars({
    super.key,
    this.playing = true,
    this.color = const Color(0xFF3B82F6),
    this.height = 14,
  });

  @override
  State<SpectrumBars> createState() => _SpectrumBarsState();
}

class _SpectrumBarsState extends State<SpectrumBars>
    with SingleTickerProviderStateMixin {
  static const _heights = [0.55, 0.90, 0.65, 1.0, 0.45];
  static const _delays = [0.0, 0.18, 0.36, 0.12, 0.3];
  late final AnimationController _ctl;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3300),
    );
    if (widget.playing) _ctl.repeat();
  }

  @override
  void didUpdateWidget(SpectrumBars old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_ctl.isAnimating) {
      _ctl.repeat();
    } else if (!widget.playing && _ctl.isAnimating) {
      _ctl.stop();
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _ctl,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 5; i++)
              Padding(
                padding: EdgeInsets.only(right: i < 4 ? 2.5 : 0),
                child: _bar(i),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bar(int i) {
    // spec 1.1s ease-in-out infinite:0%,100% scaleY(.35) 50% scaleY(1)
    final phase = ((_ctl.value * 3) + _delays[i] / 1.1) % 1.0;
    final t = phase < 0.5
        ? Curves.easeInOut.transform(phase * 2)
        : Curves.easeInOut.transform((phase - 0.5) * 2);
    final scale = phase < 0.5 ? 0.35 + 0.65 * t : 1.0 - 0.65 * t;
    return Container(
      width: 3,
      height: widget.height * _heights[i] * scale,
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// 排行/列表序号，与发现页歌单中的序号保持一致。
class SongRank extends StatelessWidget {
  const SongRank({super.key, required this.rank});

  final int rank;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22,
      child: Text(
        '$rank',
        textAlign: TextAlign.center,
        style: numTs(
          14,
          w: FontWeight.w700,
          color: switch (rank) {
            1 => AppColors.rank1,
            2 => AppColors.rank2,
            3 => AppColors.rank3,
            _ => C.text2,
          },
        ),
      ),
    );
  }
}

/// 已下载状态标识。颜色与表面均来自当前主题，避免固定成参考图的样式。
class DownloadedMark extends StatelessWidget {
  const DownloadedMark({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '已下载',
      child: Tooltip(
        message: '已下载',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: C.accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: C.accent.withValues(alpha: 0.45)),
          ),
          alignment: Alignment.center,
          child: AppSvg(
            '<path d="M5 12.5l4 4L19 7"/>',
            size: size * 0.58,
            color: C.accent,
            strokeWidth: 2.4,
          ),
        ),
      ),
    );
  }
}

// 通用歌曲行
class SongRow extends StatelessWidget {
  final Song song;
  final int? rank; // 1-3 显示金银铜,其余显示数字
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showDlCheck;
  final String? sub; // 覆盖副标题(默认「歌手 · 专辑」)
  final String? tagText; // 覆盖来源标签文字
  final bool showTag; // 是否显示来源标签
  final bool showActions; // 行尾显示三点操作按钮(加入队列/下载)
  const SongRow({
    super.key,
    required this.song,
    this.rank,
    this.onTap,
    this.trailing,
    this.showDlCheck = true,
    this.sub,
    this.tagText,
    this.showTag = true,
    this.showActions = false,
  });

  @override
  Widget build(BuildContext context) {
    final downloaded = showDlCheck && appState.isDownloaded(song.id);
    return Pressable(
      onTap:
          onTap ??
          () {
            appState.playSong(song);
            toast('正在播放:${song.title}');
          },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: Row(
          children: [
            if (rank != null) ...[
              SongRank(rank: rank!),
              const SizedBox(width: 6),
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
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          sub ?? '${song.artist} · ${song.album}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(12, color: C.text2),
                        ),
                      ),
                      if (showTag) ...[
                        const SizedBox(width: 4),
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
                            tagText ?? (SRC_NAMES[song.source] ?? song.source),
                            style: numTs(10, color: C.text2),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else ...[
              if (downloaded) ...[
                const DownloadedMark(),
                if (showActions) const SizedBox(width: 8),
              ] else if (!showActions)
                Text(song.durationText, style: numTs(12, color: C.text2)),
              if (showActions)
                Pressable(
                  onTap: () {
                    appState.actionSong = song;
                    openSheet(context, 'song-ops');
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: AppSvg(
                      AppIconPaths.more,
                      size: 16,
                      color: C.text2,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
