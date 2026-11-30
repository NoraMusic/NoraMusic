import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 下载时选择的音质结果。quality 为 null 表示按音源声明的最高音质自动查询。
final class DownloadQualityChoice {
  /// null 对应面板中的"自动"选项。
  const DownloadQualityChoice(this.quality);

  final AudioQuality? quality;
}

/// 返回音质对应的中文展示名称（码率或格式）。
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

/// 返回 [tracks] 可以请求的音质选项列表。
///
/// 音源握手信息是唯一依据；歌曲级目录提示只描述单个资源，
/// 不得用它掩盖音源实际支持的音质。
List<AudioQuality> downloadQualityOptions({
  required Iterable<Track> tracks,
  required Map<SourceCode, Set<String>> declaredQualities,
}) {
  final options = <AudioQuality>{};
  for (final track in tracks) {
    final declared = declaredQualities[track.key.sourceCode] ?? const {};
    for (final quality in declared) {
      for (final entry in TrackResolver.qualityStrings.entries) {
        if (entry.value == quality) options.add(entry.key);
      }
    }
  }
  return options.toList()..sort((a, b) => a.index.compareTo(b.index));
}

/// 弹出下载音质选择底部面板；返回所选音质，null 表示用户取消。
Future<DownloadQualityChoice?> chooseDownloadQuality(
  BuildContext context,
  Iterable<Track> tracks, {
  bool fullBleed = false,
  AnimationStyle? animationStyle,
  PopupRoute<dynamic>? replaces,
}) {
  final candidates = tracks.where(canDownloadTrack).toList(growable: false);
  if (candidates.isEmpty) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('所选曲目没有可下载的音源')));
    return Future.value();
  }
  return showNoraSheet<DownloadQualityChoice>(
    context,
    title: '选择下载音质',
    fullBleed: fullBleed,
    animationStyle: animationStyle,
    replaces: replaces,
    child: Builder(
      builder: (context) => DownloadQualityContent(
        tracks: candidates,
        onSelected: (choice) => Navigator.pop(context, choice),
      ),
    ),
  );
}

/// 音质选择面板内容：列出"自动"（默认推荐）与音源声明支持的各音质选项。
final class DownloadQualityContent extends ConsumerWidget {
  const DownloadQualityContent({
    super.key,
    required this.tracks,
    required this.onSelected,
  });

  final List<Track> tracks;
  final ValueChanged<DownloadQualityChoice> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    if (isIOS &&
        tracks.every((track) => track.key.sourceCode == SourceCode.demo)) {
      return _QualityTile(
        icon: Icons.high_quality_outlined,
        color: tokens.colors.accent,
        title: '试听音频 WAV',
        subtitle: tracks.length == 1 ? '保存到离线随身听' : '下载 ${tracks.length} 首试听曲目',
        onTap: () => onSelected(const DownloadQualityChoice(null)),
      );
    }
    final active = ref.watch(sourceManagerProvider).active;
    final declaredQualities = <SourceCode, Set<String>>{
      if (active.isReady)
        for (final entry in active.capabilities.entries)
          entry.key: entry.value.qualities,
    };
    final options = downloadQualityOptions(
      tracks: tracks,
      declaredQualities: declaredQualities,
    );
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
          title: highest == null
              ? '自动'
              : '自动 · ${downloadQualityLabel(highest)}',
          subtitle: '从音源最高品质开始，不支持时逐级降级',
          trailing: _RecommendBadge(color: tokens.colors.accent),
          onTap: () => onSelected(const DownloadQualityChoice(null)),
        ),
        for (final quality in options)
          _QualityTile(
            icon: Icons.high_quality_outlined,
            color: tokens.colors.textSecondary,
            title: downloadQualityLabel(quality),
            subtitle: _downloadQualityDescription(quality),
            onTap: () => onSelected(DownloadQualityChoice(quality)),
          ),
      ],
    );
  }
}

/// 单个音质选项条目：图标、标题、副标题说明与可选尾部徽标的可点击卡片。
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
    return GlassCard(
      intensity: GlassIntensity.light,
      enableBlur: false,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderRadius: tokens.shape.rMd,
      onTap: onTap,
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
    );
  }
}

/// "推荐"小徽标，用于标记默认的自动音质选项。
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
