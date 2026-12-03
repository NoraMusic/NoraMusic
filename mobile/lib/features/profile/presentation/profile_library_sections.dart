part of 'profile_page.dart';

class _LibraryBento extends ConsumerWidget {
  const _LibraryBento();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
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
    final (offlineCount, loadingOffline) = ref.watch(
      offlineInventoryProvider.select(
        (inventory) => (inventory.value?.length, inventory.isLoading),
      ),
    );

    return Column(
      spacing: home.gridGap,
      children: [
        IntrinsicHeight(
          child: Row(
            spacing: home.gridGap,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _FavoriteCard(
                  count: favoriteIds.length,
                  tracks: favorites,
                ),
              ),
              Expanded(
                child: Column(
                  spacing: home.gridGap,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _LibraryShortcut(
                        icon: Icons.history_rounded,
                        title: '最近播放',
                        detail: '$recentCount 首',
                        route: '/library/recent',
                      ),
                    ),
                    Expanded(
                      child: _LibraryShortcut(
                        icon: Icons.folder_outlined,
                        title: '离线与本地',
                        detail: offlineCount == null
                            ? null
                            : '$offlineCount 首离线',
                        loadingDetail: offlineCount == null && loadingOffline,
                        route: '/library/offline',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _ProfileSurface(
          onTap: () => _openProfileRoute(context, '/together'),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: tokens.heights.rowCompact),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.space.lg,
                vertical: tokens.space.sm,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.headphones_outlined,
                    size: tokens.heights.iconMd,
                    color: tokens.colors.textSecondary,
                    applyTextScaling: false,
                  ),
                  SizedBox(width: tokens.space.md),
                  Expanded(
                    child: Text(
                      '一起听',
                      style: tokens.typo.bodyStrong.copyWith(
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '和好友同步听歌',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typo.caption.copyWith(
                      color: tokens.colors.textTertiary,
                    ),
                  ),
                  SizedBox(width: tokens.space.xs),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: tokens.heights.iconSm,
                    color: tokens.colors.textTertiary,
                    applyTextScaling: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FavoriteCard extends ConsumerWidget {
  const _FavoriteCard({required this.count, required this.tracks});

  final int count;
  final List<Track> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    final foreground = dark ? colors.textPrimary : colors.canvasElevated;
    final shade = dark ? colors.canvas : colors.textPrimary;
    final cover = catalogTrackCover(
      ref,
      tracks.where((track) => track.coverUrl != null).firstOrNull ??
          tracks.firstOrNull,
    );

    return Material(
      color: shade,
      shape: RoundedRectangleBorder(
        borderRadius: home.cardRadius,
        side: home.cardBorder,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          if (cover != null)
            Positioned.fill(
              child: Image(
                image: cover,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (context, error, stackTrace) =>
                    const SizedBox.shrink(),
              ),
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.50, 1],
                  colors: [
                    shade.withValues(alpha: 0.44),
                    shade.withValues(alpha: 0.72),
                    shade.withValues(alpha: 0.94),
                  ],
                ),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => _openProfileRoute(context, '/library/favorites'),
              child: Padding(
                padding: EdgeInsets.all(tokens.space.md + 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: tokens.space.sm,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.topStart,
                      child: Icon(
                        Icons.star_rounded,
                        size: tokens.heights.iconMd + 2,
                        color: foreground,
                        applyTextScaling: false,
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      spacing: tokens.space.xs,
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '我的收藏',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typo.heading.copyWith(
                                  color: foreground,
                                ),
                              ),
                              Text(
                                '$count 首',
                                style: tokens.typo.caption.copyWith(
                                  color: foreground.withValues(alpha: 0.85),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton.filled(
                          tooltip: '播放我的收藏',
                          style: IconButton.styleFrom(
                            backgroundColor: foreground,
                            foregroundColor: shade,
                            disabledBackgroundColor: foreground.withValues(
                              alpha: 0.42,
                            ),
                            disabledForegroundColor: shade,
                            minimumSize: Size.square(
                              tokens.heights.touchTarget - 4,
                            ),
                          ),
                          onPressed: tracks.isEmpty
                              ? null
                              : () => ref
                                    .read(playerProvider.notifier)
                                    .playCatalogQueue(tracks),
                          icon: NoraFloatingPlayIcon(
                            size: tokens.heights.iconLg - 2,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryShortcut extends StatelessWidget {
  const _LibraryShortcut({
    required this.icon,
    required this.title,
    required this.route,
    this.detail,
    this.loadingDetail = false,
  });

  final IconData icon;
  final String title;
  final String route;
  final String? detail;
  final bool loadingDetail;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return _ProfileSurface(
      onTap: () => _openProfileRoute(context, route),
      child: Padding(
        padding: EdgeInsets.all(tokens.space.md),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: tokens.space.xs,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(
                  icon,
                  size: tokens.heights.iconMd,
                  color: tokens.colors.textSecondary,
                  applyTextScaling: false,
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: tokens.heights.iconSm,
                  color: tokens.colors.textSecondary,
                  applyTextScaling: false,
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: tokens.typo.bodyStrong.copyWith(
                    color: tokens.colors.textPrimary,
                  ),
                ),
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
                    style: tokens.typo.caption.copyWith(
                      color: tokens.colors.textSecondary,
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
    final tracks = ref.watch(
      playerProvider.select((player) => player.recentTracks),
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
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('最近常听', style: home.sectionTitleStyle),
                ),
              ),
              TextButton(
                onPressed: () => _openProfileRoute(context, '/library/recent'),
                style: TextButton.styleFrom(
                  alignment: AlignmentDirectional.centerEnd,
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(32, 30),
                  padding: EdgeInsets.only(left: tokens.space.xs),
                  foregroundColor: tokens.colors.textSecondary,
                  textStyle: tokens.typo.caption.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Text('全部'),
                    SizedBox(width: tokens.space.xxs),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: tokens.heights.iconSm,
                      applyTextScaling: false,
                    ),
                  ],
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
              style: tokens.typo.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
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
                  .clamp(88.0, 120.0);
              return SizedBox(
                height:
                    coverSize +
                    _lineHeight(context, tokens.typo.caption) +
                    tokens.space.sm +
                    tokens.space.xs,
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
  const _RecentTrackTile({required this.track, required this.coverSize});

  final Track track;
  final double coverSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    return SizedBox(
      width: coverSize,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: home.innerRadius,
          onTap: () {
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
            spacing: tokens.space.sm,
            children: [
              ExcludeSemantics(
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: home.innerRadius,
                    border: Border.fromBorderSide(home.cardBorder),
                  ),
                  child: CoverImage(
                    semanticLabel: track.title,
                    size: coverSize,
                    image: catalogTrackCover(ref, track),
                    borderRadius: home.innerRadius,
                    shimmerWhileLoading: true,
                  ),
                ),
              ),
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typo.caption.copyWith(
                  color: tokens.colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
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
          spacing: tokens.space.xs + tokens.space.xxs,
          children: [
            _PlaylistHeaderPillButton(
              label: '导入',
              onTap: () =>
                  _openProfileRoute(context, '/library/playlists/import'),
            ),
            _PlaylistHeaderPillButton(
              icon: Icons.add_rounded,
              label: '新建',
              tooltip: '新建歌单',
              onTap: () => showCreatePlaylistDialog(context, ref),
            ),
          ],
        ),
      ],
    );
  }
}

class _PlaylistHeaderPillButton extends StatelessWidget {
  const _PlaylistHeaderPillButton({
    this.icon,
    required this.label,
    this.tooltip,
    required this.onTap,
  });

  final IconData? icon;
  final String label;
  final String? tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final button = Material(
      color: colors.surface,
      shape: StadiumBorder(side: home.cardBorder),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space.sm + 3,
            vertical: tokens.space.xs + 1,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (icon case final glyph?) ...[
                Icon(
                  glyph,
                  size: tokens.heights.iconSm - 1,
                  color: colors.textPrimary,
                  applyTextScaling: false,
                ),
                SizedBox(width: tokens.space.xxs),
              ],
              Text(
                label,
                style: tokens.typo.caption.copyWith(
                  fontSize: 12.5,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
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
    final cover = playlist.coverUrl;
    final platform = playlist.platform;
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
                  start: space.md + coverSize + list.gap,
                  end: space.md,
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
                  space.md,
                  space.sm,
                  space.md,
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
                        image: cover == null
                            ? null
                            : catalogCover(
                                ref,
                                cover,
                                platform == null ? null : SourceCode(platform),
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
                          Text(
                            '${playlist.tracks.length} 首',
                            style: tokens.typo.caption.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox.square(
                      dimension: menuSize,
                      child: IconButton(
                        tooltip: '更多操作',
                        onPressed: () => _showActions(context, ref),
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
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showActions(BuildContext context, WidgetRef ref) async {
    final tokens = NoraThemeTokens.of(context);
    final action = await showNoraSheet<_PlaylistAction>(
      context,
      title: playlist.title,
      child: Builder(
        builder: (sheetContext) {
          final navigator = Navigator.of(sheetContext);
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  Icons.queue_music,
                  color: tokens.colors.textPrimary,
                ),
                title: const Text('查看歌单'),
                onTap: () => navigator.pop(_PlaylistAction.open),
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: tokens.colors.danger,
                ),
                title: Text(
                  '删除歌单',
                  style: TextStyle(color: tokens.colors.danger),
                ),
                onTap: () => navigator.pop(_PlaylistAction.delete),
              ),
            ],
          );
        },
      ),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case _PlaylistAction.open:
        context.push(_route);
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
}

enum _PlaylistAction { open, delete }
