import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/theme/tokens/color_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/spectrum_bars.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';

/* ---------- 歌曲评论 ---------- */

/// 弹出歌曲评论弹层，数据取自播放器状态。
Future<void> showCommentsSheet(
  BuildContext context,
  PlaybackQueueItem track, {
  AnimationStyle? animationStyle,
  PopupRoute<dynamic>? replaces,
}) {
  final player = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(playerProvider.notifier);
  unawaited(player.loadCommentsOnOpen());
  const sheet = NoraSheetTokens.standard;
  return showNoraSheet<void>(
    context,
    heightFactor: 0.72,
    fullBleed: true,
    handleSize: Size(sheet.handleWidth, sheet.handleHeight),
    animationStyle: animationStyle,
    replaces: replaces,
    child: PlayerCommentsContent(track: track),
  );
}

/// 播放选项和独立弹层共用的评论内容。
class PlayerCommentsContent extends ConsumerWidget {
  const PlayerCommentsContent({super.key, required this.track});

  final PlaybackQueueItem track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playerProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: _CommentsBody(
          key: ValueKey(state.currentTrack?.id ?? track.id),
          track: state.currentTrack ?? track,
          comments: state.comments,
          remote: state.catalogTrack != null,
          loading: state.commentsLoading,
          error: state.commentsError,
          sort: state.commentsSort,
          onSort: (sort) =>
              ref.read(playerProvider.notifier).loadComments(sort: sort),
          onRefresh: () => ref
              .read(playerProvider.notifier)
              .loadComments(forceRefresh: true),
        ),
      ),
    );
  }
}

class _CommentsBody extends StatefulWidget {
  const _CommentsBody({
    super.key,
    required this.track,
    required this.comments,
    required this.remote,
    required this.loading,
    required this.error,
    required this.sort,
    required this.onSort,
    required this.onRefresh,
  });

  final PlaybackQueueItem track;
  final CommentsDocument? comments;
  final bool remote;
  final bool loading;
  final String? error;
  final CommentSort sort;
  final ValueChanged<CommentSort> onSort;
  final RefreshCallback onRefresh;

  @override
  State<_CommentsBody> createState() => _CommentsBodyState();
}

class _CommentsBodyState extends State<_CommentsBody> {
  final _repliesOpen = <Object>{};
  CommentsDocument? _lastComments;

  @override
  void initState() {
    super.initState();
    _lastComments = widget.comments;
  }

