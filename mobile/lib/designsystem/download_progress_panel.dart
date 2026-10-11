import 'package:flutter/material.dart';
import 'package:noramusic/core/services/download_progress.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// APK、主题与字体下载共用的字节级进度反馈面板。
class DownloadProgressPanel extends StatelessWidget {
  /// 创建下载进度面板。
  const DownloadProgressPanel({super.key, required this.progress});

  /// 当前下载进度快照。
  final DownloadProgress progress;

  /// 展示已下载体积，以及传输阶段的速率与剩余时间。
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
