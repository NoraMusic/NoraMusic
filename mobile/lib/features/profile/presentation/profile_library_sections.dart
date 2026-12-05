part of 'profile_page.dart';

/// 三列乐库快捷入口：半透明轻毛玻璃胶囊（浮在顶部氛围光晕之上），展示真实歌曲数量。
class _LibraryAssetRow extends ConsumerWidget {
  const _LibraryAssetRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final (favoriteCount, recentCount) = ref.watch(
      playerProvider.select(
        (player) => (player.favorites.length, player.recentTracks.length),
      ),
    );
    final offlineCount = ref.watch(offlineTracksProvider).value?.length ?? 0;

    return Row(
      spacing: tokens.space.sm,
      children: [
        Expanded(
          child: _LibraryAssetCard(
            title: '收藏',
            countLabel: '$favoriteCount首',
            semanticTitle: '我的收藏，$favoriteCount首',
            route: '/library/favorites',
            icon: Icons.favorite_rounded,
            iconColor: colors.accent,
          ),
        ),
        Expanded(
          child: _LibraryAssetCard(
            title: '最近',
            countLabel: '$recentCount首',
            semanticTitle: '最近播放，$recentCount首',
            route: '/library/recent',
            icon: Icons.watch_later_rounded,
            iconColor: colors.textSecondary,
          ),
        ),
        Expanded(
          child: _LibraryAssetCard(
            title: '离线',
            countLabel: '$offlineCount首',
            semanticTitle: '离线与本地，$offlineCount首',
            route: '/library/offline',
            icon: Icons.download_for_offline_rounded,
            iconColor: colors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _LibraryAssetCard extends StatelessWidget {
  const _LibraryAssetCard({
    required this.title,
    required this.countLabel,
    required this.semanticTitle,
    required this.route,
    required this.icon,
    required this.iconColor,
  });

  final String title;
  final String countLabel;
  final String semanticTitle;
  final String route;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    final radius = tokens.shape.rMd;

    final inner = DecoratedBox(
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.74),
        borderRadius: radius,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.86),
          width: 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          hoverColor: Colors.transparent,
          highlightColor: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.04),
          onTap: () => _openProfileRoute(context, route),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.space.sm + 2,
                vertical: tokens.space.sm,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: tokens.space.sm,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: iconColor.withValues(
                        alpha: isDark ? 0.18 : 0.12,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: 28,
                      child: Center(
                        child: Icon(
                          icon,
                          size: 15,
                          color: iconColor,
                          applyTextScaling: false,
                        ),
                      ),
                    ),
                  ),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typo.bodyStrong.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          countLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typo.label.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: colors.textSecondary,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      label: semanticTitle,
      child: Tooltip(
        message: semanticTitle,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.05),
              width: 0.5,
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.035),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: inner,
          ),
        ),
      ),
    );
  }
}

class _RecentTracks extends ConsumerWidget {
  const _RecentTracks({required this.horizontalPadding});

