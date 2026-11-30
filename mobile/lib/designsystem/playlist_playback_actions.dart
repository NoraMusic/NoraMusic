import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 歌单详情和离线随身听共用的播放与管理操作栏。
class PlaylistPlaybackActions extends StatelessWidget {
  const PlaylistPlaybackActions({
    super.key,
    required this.onPlayAll,
    required this.onShuffle,
    required this.onManage,
  });

  final VoidCallback? onPlayAll;
  final VoidCallback? onShuffle;
  final VoidCallback? onManage;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    final surface = dark
        ? NoraPlaylistDetailTokens.librarySecondaryFillDark
        : NoraPlaylistDetailTokens.librarySecondaryFillLight;
    final foreground = dark
        ? colors.textPrimary
        : NoraPlaylistDetailTokens.libraryTitleLight;
    final secondaryStyle = FilledButton.styleFrom(
      backgroundColor: surface,
      foregroundColor: foreground,
      disabledBackgroundColor: surface,
      disabledForegroundColor: colors.textTertiary,
      elevation: 0,
      minimumSize: Size.zero,
      padding: EdgeInsets.symmetric(horizontal: tokens.space.sm),
      shape: const StadiumBorder(),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      textStyle: tokens.typo.bodyStrong.merge(
        NoraPlaylistDetailTokens.libraryActionStyle,
      ),
    );
    final playStyle = FilledButton.styleFrom(
      backgroundColor: NoraPlaylistDetailTokens.libraryPlayColor,
      foregroundColor: colors.textOnAccent,
      disabledBackgroundColor: surface,
      disabledForegroundColor: colors.textTertiary,
    ).merge(secondaryStyle);

    Widget label(IconData icon, String text) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: NoraPlaylistDetailTokens.libraryMetadataGap,
        children: [
          Icon(icon, size: tokens.heights.iconMd),
          Text(text),
        ],
      ),
    );

    return SizedBox(
      height: NoraPlaylistDetailTokens.libraryActionSize,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: NoraPlaylistDetailTokens.libraryActionGap,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: tokens.shape.rPill,
                boxShadow: onPlayAll == null
                    ? null
                    : const [NoraPlaylistDetailTokens.libraryPlayShadow],
              ),
              child: FilledButton(
                onPressed: onPlayAll,
                style: playStyle,
                child: label(Icons.play_arrow_rounded, '播放全部'),
              ),
            ),
          ),
          Expanded(
            child: FilledButton(
              onPressed: onShuffle,
              style: secondaryStyle,
              child: label(Icons.shuffle_rounded, '随机播放'),
            ),
          ),
          SizedBox.square(
            dimension: NoraPlaylistDetailTokens.libraryActionSize,
            child: IconButton.filled(
              onPressed: onManage,
              tooltip: '批量管理',
              iconSize: NoraPlaylistDetailTokens.libraryManageIconSize,
              style: IconButton.styleFrom(
                backgroundColor: surface,
                foregroundColor: foreground,
                disabledBackgroundColor: surface,
                disabledForegroundColor: colors.textTertiary,
                minimumSize: Size.zero,
                padding: EdgeInsets.zero,
                shape: const CircleBorder(),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.standard,
              ),
              icon: const Icon(Icons.checklist_rounded),
            ),
          ),
        ],
      ),
    );
  }
}
