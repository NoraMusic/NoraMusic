import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';

class ChartCard extends StatelessWidget {
  const ChartCard({
    super.key,
    required this.chart,
    this.onChartTap,
    this.onTrackTap,
  });

  final MockChart chart;
  final VoidCallback? onChartTap;
  final void Function(MockTrack track)? onTrackTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topTracks =
        chart.trackIds.take(3).map(MockDiscoverData.trackById).whereType<MockTrack>().toList();
    final grad = isDark
        ? chart.gradient
        : [
            Color.lerp(chart.gradient[0], Colors.white, 0.62)!,
            Color.lerp(chart.gradient[1], Colors.white, 0.62)!,
          ];
    final nameColor = isDark ? Colors.white : ext.textPrimary;
    final subColor = isDark
        ? Colors.white.withValues(alpha: 0.85)
        : ext.textPrimary.withValues(alpha: 0.72);
    final barColor = isDark
        ? Colors.white.withValues(alpha: 0.85)
        : chart.gradient[0];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
        boxShadow: NoraColors.cardShadow,
      ),
      child: Column(
        children: [
          InkWell(
            onTap: onChartTap,
            child: Container(
              margin: const EdgeInsets.all(10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: grad,
                ),
                borderRadius: NoraRadii.medium,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        chart.name,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: nameColor,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        chart.update,
                        style: TextStyle(fontSize: 11, color: subColor),
                      ),
                    ],
                  ),
                  Icon(
                    Icons.graphic_eq,
                    color: barColor,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          for (var i = 0; i < topTracks.length; i++)
            _ChartTrackItem(
              rank: i + 1,
              track: topTracks[i],
              onTap: () => onTrackTap?.call(topTracks[i]),
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _ChartTrackItem extends StatelessWidget {
  const _ChartTrackItem({
    required this.rank,
    required this.track,
    this.onTap,
  });

  final int rank;
  final MockTrack track;
  final VoidCallback? onTap;

  static final _medalColors = [
    NoraColors.medalGold,
    NoraColors.medalSilver,
    NoraColors.medalBronze,
  ];

  static final _medalShadows = [
    const Color(0xFFF6C453),
    const Color(0xFF96A3B5),
    const Color(0xFFD08A5A),
  ];

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final colors = _medalColors[rank - 1];
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: _medalShadows[rank - 1].withValues(alpha: 0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                '$rank',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            CoverImage(
              semanticLabel: '${track.title} 封面',
              size: 44,
              gradientColors: track.coverGradient,
              title: track.title,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ext.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: ext.textSecondary),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: ext.surfaceVariant,
                borderRadius: NoraRadii.small,
              ),
              child: Text(
                MockDiscoverData.sourceName(track.source),
                style: TextStyle(fontSize: 10, color: ext.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
