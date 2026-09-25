import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

enum PlaylistOwnership { public, personal }

class PlaylistCard extends StatelessWidget {
  const PlaylistCard({
    super.key,
    required this.title,
    required this.trackCount,
    required this.ownership,
    this.source,
    this.cover,
    this.onTap,
  });

  final String title;
  final int trackCount;
  final PlaylistOwnership ownership;
  final String? source;
  final ImageProvider? cover;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = NoraThemeExtension.of(context);
    final text = Theme.of(context).textTheme;
    final ownershipLabel = ownership == PlaylistOwnership.personal
        ? '我的歌单'
        : '公开歌单';
    return InkWell(
      onTap: onTap,
      borderRadius: NoraRadii.small,
      child: Padding(
        padding: const EdgeInsets.all(NoraSpacing.s8),
        child: Row(
          children: [
            CoverImage(semanticLabel: '$title 封面', size: 64, image: cover),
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
                    style: text.titleSmall?.copyWith(color: colors.textPrimary),
                  ),
                  const SizedBox(height: NoraSpacing.s4),
                  Text(
                    '$ownershipLabel · $trackCount 首${source == null ? '' : ' · $source'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: NoraSpacing.s8),
            Icon(Icons.chevron_right, color: colors.textSecondary),
          ],
        ),
      ),
    );
  }
}
