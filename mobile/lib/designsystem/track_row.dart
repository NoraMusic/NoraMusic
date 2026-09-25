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

  @override
  Widget build(BuildContext context) {
    final colors = NoraThemeExtension.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      selected: isPlaying,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: NoraSpacing.s8),
        child: Row(
          children: [
            if (rank != null) ...[
              SizedBox(
                width: 26,
                child: isPlaying
                    ? Center(
                        child: Icon(
                          Icons.graphic_eq,
                          color: colors.accent,
                          size: 20,
                        ),
                      )
                    : Text(
                        rank.toString().padLeft(2, '0'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: colors.textSecondary,
                        ),
                      ),
              ),
              const SizedBox(width: NoraSpacing.s8),
            ],
            Expanded(
              child: InkWell(
                onTap: onTap,
                borderRadius: NoraRadii.small,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: NoraSpacing.s8),
                  child: Row(
                    children: [
                      CoverImage(
                        semanticLabel: '$title 封面',
                        size: 52,
                        image: cover,
                        gradientColors: gradientColors,
                        title: title,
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
                              style: text.bodyLarge?.copyWith(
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
            if (onMore != null)
              IconButton(
                tooltip: '$title 更多操作',
                onPressed: onMore,
                icon: const Icon(Icons.more_vert),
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
