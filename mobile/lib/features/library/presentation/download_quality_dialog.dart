import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/nora_anchored_menu.dart';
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
  AudioQuality.standard => '省流量',
  AudioQuality.high => '均衡',
  AudioQuality.lossless => '无损',
  AudioQuality.hires => '母带级',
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

/// 弹出下载音质选择：传入 [anchorContext] 时紧贴下载操作按钮就近弹出紧凑菜单，
/// 未传入时回退为底部面板；返回所选音质，null 表示用户取消。
Future<DownloadQualityChoice?> chooseDownloadQuality(
  BuildContext context,
  Iterable<Track> tracks, {
  BuildContext? anchorContext,
  Alignment horizontalAlign = Alignment.centerLeft,
  AudioQuality? selectedQuality,
  bool hasExplicitSelection = false,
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
  if (anchorContext != null && anchorContext.mounted) {
    return showNoraAnchoredMenu<DownloadQualityChoice>(
      context,
      anchorContext: anchorContext,
      width: 248,
      horizontalAlign: horizontalAlign,
      builder: (menuContext) => _AnchoredDownloadQualityMenu(
        tracks: candidates,
        selectedQuality: selectedQuality,
        hasExplicitSelection: hasExplicitSelection,
        onSelected: (choice) => Navigator.of(menuContext).pop(choice),
      ),
    );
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

class _AnchoredDownloadQualityMenu extends ConsumerWidget {
  const _AnchoredDownloadQualityMenu({
    required this.tracks,
    required this.onSelected,
    this.selectedQuality,
    this.hasExplicitSelection = false,
  });

  final List<Track> tracks;
  final ValueChanged<DownloadQualityChoice> onSelected;
  final AudioQuality? selectedQuality;
  final bool hasExplicitSelection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    if (isIOS &&
        tracks.every((track) => track.key.sourceCode == SourceCode.demo)) {
      return NoraAnchoredMenuItem(
        leading: _QualityTierBadge.custom(
          label: 'WAV',
          color: colors.accent,
          selected: true,
        ),
        title: '试听音频 WAV',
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
    final autoSelected = hasExplicitSelection && selectedQuality == null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NoraAnchoredMenuItem(
          leading: SizedBox(
            width: 24,
            child: Center(
              child: Icon(
                Icons.auto_awesome_rounded,
                size: tokens.heights.iconMd,
                color: colors.accent,
              ),
            ),
          ),
          title: highest == null
              ? '自动'
              : '自动 · ${downloadQualityLabel(highest)}',
          selected: autoSelected,
          trailing: _RecommendBadge(color: colors.accent),
          onTap: () => onSelected(const DownloadQualityChoice(null)),
        ),
        for (final quality in options) ...[
          NoraAnchoredMenuItem(
            leading: _QualityTierBadge(
              quality: quality,
              selected: hasExplicitSelection && selectedQuality == quality,
            ),
            title: downloadQualityLabel(quality),
            selected: hasExplicitSelection && selectedQuality == quality,
            trailing: hasExplicitSelection && selectedQuality == quality
                ? Icon(Icons.check_rounded, size: 18, color: colors.accent)
                : Text(
                    _downloadQualityDescription(quality),
                    style: tokens.typo.label.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
            onTap: () => onSelected(DownloadQualityChoice(quality)),
          ),
        ],
      ],
    );
  }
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
        leading: _QualityTierBadge.custom(
          label: 'WAV',
          color: tokens.colors.accent,
          selected: true,
        ),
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
          leading: SizedBox(
            width: 24,
            child: Center(
              child: Icon(
                Icons.auto_awesome_rounded,
                size: 20,
                color: tokens.colors.accent,
              ),
            ),
          ),
          title: highest == null
              ? '自动'
              : '自动 · ${downloadQualityLabel(highest)}',
          subtitle: '优先最高音质',
          trailing: _RecommendBadge(color: tokens.colors.accent),
          onTap: () => onSelected(const DownloadQualityChoice(null)),
        ),
        for (final quality in options)
          _QualityTile(
            leading: _QualityTierBadge(quality: quality),
            title: downloadQualityLabel(quality),
            subtitle: _downloadQualityDescription(quality),
            onTap: () => onSelected(DownloadQualityChoice(quality)),
          ),
      ],
    );
  }
}

/// 等宽圆角细边框音质档位徽标（SD / HQ / SQ / HR），兼容深浅色与选中态。
class _QualityTierBadge extends StatelessWidget {
  const _QualityTierBadge({required AudioQuality this.quality, this.selected = false})
    : _customLabel = null,
      _customColor = null;

  const _QualityTierBadge.custom({
    required String label,
    required Color color,
    this.selected = false,
  }) : quality = null,
       _customLabel = label,
       _customColor = color;

  final AudioQuality? quality;
  final bool selected;
  final String? _customLabel;
  final Color? _customColor;

  String get _label =>
      _customLabel ??
      switch (quality!) {
        AudioQuality.standard => 'SD',
        AudioQuality.high => 'HQ',
        AudioQuality.lossless => 'SQ',
        AudioQuality.hires => 'HR',
      };

  Color _resolveColor(NoraThemeTokens tokens) {
    if (selected) return tokens.colors.accent;
    if (_customColor != null) return _customColor;
    final dark = tokens.brightness == Brightness.dark;
    return switch (quality!) {
      AudioQuality.standard => tokens.colors.textTertiary,
      AudioQuality.high => tokens.colors.textSecondary,
      AudioQuality.lossless =>
        dark ? const Color(0xFF8BA4F8) : const Color(0xFF4F64B8),
      AudioQuality.hires =>
        dark ? const Color(0xFFE0B24C) : const Color(0xFFC9972E),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final color = _resolveColor(tokens);
    final dark = tokens.brightness == Brightness.dark;
    return Container(
      width: 24,
      height: 18,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected || quality == AudioQuality.hires
            ? color.withValues(alpha: dark ? 0.14 : 0.08)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: color.withValues(alpha: dark ? 0.85 : 0.78),
          width: 1.1,
        ),
      ),
      child: Text(
        _label,
        maxLines: 1,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: _label.length > 2 ? 8.5 : 9.5,
          fontWeight: FontWeight.w700,
          height: 1.0,
          letterSpacing: -0.2,
          color: color,
        ),
      ),
    );
  }
}

/// 单个音质选项条目：徽标、标题、副标题说明与可选尾部徽标的可点击卡片。
class _QualityTile extends StatelessWidget {
  const _QualityTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final Widget leading;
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
          leading,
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
