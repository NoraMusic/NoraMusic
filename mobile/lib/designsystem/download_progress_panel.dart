import 'package:flutter/material.dart';
import 'package:noramusic/core/services/download_progress.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Byte-based feedback shared by APK, theme and font downloads.
class DownloadProgressPanel extends StatelessWidget {
  const DownloadProgressPanel({super.key, required this.progress});

  final DownloadProgress progress;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Semantics(
      label: '${progress.sizeLabel}，${progress.speedLabel}，${progress.timeLabel}',
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(progress.sizeLabel,
                style: tokens.typo.body.copyWith(color: tokens.colors.textPrimary)),
            SizedBox(height: tokens.space.xs),
            Wrap(
              spacing: tokens.space.md,
              runSpacing: tokens.space.xs,
              children: [
                if (progress.phase == DownloadPhase.transferring)
                  Text(progress.speedLabel,
                      style: tokens.typo.numeric.copyWith(color: tokens.colors.textSecondary)),
                Text(progress.timeLabel,
                    style: tokens.typo.caption.copyWith(color: tokens.colors.textSecondary)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
