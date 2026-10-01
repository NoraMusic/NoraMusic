import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class PlaylistCard extends StatelessWidget {
  const PlaylistCard({
    super.key,
    required this.title,
    required this.playCount,
    required this.source,
    required this.gradient,
    this.onTap,
  });

  final String title;
  final String playCount;
  final String source;
  final List<Color> gradient;
  final VoidCallback? onTap;

  static String sourceName(String code) {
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.shape.md),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: tokens.colors.surface,
          borderRadius: BorderRadius.circular(tokens.shape.md),
          border: Border.all(color: tokens.colors.hairline),
          boxShadow: [
            BoxShadow(
              color: tokens.colors.shadow,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CoverImage(
                    semanticLabel: '$title 封面',
                    size: double.infinity,
                    gradientColors: gradient,
                    title: title,
                    borderRadius: BorderRadius.zero,
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 3),
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tokens.colors.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 0, 11, 11),
              child: Row(
                children: [
                  Icon(
                    Icons.play_arrow,
                    size: 11,
                    color: tokens.colors.textSecondary,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      playCount,
                      style: TextStyle(fontSize: 11, color: tokens.colors.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.colors.surfaceVariant,
                      borderRadius: BorderRadius.circular(tokens.shape.sm),
                    ),
                    child: Text(
                      sourceName(source),
                      style: TextStyle(
                        fontSize: 10,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
