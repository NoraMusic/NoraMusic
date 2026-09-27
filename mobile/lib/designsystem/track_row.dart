import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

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
    this.rank,
    this.duration,
    this.onTap,
    this.onMore,
    this.coverSize = 52,
    this.coverRadius = 10,
    this.verticalPadding = NoraSpacing.s8,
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
    final colors = NoraThemeExtension.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      selected: selectMode ? selected : isPlaying,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: NoraSpacing.s8),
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
                        ? colors.accent
                        : colors.textSecondary.withValues(alpha: 0.6),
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
                          color: colors.accent,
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
                            1 => NoraColors.rank1,
                            2 => NoraColors.rank2,
                            3 => NoraColors.rank3,
                            _ => colors.textPrimary.withValues(alpha: 0.5),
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
                borderRadius: NoraRadii.small,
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
                      const SizedBox(width: NoraSpacing.s12),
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
                                    ? colors.accent
                                    : colors.textPrimary,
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
                                      color: colors.textSecondary,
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
                        const SizedBox(width: NoraSpacing.s8),
                        Text(
                          duration!,
                          style: text.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                      if (isPlaying && rank == null) ...[
                        const SizedBox(width: NoraSpacing.s8),
                        Icon(Icons.graphic_eq, color: colors.accent, size: 20),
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
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Icon(
                      Icons.more_vert,
                      size: 18,
                      color: colors.textSecondary,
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
    final colors = NoraThemeExtension.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        borderRadius: NoraRadii.small,
      ),
      child: Text(
        _nameOf(source),
        style: TextStyle(fontSize: 10, color: colors.textSecondary),
      ),
    );
  }
}
