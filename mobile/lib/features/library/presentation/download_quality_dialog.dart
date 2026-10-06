import 'package:flutter/material.dart';
import 'package:noramusic/domain/models/track.dart';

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

Future<DownloadQualityChoice?> chooseDownloadQuality(
  BuildContext context,
  Iterable<Track> tracks,
) {
  return showDialog<DownloadQualityChoice>(
    context: context,
    builder: (_) =>
        DownloadQualityDialog(tracks: tracks.toList(growable: false)),
  );
}

final class DownloadQualityDialog extends StatelessWidget {
  const DownloadQualityDialog({super.key, required this.tracks});

  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    final hinted = <AudioQuality>{
      for (final track in tracks) ...track.qualityHints,
    };
    final options = hinted.toList()..sort((a, b) => a.index.compareTo(b.index));
    final highest = options.isEmpty ? null : options.last;
    final automaticQuality = highest;
    return AlertDialog(
      title: const Text('选择下载音质'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: Text(
                highest == null
                    ? '自动（从音源最高品质开始）'
                    : '自动（最高可用：${downloadQualityLabel(highest)}）',
              ),
              subtitle: const Text('音源不支持时会逐级降级下载'),
              onTap: () => Navigator.pop(
                context,
                DownloadQualityChoice(automaticQuality),
              ),
            ),
            for (final quality in options)
              ListTile(
                leading: const Icon(Icons.high_quality_outlined),
                title: Text(downloadQualityLabel(quality)),
                onTap: () =>
                    Navigator.pop(context, DownloadQualityChoice(quality)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
      ],
    );
  }
}