  @override
  void didUpdateWidget(_CommentsBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.comments != null || !widget.loading) {
      _lastComments = widget.comments;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    // 播放器开始请求时清空结果。同排序刷新期间保留已显示的评论。
    final comments =
        widget.comments ??
        (widget.loading && _lastComments?.sort == widget.sort
            ? _lastComments
            : null);
    final header = _CommentsHeader(
      title: widget.track.title,
      total: comments?.total,
      sort: widget.sort,
      onSort: widget.remote ? widget.onSort : null,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final rowHeight = tokens.heights.rowComfortable;
        final scrollHeader =
            constraints.maxHeight <
            rowHeight + MediaQuery.textScalerOf(context).scale(rowHeight);
        final list = CustomScrollView(
          primary: false,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (scrollHeader) SliverToBoxAdapter(child: header),
            NoraSkeletonTransition.sliver(
              loading: widget.loading && comments == null,
              skeleton: SliverToBoxAdapter(
                child: SettingsListSkeleton(
                  padding: EdgeInsets.zero,
                  leadingSize: tokens.space.xl * 2,
                  circle: true,
                  trailing: false,
                  widthFactors: const [0.36, 0.28, 0.9, 0.62],
                  label: '加载歌曲评论',
                ),
              ),
              child: _commentSliver(comments),
            ),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!scrollHeader) header,
            Expanded(
              child: widget.remote
                  ? RefreshIndicator.adaptive(
                      key: ValueKey(widget.sort),
                      semanticsLabel: '刷新评论',
                      onRefresh: () async {
                        if (!widget.loading) await widget.onRefresh();
                      },
                      child: list,
                    )
                  : list,
            ),
          ],
        );
      },
    );
  }

  Widget _commentSliver(CommentsDocument? comments) {
    final tokens = NoraTokens.of(context);
    final items = comments?.items ?? const <CommentItem>[];
    if (widget.error case final error?) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _CommentsPlaceholder(
          icon: CupertinoIcons.exclamationmark_circle,
          title: error,
          actionLabel: '重试',
          onAction: widget.onRefresh,
        ),
      );
    }
    if (!widget.remote) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: _CommentsPlaceholder(
          icon: CupertinoIcons.music_note,
          title: '本地歌曲暂无评论',
          subtitle: '在线音源播放的歌曲可查看评论',
        ),
      );
    }
    if (items.isEmpty) {
      final total = comments?.total ?? 0;
      final hasMoreInNewest = widget.sort == CommentSort.hot && total > 0;
      return SliverFillRemaining(
        hasScrollBody: false,
        child: hasMoreInNewest
            ? _CommentsPlaceholder(
                icon: CupertinoIcons.chat_bubble,
                title: '暂无热门评论',
                subtitle: '该歌曲共有 $total 条评论',
                actionLabel: '查看最新评论',
                onAction: () => widget.onSort(CommentSort.newest),
              )
            : const _CommentsPlaceholder(
                icon: CupertinoIcons.chat_bubble,
                title: '暂无评论',
                subtitle: '这首歌还没有收到评论',
              ),
      );
    }
    final currentYear = DateTime.now().year;
    return SliverPadding(
      padding: EdgeInsets.only(top: tokens.space.xs, bottom: tokens.space.sm),
      sliver: SliverList.separated(
        itemCount: items.length,
        itemBuilder: (context, index) => _commentRow(items[index], currentYear),
        separatorBuilder: (context, index) => SizedBox(height: tokens.space.sm),
      ),
    );
  }

  Widget _commentRow(CommentItem comment, int currentYear) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final commentId = comment.id.isEmpty ? comment : comment.id;
    final showReplies = _repliesOpen.contains(commentId);
    final date = _formatCommentDate(comment.time, currentYear);
    final userName = comment.userName.trim().isEmpty
        ? '匿名用户'
        : comment.userName;
    final primary = tokens.colors.textPrimary;
    final avatarSeed = userName.codeUnits.fold<int>(0, (acc, unit) => acc + unit);
    final avatarTint = NoraColorTokens.memberColor(avatarSeed);
    final cardPad = tokens.space.md + tokens.space.xxs;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.colors.surface.withValues(alpha: isDark ? 0.42 : 0.72),
        borderRadius: tokens.shape.rMd,
        border: Border.all(
          color: isDark
              ? tokens.colors.hairline
              : tokens.colors.surface.withValues(alpha: 0.76),
          width: 0.8,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(cardPad),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: avatarTint.withValues(alpha: isDark ? 0.24 : 0.14),
                  border: Border.all(
                    color: avatarTint.withValues(alpha: isDark ? 0.34 : 0.20),
                    width: 0.8,
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    userName.characters.first,
                    style: tokens.typo.caption.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? Color.lerp(avatarTint, tokens.colors.textPrimary, 0.35)
                          : avatarTint,
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(width: tokens.space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              userName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.typo.bodyStrong.copyWith(
                                color: primary,
                              ),
                            ),
                            if (date.isNotEmpty) ...[
                              SizedBox(height: tokens.space.xxs),
                              Text(
                                date,
                                style: tokens.typo.caption.copyWith(
                                  color: tokens.colors.textTertiary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (comment.likes > 0) ...[
                        SizedBox(width: tokens.space.sm),
                        _likeCount(comment.likes),
                      ],
                    ],
                  ),
                  SizedBox(height: tokens.space.sm),
                  Text(
                    comment.text,
                    style: tokens.typo.body.copyWith(
                      color: primary,
                      height: 1.48,
                    ),
                  ),
                  if (showReplies)
                    Padding(
                      padding: EdgeInsets.only(top: tokens.space.sm),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: isDark
                              ? tokens.colors.surfaceSunken.withValues(alpha: 0.45)
                              : tokens.colors.surfaceSunken.withValues(alpha: 0.60),
                          borderRadius: tokens.shape.rSm,
                          border: Border.all(
                            color: tokens.colors.hairline,
                            width: 0.6,
                          ),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.space.md,
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < comment.replies.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 1,
                                    color: tokens.colors.hairline,
                                  ),
                                _replyRow(comment.replies[i], currentYear),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (comment.replies.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: tokens.space.xs),
                      child: InkWell(
                        borderRadius: tokens.shape.rSm,
                        onTap: () => setState(() {
                          if (!_repliesOpen.remove(commentId)) {
                            _repliesOpen.add(commentId);
                          }
                        }),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: tokens.space.xs + tokens.space.xxs,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  showReplies
                                      ? '收起回复（${comment.replies.length}）'
                                      : '查看回复（${comment.replies.length}）',
                                  style: tokens.typo.caption.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: tokens.colors.accent,
                                  ),
                                ),
                              ),
                              SizedBox(width: tokens.space.xs),
                              Icon(
                                showReplies
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: tokens.heights.iconSm,
                                color: tokens.colors.accent,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _replyRow(CommentReply reply, int currentYear) {
    final tokens = NoraTokens.of(context);
    final date = _formatCommentDate(reply.time, currentYear);
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.space.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${reply.userName}：',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(text: reply.text),
                    ],
                  ),
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.textPrimary,
                  ),
                ),
                if (date.isNotEmpty)
                  Text(
                    date,
                    style: tokens.typo.caption.copyWith(
                      color: _commentsSecondaryColor(tokens),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (reply.likes > 0) ...[
          SizedBox(width: tokens.space.xs),
          _likeCount(reply.likes),
        ],
      ],
    );
  }

  Widget _likeCount(int count) {
    final tokens = NoraTokens.of(context);
    final compactCount = count >= 10000
        ? '${(count / 10000).toStringAsFixed(1)}万'
        : '$count';
    final secondary = _commentsSecondaryColor(tokens);
    return Semantics(
      label: '$count 个赞',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            CupertinoIcons.hand_thumbsup,
            size: tokens.heights.iconSm,
            color: secondary,
          ),
          SizedBox(width: tokens.space.xs),
          Text(
            compactCount,
            style: tokens.typo.numeric.copyWith(color: secondary),
          ),
        ],
      ),
    );
  }
}

