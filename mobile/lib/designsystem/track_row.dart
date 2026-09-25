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
    this.isPlaying = false,
    this.onTap,
    this.onMore,
  });

  final String title;
  final String artist;
  final String? album;
  final String? source;
  final String? quality;
  final ImageProvider? cover;
  final bool isPlaying;
  final VoidCallback? onTap;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final colors = NoraThemeExtension.of(context);
    final text = Theme.of(context).textTheme;
    final details = [
      artist,
      if (album?.isNotEmpty ?? false) album!,
      if (source?.isNotEmpty ?? false) source!,
      if (quality?.isNotEmpty ?? false) quality!,
    ].join(' · ');
    return Semantics(
      container: true,
      selected: isPlaying,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: NoraSpacing.s8),
        child: Row(
          children: [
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
                      ),
                      const SizedBox(width: NoraSpacing.s12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodyLarge?.copyWith(
                                color: isPlaying
                                    ? colors.accent
                                    : colors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              details,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isPlaying) ...[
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
