import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// The quality selected for a download. A null quality means that the source
/// should be queried from its highest advertised quality.
final class DownloadQualityChoice {
  const DownloadQualityChoice(this.quality);

  final AudioQuality? quality;
}

String downloadQualityLabel(AudioQuality quality) => switch (quality) {
  AudioQuality.standard => '标准 128k',
  AudioQuality.high => '高品 320k',
  AudioQuality.lossless => '无损 FLAC',
  AudioQuality.hires => 'Hi-Res 24bit',
};

String _downloadQualityDescription(AudioQuality quality) => switch (quality) {
  AudioQuality.standard => '体积小，更省流量',
  AudioQuality.high => '音质与体积均衡',
  AudioQuality.lossless => '无损音质，体积较大',
  AudioQuality.hires => '录音室级音质，体积最大',
};

Future<DownloadQualityChoice?> chooseDownloadQuality(
  BuildContext context,
  Iterable<Track> tracks,
) {
  return showNoraSheet<DownloadQualityChoice>(
    context,
    title: '选择下载音质',
    child: _DownloadQualitySheet(tracks: tracks.toList(growable: false)),
  );
}

final class _DownloadQualitySheet extends StatelessWidget {
  const _DownloadQualitySheet({required this.tracks});

  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final hinted = <AudioQuality>{
      for (final track in tracks) ...track.qualityHints,
    };
    final options = hinted.toList()..sort((a, b) => a.index.compareTo(b.index));
    final highest = options.isEmpty ? null : options.last;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tracks.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '将为 ${tracks.length} 首歌曲下载',
              style: TextStyle(
                fontSize: 12,
                color: tokens.colors.textSecondary,
              ),
            ),
          ),
        _QualityTile(
          icon: Icons.auto_awesome,
          color: tokens.colors.accent,
          title: highest == null ? '自动' : '自动 · ${downloadQualityLabel(highest)}',
          subtitle: '从音源最高品质开始，不支持时逐级降级',
          trailing: _RecommendBadge(color: tokens.colors.accent),
          onTap: () => Navigator.pop(context, DownloadQualityChoice(highest)),
        ),
        for (final quality in options)
          _QualityTile(
            icon: Icons.high_quality_outlined,
            color: tokens.colors.textSecondary,
            title: downloadQualityLabel(quality),
            subtitle: _downloadQualityDescription(quality),
            onTap: () =>
                Navigator.pop(context, DownloadQualityChoice(quality)),
          ),
      ],
    );
  }
}

class _QualityTile extends StatelessWidget {
  const _QualityTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: tokens.colors.surfaceVariant,
        borderRadius: tokens.shape.rMd,
        child: InkWell(
          borderRadius: tokens.shape.rMd,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecommendBadge extends StatelessWidget {
  const _RecommendBadge({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '推荐',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