  final EdgeInsets horizontalPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final tracks = ref.watch(
      playerProvider.select((player) => player.recentTracks),
    );
    final titleStyle = tokens.typo.caption.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
    );
    final artistStyle = tokens.typo.label.copyWith(
      fontSize: 11,
      color: colors.textSecondary,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: home.sectionTitleGap,
      children: [
        Padding(
          padding: horizontalPadding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Semantics(
                header: true,
                button: true,
                label: '最近常听，查看全部',
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () => _openProfileRoute(context, '/library/recent'),
                    borderRadius: home.innerRadius,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: tokens.space.xxs,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text('最近常听', style: home.sectionTitleStyle),
                          SizedBox(width: tokens.space.xs),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: tokens.heights.iconMd,
                            color: colors.textSecondary,
                            applyTextScaling: false,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (tracks.isEmpty)
          Padding(
            padding: horizontalPadding,
            child: Text(
              '还没有播放记录',
              style: tokens.typo.caption.copyWith(color: colors.textSecondary),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final viewportFromStart = math.max(
                0.0,
                constraints.maxWidth - horizontalPadding.left,
              );
              // 黄金横滑比例：首屏完整展示 3 张 + 第 4 张露出约 26%。
              final coverSize = ((viewportFromStart - 3 * home.gridGap) / 3.26)
                  .clamp(96.0, 118.0);
              return SizedBox(
                height:
                    coverSize +
                    _lineHeight(context, titleStyle) +
                    _lineHeight(context, artistStyle) +
                    tokens.space.sm +
                    tokens.space.xxs +
                    4,
                child: ListView.separated(
                  primary: false,
                  padding: horizontalPadding,
                  scrollDirection: Axis.horizontal,
                  itemCount: tracks.length,
                  findItemIndexCallback: (key) {
                    final index = tracks.indexWhere(
                      (track) => ValueKey(track.key) == key,
                    );
                    return index < 0 ? null : index;
                  },
                  separatorBuilder: (context, index) =>
                      SizedBox(width: home.gridGap),
                  itemBuilder: (context, index) => _RecentTrackTile(
                    key: ValueKey(tracks[index].key),
                    track: tracks[index],
                    coverSize: coverSize,
                    titleStyle: titleStyle,
                    artistStyle: artistStyle,
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _RecentTrackTile extends ConsumerWidget {
  const _RecentTrackTile({
    super.key,
    required this.track,
    required this.coverSize,
    required this.titleStyle,
    required this.artistStyle,
  });

  final Track track;
  final double coverSize;
  final TextStyle titleStyle;
  final TextStyle artistStyle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    final (isCurrent, isPlaying) = ref.watch(
      playerProvider.select(
        (player) => (player.catalogTrack?.key == track.key, player.isPlaying),
      ),
    );
    final playingThis = isCurrent && isPlaying;
    final artistLabel = track.artists.map((artist) => artist.name).join(' / ');
    final coverRadius = BorderRadius.circular(16);
    final coverPixels = (coverSize * MediaQuery.devicePixelRatioOf(context))
        .ceil();

    return SizedBox(
      width: coverSize,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: coverRadius,
          onTap: () {
            HapticFeedback.lightImpact();
            final player = ref.read(playerProvider);
            final notifier = ref.read(playerProvider.notifier);
            if (player.catalogTrack?.key == track.key) {
              if (!player.isLoading) notifier.togglePlay();
            } else {
              notifier.playCatalogTrack(track);
            }
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: SizedBox.square(
                  dimension: coverSize,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                          borderRadius: coverRadius,
                          border: Border.fromBorderSide(home.cardBorder),
                        ),
                        child: CoverImage(
                          semanticLabel: track.title,
                          size: coverSize,
                          image: catalogTrackCover(
                            ref,
                            track,
                            preferHighResolution: true,
                            maxDecodeDimension: coverPixels,
                          ),
                          borderRadius: coverRadius,
                          shimmerWhileLoading: true,
                        ),
                      ),
                      PositionedDirectional(
                        bottom: 8,
                        end: 8,
                        child: ClipOval(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: playingThis
                                  ? colors.accent
                                  : const Color(0xA612141A),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: playingThis
                                    ? Colors.white.withValues(alpha: 0.28)
                                    : Colors.white.withValues(alpha: 0.36),
                                width: 0.9,
                              ),
                              boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: dark ? 0.36 : 0.22,
                                    ),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: SizedBox.square(
                                dimension: 28,
                                child: Center(
                                  child: Icon(
                                    playingThis
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 16,
                                    color: Colors.white,
                                    applyTextScaling: false,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                  ),
                ),
              ),
              SizedBox(height: tokens.space.sm),
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: titleStyle.copyWith(
                  color: isCurrent ? colors.accent : colors.textPrimary,
                ),
              ),
              SizedBox(height: tokens.space.xxs),
              Text(
                artistLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: artistStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistHeading extends ConsumerWidget {
  const _PlaylistHeading({required this.count});

  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: tokens.space.sm,
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            spacing: tokens.space.xs + tokens.space.xxs,
            children: [
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text('我的歌单', style: home.sectionTitleStyle),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceVariant,
                  borderRadius: home.pillRadius,
                  border: Border.fromBorderSide(home.cardBorder),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space.sm,
                    vertical: tokens.space.xxs,
                  ),
                  child: Text(
                    '$count',
                    style: tokens.typo.label.copyWith(
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                    semanticsLabel: '$count 个歌单',
                  ),
                ),
              ),
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: tokens.space.xs + 2,
          children: [
            _PlaylistHeaderPillButton(
              icon: Icons.link_rounded,
              label: '导入',
              tooltip: '导入歌单',
              onTap: () =>
                  _openProfileRoute(context, '/library/playlists/import'),
            ),
            _PlaylistHeaderIconButton(
              icon: Icons.add_rounded,
              tooltip: '新建歌单',
              onTap: () => showCreatePlaylistDialog(context, ref),
            ),
          ],
        ),
      ],
    );
  }
}

class _PlaylistHeaderIconButton extends StatelessWidget {
  const _PlaylistHeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Material(
            color: colors.surface,
            shape: CircleBorder(side: home.cardBorder),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox.square(
                dimension: 32,
                child: Center(
                  child: Icon(
                    icon,
                    size: tokens.heights.iconSm + 1,
                    color: colors.textPrimary,
                    applyTextScaling: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaylistHeaderPillButton extends StatelessWidget {
  const _PlaylistHeaderPillButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: home.pillRadius,
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Material(
            color: colors.surface,
            shape: StadiumBorder(side: home.cardBorder),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 32,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space.sm + tokens.space.xxs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: tokens.heights.iconSm - 1,
                        color: colors.textSecondary,
                        applyTextScaling: false,
                      ),
                      SizedBox(width: tokens.space.xs),
                      Text(
                        label,
                        maxLines: 1,
                        style: tokens.typo.caption.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _playlistTrackCountLabel(int count) => '$count首';

double _playlistTrackCountWidth(
  BuildContext context,
  List<LibraryPlaylist> playlists,
  TextStyle style,
) {
  if (playlists.isEmpty) return 0;

  final textStyle = DefaultTextStyle.of(context).style
      .merge(style)
      .copyWith(
        fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
        letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
        wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
      );
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
    maxLines: 1,
  );
  var width = 0.0;
  for (final count
      in playlists.map((playlist) => playlist.tracks.length).toSet()) {
    painter
      ..text = TextSpan(text: _playlistTrackCountLabel(count), style: textStyle)
      ..layout();
    width = math.max(width, painter.width);
  }
  painter.dispose();
  return width.ceilToDouble();
}

class _PlaylistRow extends ConsumerWidget {
  const _PlaylistRow({
    super.key,
    required this.playlist,
    required this.trackCountWidth,
    required this.trackCountStyle,
    required this.first,
    required this.last,
  });

  final LibraryPlaylist playlist;
  final double trackCountWidth;
  final TextStyle trackCountStyle;
  final bool first;
  final bool last;

  String get _route => '/library/playlists/${Uri.encodeComponent(playlist.id)}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final list = tokens.components.list;
    final coverSize = list.coverSize;
    final menuSize = math.max(44.0, tokens.heights.touchTarget);
    final space = tokens.space;
    final radius = BorderRadius.vertical(
      top: first ? home.cardRadius.topLeft : Radius.zero,
      bottom: last ? home.cardRadius.bottomLeft : Radius.zero,
    );
    final border = home.cardBorder;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: radius,
        border: Border(
          left: border,
          right: border,
          top: first ? border : BorderSide.none,
          bottom: last ? border : BorderSide.none,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            if (!first && list.showDividers)
              Padding(
                padding: EdgeInsetsDirectional.only(
                  start: space.md + 2 + coverSize + list.gap,
                  end: space.md + 2,
                ),
                child: Divider(
                  height: list.dividerThickness,
                  thickness: list.dividerThickness,
                  color: colors.hairline,
                ),
              ),
            InkWell(
              onTap: () => context.push(_route),
              child: Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  space.md + 2,
                  space.sm,
                  space.md + 2,
                  space.sm,
                ),
                child: Row(
                  spacing: list.gap,
                  children: [
                    NoraHero(
                      tag: 'library-playlist-cover:${playlist.id}',
                      borderRadius: home.innerRadius,
                      child: CoverImage(
                        semanticLabel: '${playlist.title} 封面',
                        size: coverSize,
                        image: libraryPlaylistCover(
                          ref,
                          playlist,
                          preferHighResolution: true,
                        ),
                        borderRadius: home.innerRadius,
                        shimmerWhileLoading: true,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            playlist.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.typo.bodyStrong.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                          SizedBox(height: space.xxs),
                          Wrap(
                            spacing: space.xs + space.xxs,
                            runSpacing: space.xxs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                width: trackCountWidth,
                                child: Text(
                                  _playlistTrackCountLabel(
                                    playlist.tracks.length,
                                  ),
                                  style: trackCountStyle,
                                ),
                              ),
                              _PlaylistSourceBadge(playlist: playlist),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox.square(
                      dimension: menuSize,
                      child: Builder(
                        builder: (menuContext) => IconButton(
                          tooltip: '更多操作',
                          onPressed: () => _showPlaylistActions(
                            context,
                            ref,
                            playlist,
                            _route,
                            anchorContext: menuContext,
                          ),
                          padding: EdgeInsets.zero,
                          alignment: AlignmentDirectional.centerEnd,
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: tokens.heights.iconMd,
                            color: colors.textSecondary,
                            applyTextScaling: false,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showPlaylistActions(
  BuildContext context,
  WidgetRef ref,
  LibraryPlaylist playlist,
  String route, {
  required BuildContext anchorContext,
}) async {
  final tokens = NoraTokens.of(context);
  final action = await showNoraAnchoredMenu<_PlaylistAction>(
    context,
    anchorContext: anchorContext,
    horizontalAlign: Alignment.centerRight,
    builder: (menuContext) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NoraAnchoredMenuItem(
          leading: Icon(
            Icons.queue_music_rounded,
            size: tokens.heights.iconMd,
            color: tokens.colors.textPrimary,
          ),
          title: '查看歌单',
          onTap: () => Navigator.of(menuContext).pop(_PlaylistAction.open),
        ),
        if (playlist.tracks.isNotEmpty)
          NoraAnchoredMenuItem(
            leading: Icon(
              Icons.star_border_rounded,
              size: tokens.heights.iconMd,
              color: tokens.colors.textPrimary,
            ),
            title: '收藏全部歌曲',
            maxLines: 2,
            onTap: () {
              if (ModalRoute.isCurrentOf(menuContext) == true) {
                Navigator.of(menuContext).pop(_PlaylistAction.addToFavorites);
              }
            },
          ),
        NoraAnchoredMenuItem(
          leading: Icon(
            Icons.delete_outline_rounded,
            size: tokens.heights.iconMd,
            color: tokens.colors.danger,
          ),
          title: '删除歌单',
          destructive: true,
          onTap: () => Navigator.of(menuContext).pop(_PlaylistAction.delete),
        ),
      ],
    ),
  );
  if (!context.mounted || action == null) return;
  switch (action) {
    case _PlaylistAction.open:
      context.push(route);
    case _PlaylistAction.addToFavorites:
      final tracks = ref
          .read(libraryProvider.notifier)
          .byId(playlist.id)
          ?.tracks;
      final added = tracks == null
          ? 0
          : ref.read(playerProvider.notifier).addFavoriteTracks(tracks);
      final message = switch (tracks) {
        null => '歌单已不存在',
        [] => '歌单暂无歌曲',
        _ when added == 0 => '歌单里的歌曲已全部收藏',
        _ => '已将 $added 首歌曲添加到「我的收藏」',
      };
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.fromLTRB(
              tokens.space.pageH,
              0,
              tokens.space.pageH,
              NoraFloatingDockClearance.of(context) + tokens.space.sm,
            ),
            content: Text(message),
          ),
        );
    case _PlaylistAction.delete:
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => NoraGlassDialog(
          title: const Text('删除歌单？'),
          content: Text('将删除「${playlist.title}」，不会影响收藏和播放历史。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('删除'),
            ),
          ],
        ),
      );
      if (confirmed == true && context.mounted) {
        ref.read(libraryProvider.notifier).removePlaylist(playlist.id);
      }
  }
}

enum _PlaylistAction { open, addToFavorites, delete }

/// 歌单来源紧凑视觉标签：平台歌单展示柔和品牌色胶囊 + 品牌色圆点 + 简称，本地自建展示中性标识。
class _PlaylistSourceBadge extends StatelessWidget {
  const _PlaylistSourceBadge({required this.playlist});

  final LibraryPlaylist playlist;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    final platform = playlist.platform;
    final hasPlatform = platform != null && platform.isNotEmpty;
    final brandColor = hasPlatform
        ? SourceChip.brandColorOf(platform, fallback: colors.accent)
        : null;
    final needsLightDotRim =
        !isDark && brandColor != null && brandColor.computeLuminance() > 0.65;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: brandColor != null
            ? brandColor.withValues(alpha: isDark ? 0.16 : 0.12)
            : colors.surfaceVariant,
        borderRadius: tokens.shape.rPill,
        border: Border.all(
          color: brandColor != null
              ? brandColor.withValues(alpha: isDark ? 0.30 : 0.24)
              : colors.hairlineStrong,
          width: 0.75,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(hasPlatform ? 7 : 6.5, 2.5, 8, 2.5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: hasPlatform ? 4.5 : 3.5,
          children: [
            ExcludeSemantics(
              child: brandColor != null
                  ? Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: brandColor,
                        shape: BoxShape.circle,
                        border: needsLightDotRim
                            ? Border.all(
                                color: Colors.black.withValues(alpha: 0.14),
                                width: 0.5,
                              )
                            : null,
                        boxShadow: [
                          BoxShadow(
                            color: brandColor.withValues(
                              alpha: isDark ? 0.55 : 0.35,
                            ),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                    )
                  : Icon(
                      Icons.queue_music_rounded,
                      size: 11.5,
                      color: colors.textTertiary,
                      applyTextScaling: false,
                    ),
            ),
            Flexible(
              child: Text(
                hasPlatform ? SourceChip.nameOf(platform) : '本地',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typo.label.copyWith(
                  fontSize: 10.5,
                  height: 1.2,
                  letterSpacing: 0.15,
                  color: hasPlatform
                      ? colors.textPrimary.withValues(
                          alpha: isDark ? 0.88 : 0.78,
                        )
                      : colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
