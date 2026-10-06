import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.title,
    required this.artist,
    this.album,
    this.source,
    this.quality,
    this.cover,
    this.gradientColors,
    this.isPlaying = false,
    this.isDownloaded = false,
    this.rank,
    this.duration,
    this.onTap,
    this.onMore,
    this.coverSize = 52,
    this.coverRadius = 10,
    this.verticalPadding = 8.0,
    this.selectMode = false,
    this.selected = false,
    this.onLongPress,
    this.onSelectToggle,
  });

  final String title;
  final String artist;
  final String? album;
  final String? source;
  final String? quality;
  final ImageProvider? cover;
  final List<Color>? gradientColors;
  final bool isPlaying;
  final bool isDownloaded;
  final int? rank;
  final String? duration;
  final VoidCallback? onTap;
  final VoidCallback? onMore;
  final double coverSize;
  final double coverRadius;
  final double verticalPadding;

  /// 多选模式：为 true 时行首显示复选框，点击整行切换选中而非播放。
  final bool selectMode;
  final bool selected;

  /// 长按进入多选模式的回调；非多选模式下也生效。
  final VoidCallback? onLongPress;

  /// 多选模式下点击行的选中切换回调。
  final VoidCallback? onSelectToggle;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      selected: selectMode ? selected : isPlaying,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.space.xs),
        child: Row(
          children: [
            if (selectMode) ...[
              InkWell(
                onTap: onSelectToggle,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 22,
                    color: selected
                        ? tokens.colors.accent
                        : tokens.colors.textSecondary.withValues(alpha: 0.6),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            if (rank != null) ...[
              SizedBox(
                width: 22,
                child: isPlaying
                    ? Center(
                        child: Icon(
                          Icons.graphic_eq,
                          color: tokens.colors.accent,
                          size: 20,
                        ),
                      )
                    : Text(
                        '$rank',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: switch (rank) {
                            1 => const Color(0xFFFFB800),
                            2 => const Color(0xFFC0C0C0),
                            3 => const Color(0xFFCD7F32),
                            _ => tokens.colors.textPrimary.withValues(alpha: 0.5),
                          },
                        ),
                      ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: InkWell(
                onTap: selectMode ? onSelectToggle : onTap,
                onLongPress: onLongPress,
                borderRadius: BorderRadius.circular(tokens.shape.sm),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: verticalPadding),
                  child: Row(
                    children: [
                      CoverImage(
                        semanticLabel: '$title 封面',
                        size: coverSize,
                        image: cover,
                        gradientColors: gradientColors,
                        title: title,
                        borderRadius: BorderRadius.circular(coverRadius),
                      ),
                      SizedBox(width: tokens.space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                color: isPlaying
                                    ? tokens.colors.accent
                                    : tokens.colors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.bodySmall?.copyWith(
                                      color: tokens.colors.textSecondary,
                                    ),
                                  ),
                                ),
                                if (source?.isNotEmpty ?? false) ...[
                                  const SizedBox(width: 4),
                                  _SourceTag(source: source!),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (duration != null) ...[
                        SizedBox(width: tokens.space.xs),
                        Text(
                          duration!,
                          style: text.bodySmall?.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ],
                      if (isPlaying && rank == null) ...[
                        SizedBox(width: tokens.space.xs),
                        Icon(Icons.graphic_eq, color: tokens.colors.accent, size: 20),
                      ],
                      if (isDownloaded) ...[
                        SizedBox(width: tokens.space.xs),
                        const DownloadedMark(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (onMore != null && !selectMode)
              Tooltip(
                message: '$title 更多操作',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onMore,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    child: Center(
                      child: Icon(
                        Icons.more_vert,
                        size: 18,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Compact, theme-controlled state marker for a track with a completed download.
///
/// This stays visually distinct from an action button: it communicates state
/// without competing with the trailing overflow menu.
class DownloadedMark extends StatelessWidget {
  const DownloadedMark({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Semantics(
      label: '已下载',
      child: Tooltip(
        message: '已下载',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: tokens.colors.successSubtle,
            borderRadius: BorderRadius.circular(tokens.shape.sm),
            border: Border.all(
              color: tokens.colors.success.withValues(alpha: 0.45),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.download_done_rounded,
            size: size * 0.58,
            color: tokens.colors.success,
          ),
        ),
      ),
    );
  }
}

class _SourceTag extends StatelessWidget {
  const _SourceTag({required this.source});

  final String source;

  static String _nameOf(String code) {
    return switch (code) {
      'kw' => '酷我',
      'kg' => '酷狗',
      'tx' => 'QQ',
      'wy' => '网易',
      'mg' => '咪咕',
      _ => code,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: tokens.colors.surfaceVariant,
        borderRadius: BorderRadius.circular(tokens.shape.sm),
      ),
      child: Text(
        _nameOf(source),
        style: TextStyle(fontSize: 10, color: tokens.colors.textSecondary),
      ),
    );
  }
}