String _formatCommentDate(String raw, int currentYear) {
  final time = raw.trim();
  // 部分音源用 0 表示缺失的回复时间。
  if (time == '0') return '';
  final date = DateTime.tryParse(time)?.toLocal();
  if (date == null) return time;
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  final year = date.year.toString().padLeft(4, '0');
  return date.year == currentYear ? '$month-$day' : '$year-$month-$day';
}

Color _commentsSecondaryColor(NoraThemeTokens tokens) =>
    Color.lerp(tokens.colors.textSecondary, tokens.colors.textPrimary, 0.3)!;

Color _commentsActionColor(NoraThemeTokens tokens) =>
    Color.lerp(tokens.colors.accent, tokens.colors.textPrimary, 0.4)!;

class _CommentsHeader extends StatelessWidget {
  const _CommentsHeader({
    required this.title,
    required this.total,
    required this.sort,
    required this.onSort,
  });

  final String title;
  final int? total;
  final CommentSort sort;
  final ValueChanged<CommentSort>? onSort;

  static const _inlineWidth = 272.0;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final secondary = tokens.colors.textSecondary;
    final onSort = this.onSort;

    Widget pillOption(CommentSort value, String label) {
      final selected = sort == value;
      return Semantics(
        button: true,
        selected: selected,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onSort == null || selected ? null : () => onSort(value),
          child: AnimatedContainer(
            duration: MotionDurations.resolve(
              context,
              MotionDurations.micro,
              reduced: Duration.zero,
            ),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space.md,
              vertical: tokens.space.xs + tokens.space.xxs,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? tokens.colors.accent.withValues(alpha: isDark ? 0.84 : 0.90)
                  : Colors.transparent,
              borderRadius: tokens.shape.rPill,
            ),
            child: Text(
              label,
              style: tokens.typo.caption.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected
                    ? tokens.colors.textOnAccent
                    : tokens.colors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: tokens.space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              namesRoute: true,
              child: Text(
                '歌曲评论',
                style: tokens.typo.heading.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ),
            if (total != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.colors.surface.withValues(
                    alpha: isDark ? 0.36 : 0.56,
                  ),
                  borderRadius: tokens.shape.rPill,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space.sm,
                    vertical: tokens.space.xxs,
                  ),
                  child: Text(
                    '$total',
                    semanticsLabel: '共 $total 条评论',
                    style: tokens.typo.numeric.copyWith(
                      fontSize: tokens.typo.caption.fontSize,
                      color: secondary,
                    ),
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: tokens.space.xxs),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokens.typo.caption.copyWith(
            color: tokens.colors.textTertiary,
          ),
        ),
      ],
    );
    final control = onSort == null
        ? null
        : DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.colors.surface.withValues(
                alpha: isDark ? 0.38 : 0.62,
              ),
              borderRadius: tokens.shape.rPill,
              border: Border.all(
                color: isDark
                    ? tokens.colors.hairline
                    : tokens.colors.surface.withValues(alpha: 0.72),
                width: 0.8,
              ),
            ),
            child: Padding(
              padding: EdgeInsets.all(tokens.space.xxs + 1),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  pillOption(CommentSort.hot, '热门'),
                  pillOption(CommentSort.newest, '最新'),
                ],
              ),
            ),
          );
    final fontSize = tokens.typo.heading.fontSize ?? tokens.heights.iconMd;
    final scale = MediaQuery.textScalerOf(context).scale(fontSize) / fontSize;
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.space.md),
      child: control == null
          ? labels
          : LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < _inlineWidth * scale) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      labels,
                      SizedBox(height: tokens.space.sm),
                      Align(alignment: Alignment.centerLeft, child: control),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: labels),
                    SizedBox(width: tokens.space.md),
                    control,
                  ],
                );
              },
            ),
    );
  }
}

