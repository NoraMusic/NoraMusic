part of 'profile_page.dart';

/// 等高三列轻卡片：我的收藏、最近播放、离线与本地。
class _LibraryAssetRow extends ConsumerWidget {
  const _LibraryAssetRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    final (favoriteIds, favoriteTracks, recentCount) = ref.watch(
      playerProvider.select(
        (player) => (
          player.favorites,
          player.favoriteCatalogTracks,
          player.recentTracks.length,
        ),
      ),
    );
    final favorites = [for (final id in favoriteIds) ?favoriteTracks[id]];
    final favoriteCover = catalogTrackCover(
      ref,
      favorites.where((track) => track.coverUrl != null).firstOrNull ??
          favorites.firstOrNull,
    );
    final (offlineCount, loadingOffline) = ref.watch(
      offlineInventoryProvider.select(
        (inventory) => (inventory.value?.length, inventory.isLoading),
      ),
    );

    return IntrinsicHeight(
      child: Row(
        spacing: tokens.space.sm + 2,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _LibraryAssetCard(
              title: '我的收藏',
              detail: '${favoriteIds.length} 首',
              route: '/library/favorites',
              leading: _FavoriteAssetBadge(cover: favoriteCover),
            ),
          ),
          Expanded(
            child: _LibraryAssetCard(
              title: '最近播放',
              detail: '$recentCount 首',
              route: '/library/recent',
              leading: _TintedAssetBadge(
                background: colors.accentSubtle,
                icon: Icons.history_rounded,
                iconColor: colors.accent,
              ),
            ),
          ),
          Expanded(
            child: _LibraryAssetCard(
              title: '离线与本地',
              detail: offlineCount == null ? null : '$offlineCount 首',
              loadingDetail: offlineCount == null && loadingOffline,
              route: '/library/offline',
              leading: _TintedAssetBadge(
                background: dark
                    ? colors.surfaceVariant
                    : colors.surfaceSunken,
                icon: Icons.folder_outlined,
                iconColor: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FavoriteAssetBadge extends StatelessWidget {
  const _FavoriteAssetBadge({required this.cover});

  final ImageProvider<Object>? cover;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    final radius = BorderRadius.circular(12);

    if (cover == null) {
      return _TintedAssetBadge(
        background: colors.favorite.withValues(alpha: dark ? 0.22 : 0.14),
        icon: Icons.star_rounded,
        iconColor: colors.favorite,
      );
    }

    return ClipRRect(
      borderRadius: radius,
      child: SizedBox.square(
        dimension: 36,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: cover!,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (context, error, stackTrace) => ColoredBox(
                color: colors.favorite.withValues(alpha: dark ? 0.22 : 0.14),
              ),
            ),
            ColoredBox(color: colors.scrim.withValues(alpha: 0.28)),
            Center(
              child: Icon(
                Icons.star_rounded,
                size: 16,
                color: colors.textOnAccent,
                applyTextScaling: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TintedAssetBadge extends StatelessWidget {
  const _TintedAssetBadge({
    required this.background,
    required this.icon,
    required this.iconColor,
  });

  final Color background;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: SizedBox.square(
        dimension: 36,
        child: Center(
          child: Icon(
            icon,
            size: 18,
            color: iconColor,
            applyTextScaling: false,
          ),
        ),
      ),
    );
  }
}

class _LibraryAssetCard extends StatelessWidget {
  const _LibraryAssetCard({
    required this.leading,
    required this.title,
    required this.route,
    this.detail,
    this.loadingDetail = false,
  });

  final Widget leading;
  final String title;
  final String route;
  final String? detail;
  final bool loadingDetail;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    return _ProfileSurface(
      onTap: () => _openProfileRoute(context, route),
      child: Padding(
        padding: EdgeInsets.all(tokens.space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            leading,
            SizedBox(height: tokens.space.sm + 2),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typo.bodyStrong.copyWith(
                    fontSize: 13.5,
                    color: colors.textPrimary,
                  ),
                ),
                SizedBox(height: tokens.space.xxs),
                if (loadingDetail)
                  NoraSkeletonGroup(
                    label: '加载离线歌曲数量',
                    child: NoraSkeletonBox(
                      width: tokens.space.huge,
                      height: tokens.space.sm,
                      borderRadius: tokens.shape.rPill,
                    ),
                  )
                else if (detail case final text?)
                  Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typo.caption.copyWith(
                      fontSize: 11.5,
                      color: colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileSurface extends StatelessWidget {
  const _ProfileSurface({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    return Material(
      color: tokens.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: home.cardRadius,
        side: home.cardBorder,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: child),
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
              const Spacer(),
              if (tracks.isNotEmpty)
                Semantics(
                  button: true,
                  label: '随心播最近常听',
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: home.pillRadius,
                      onTap: () {
                        HapticFeedback.lightImpact();
                        ref
                            .read(playerProvider.notifier)
                            .playCatalogQueue(tracks);
                      },
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.space.xs,
                          vertical: tokens.space.xxs,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: tokens.space.xxs,
                          children: [
                            Icon(
                              Icons.play_arrow_rounded,
                              size: 15,
                              color: colors.accent,
                              applyTextScaling: false,
                            ),
                            Text(
                              '随心播',
                              style: tokens.typo.label.copyWith(
                                fontSize: 12,
                                color: colors.accent,
                                fontWeight: FontWeight.w600,
                              ),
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
                  separatorBuilder: (context, index) =>
                      SizedBox(width: home.gridGap),
                  itemBuilder: (context, index) => _RecentTrackTile(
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
              if (!player.isPlaying && !player.isLoading) notifier.resume();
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
                          ),
                          borderRadius: coverRadius,
                          shimmerWhileLoading: true,
                        ),
                      ),
                      PositionedDirectional(
                        bottom: 8,
                        end: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: playingThis
                                ? colors.accent
                                : colors.surface.withValues(
                                    alpha: dark ? 0.88 : 0.92,
                                  ),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: colors.shadow.withValues(
                                  alpha: dark ? 0.36 : 0.16,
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
                                    ? Icons.graphic_eq_rounded
                                    : Icons.play_arrow_rounded,
                                size: playingThis ? 15 : 16,
                                color: playingThis
                                    ? colors.textOnAccent
                                    : colors.textPrimary,
                                applyTextScaling: false,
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
  const _PlaylistHeading({
    required this.count,
    required this.gridView,
    required this.onToggleView,
  });

  final int count;
  final bool gridView;
  final VoidCallback onToggleView;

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
            _PlaylistHeaderIconButton(
              icon: gridView
                  ? Icons.view_list_rounded
                  : Icons.grid_view_rounded,
              tooltip: gridView ? '切换为列表视图' : '切换为网格视图',
              iconColor: colors.textSecondary,
              onTap: onToggleView,
            ),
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
    this.iconColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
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
                  color: iconColor ?? colors.textPrimary,
                  applyTextScaling: false,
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
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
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
    );
  }
}

class _PlaylistRow extends ConsumerWidget {
  const _PlaylistRow({
    super.key,
    required this.playlist,
    required this.first,
    required this.last,
  });

  final LibraryPlaylist playlist;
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
                          Row(
                            children: [
                              Text(
                                '${playlist.tracks.length} 首',
                                style: tokens.typo.caption.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                              SizedBox(width: space.xs + space.xxs),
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

/// 歌单网格卡片：保留封面、来源标签、曲目数及更多菜单操作。
class _PlaylistGridCard extends ConsumerWidget {
  const _PlaylistGridCard({super.key, required this.playlist});

  final LibraryPlaylist playlist;

  String get _route => '/library/playlists/${Uri.encodeComponent(playlist.id)}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final space = tokens.space;

    return _ProfileSurface(
      onTap: () => context.push(_route),
      child: Padding(
        padding: EdgeInsets.all(space.sm + 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (context, constraints) => Stack(
                  fit: StackFit.expand,
                  children: [
                    NoraHero(
                      tag: 'library-playlist-cover:${playlist.id}',
                      borderRadius: home.innerRadius,
                      child: CoverImage(
                        semanticLabel: '${playlist.title} 封面',
                        size: constraints.maxWidth,
                        image: libraryPlaylistCover(
                          ref,
                          playlist,
                          preferHighResolution: true,
                        ),
                        borderRadius: home.innerRadius,
                        shimmerWhileLoading: true,
                      ),
                    ),
                    PositionedDirectional(
                      top: 6,
                      start: 6,
                      child: _PlaylistSourceBadge(
                        playlist: playlist,
                        elevatedOverlay: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: space.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        playlist.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typo.bodyStrong.copyWith(
                          fontSize: 13.5,
                          color: colors.textPrimary,
                        ),
                      ),
                      SizedBox(height: space.xxs),
                      Text(
                        '${playlist.tracks.length} 首',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typo.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox.square(
                  dimension: 32,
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
                        size: tokens.heights.iconSm + 2,
                        color: colors.textSecondary,
                        applyTextScaling: false,
                      ),
                    ),
                  ),
                ),
              ],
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

/// 歌单来源紧凑视觉标签：优先展示平台 Logo + 简称，无平台时展示本地自建标识。
class _PlaylistSourceBadge extends StatelessWidget {
  const _PlaylistSourceBadge({
    required this.playlist,
    this.elevatedOverlay = false,
  });

  final LibraryPlaylist playlist;
  final bool elevatedOverlay;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final platform = playlist.platform;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: elevatedOverlay
            ? colors.surface.withValues(alpha: 0.90)
            : colors.surfaceVariant,
        borderRadius: home.pillRadius,
        border: Border.fromBorderSide(home.cardBorder),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space.xs + 2,
          vertical: 1.5,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (platform != null && platform.isNotEmpty) ...[
              SourceLogo(code: platform, size: 12),
              SizedBox(width: tokens.space.xs),
              Text(
                SourceChip.nameOf(platform),
                maxLines: 1,
                style: tokens.typo.label.copyWith(
                  fontSize: 10.5,
                  height: 1.15,
                  color: colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ] else ...[
              Icon(
                Icons.queue_music_rounded,
                size: 11,
                color: colors.textTertiary,
                applyTextScaling: false,
              ),
              SizedBox(width: tokens.space.xxs + 1),
              Text(
                '本地',
                maxLines: 1,
                style: tokens.typo.label.copyWith(
                  fontSize: 10.5,
                  height: 1.15,
                  color: colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