class _CommentsPlaceholder extends StatelessWidget {
  const _CommentsPlaceholder({
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final secondary = _commentsSecondaryColor(tokens);
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.space.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: tokens.heights.iconLg, color: secondary),
            SizedBox(height: tokens.space.sm),
            Text(
              title,
              textAlign: TextAlign.center,
              style: tokens.typo.bodyStrong.copyWith(
                color: tokens.colors.textPrimary,
              ),
            ),
            if (subtitle != null) ...[
              SizedBox(height: tokens.space.xs),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: tokens.typo.caption.copyWith(color: secondary),
              ),
            ],
            if (actionLabel != null)
              CupertinoButton(
                minimumSize: Size.square(tokens.heights.touchTarget),
                padding: EdgeInsets.symmetric(horizontal: tokens.space.md),
                onPressed: onAction,
                child: Text(
                  actionLabel!,
                  style: tokens.typo.bodyStrong.copyWith(
                    color: _commentsActionColor(tokens),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/* ---------- 播放队列 ---------- */

/// 弹出播放队列弹层，内容复用 QueuePanel。
void showQueueSheet(BuildContext context) {
  showNoraSheet(
    context,
    heightFactor: 0.72,
    fullBleed: true,
    avoidKeyboard: false,
    child: const QueuePanel(centerCurrentTrackOnOpen: true),
  );
}

/// 播放队列内容,弹层与 /player/queue 页面共用,与原型队列弹层一致。
class QueuePanel extends ConsumerStatefulWidget {
  /// 创建播放队列面板。
  const QueuePanel({super.key, this.centerCurrentTrackOnOpen = false});

  /// 首次布局完成后将当前歌曲定位到列表中央。
  final bool centerCurrentTrackOnOpen;

  @override
  ConsumerState<QueuePanel> createState() => _QueuePanelState();
}

class _QueuePanelState extends ConsumerState<QueuePanel> {
  ScrollController? _scrollController;

  @override
  void initState() {
    super.initState();
    if (!widget.centerCurrentTrackOnOpen) return;

    final controller = ScrollController(keepScrollOffset: false);
    _scrollController = controller;
    final currentIndex = ref.read(playerProvider).currentIndex;
    if (currentIndex < 0) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.hasClients) return;
      final position = controller.position;
      if (!position.hasContentDimensions) return;

      final itemExtent = _QueueRow.extentOf(context);
      final viewportHeight = position.viewportDimension;
      final rawOffset =
          currentIndex * itemExtent - (viewportHeight - itemExtent) / 2;
      final targetOffset = rawOffset.clamp(0.0, position.maxScrollExtent);
      controller.jumpTo(targetOffset);
    });
  }

  @override
  void dispose() {
    _scrollController?.dispose();
    super.dispose();
  }

  /// 渲染队列列表、清空入口与保存为歌单按钮。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final state = ref.watch(playerProvider);
    final queue = state.queue;

    // 清空是破坏性操作，先弹确认框，确认后保留当前歌曲与进度。
    Future<void> clear() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => NoraGlassDialog(
          title: const Text('清空播放队列'),
          content: const Text('将移除其他歌曲,保留当前播放歌曲和进度。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('清空'),
            ),
          ],
        ),
      );
      if (ok == true) {
        ref.read(playerProvider.notifier).clearQueueKeepingCurrent();
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(
                  '播放队列 ',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                Text(
                  '(${queue.length})',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: tokens.colors.textPrimary,
                  ),
                ),
              ],
            ),
            NoraGlassPillButton(
              label: '清空',
              danger: true,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              onTap: clear,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.only(bottom: 4),
            itemExtent: _QueueRow.extentOf(context),
            itemCount: queue.length,
            itemBuilder: (_, index) {
              final track = queue[index];
              return _QueueRow(
                index: index,
                track: track,
                catalogTrack: state.catalogTracks[track.id],
                isCurrent: state.currentTrack?.id == track.id,
                playing: state.isPlaying,
                onTap: () {
                  ref.read(playerProvider.notifier).playQueuedTrack(track.id);
                  Navigator.of(context).maybePop();
                },
                onRemove: () =>
                    ref.read(playerProvider.notifier).removeFromQueue(track.id),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: NoraSecondaryButton(
            label: '保存为歌单',
            icon: Icons.playlist_add_rounded,
            fullWidth: true,
            onPressed: _showSavePlaylistSheet,
          ),
        ),
      ],
    );
  }

  /// 弹出新建歌单输入框，创建结果用 SnackBar 提示。
  void _showSavePlaylistSheet() {
    final controller = TextEditingController();
    showNoraSheet(
      context,
      title: '新建歌单',
      fullBleed: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: controller,
            autofocus: true,
            maxLength: 30,
            decoration: const InputDecoration(
              hintText: '歌单名称(必填)',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: NoraSecondaryButton(
                  label: '取消',
                  fullWidth: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: NoraPrimaryButton(
                  label: '创建歌单',
                  fullWidth: true,
                  onPressed: () {
                    final created = ref
                        .read(playerProvider.notifier)
                        .createPlaylist(controller.text);
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          created
                              ? '已保存为歌单「${controller.text.trim()}」'
                              : '歌单名称为空或已存在',
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 队列单行：当前播放行用音律条替换序号并高亮描边，行尾支持移除。
class _QueueRow extends ConsumerWidget {
  const _QueueRow({
    required this.index,
    required this.track,
    required this.catalogTrack,
    required this.isCurrent,
    required this.playing,
    required this.onTap,
    required this.onRemove,
  });

  static const _coverSize = 44.0;
  static const _padding = EdgeInsets.symmetric(horizontal: 8, vertical: 6);
  static const _margin = EdgeInsets.symmetric(vertical: 2);
  static const _titleStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );
  static const _artistStyle = TextStyle(fontSize: 11);
  static const _sourceStyle = TextStyle(fontSize: 10);
  static const _metadataGap = 2.0;
  static const _badgePadding = EdgeInsets.symmetric(horizontal: 6, vertical: 1);

  static double extentOf(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final lineHeight =
        DefaultTextStyle.of(context).style.height ??
        NoraTokens.of(context).typo.caption.height ??
        1.4;
    final titleHeight = (scaler.scale(_titleStyle.fontSize!) * lineHeight)
        .ceilToDouble();
    final artistHeight = (scaler.scale(_artistStyle.fontSize!) * lineHeight)
        .ceilToDouble();
    final sourceHeight =
        (scaler.scale(_sourceStyle.fontSize!) * lineHeight).ceilToDouble() +
        _badgePadding.vertical;
    final textHeight =
        titleHeight + _metadataGap + math.max(artistHeight, sourceHeight);
    return math.max(_coverSize, textHeight) +
        _padding.vertical +
        _margin.vertical;
  }

  final int index;
  final PlaybackQueueItem track;
  final Track? catalogTrack;
  final bool isCurrent;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  /// 组合序号/音律条、封面、曲名艺人与来源角标。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rowContent = Row(
      children: [
        SizedBox(
          width: 18,
          child: isCurrent
              ? Center(
                  child: SpectrumBars(
                    playing: playing,
                    color: tokens.colors.accent,
                  ),
                )
              : Text(
                  '${index + 1}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: tokens.colors.textSecondary,
                  ),
                ),
        ),
        const SizedBox(width: 10),
        CoverImage(
          semanticLabel: '${track.title} 封面',
          size: _coverSize,
          image: catalogTrackCover(ref, catalogTrack),
          gradientColors: track.coverGradient,
          title: track.title,
          borderRadius: BorderRadius.circular(10),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _titleStyle.copyWith(color: tokens.colors.textPrimary),
              ),
              const SizedBox(height: _metadataGap),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _artistStyle.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    padding: _badgePadding,
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : Colors.white.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(tokens.shape.sm),
                    ),
                    child: Text(
                      SourceChip.nameOf(track.source),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _sourceStyle.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onRemove,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(
              Icons.close,
              size: 16,
              color: tokens.colors.textSecondary,
            ),
          ),
        ),
      ],
    );

    if (isCurrent) {
      return GlassCard(
        intensity: GlassIntensity.light,
        enableBlur: false,
        margin: _margin,
        padding: _padding,
        borderRadius: BorderRadius.circular(tokens.shape.md),
        onTap: onTap,
        child: rowContent,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(padding: _padding + _margin, child: rowContent),
    );
  }
}
