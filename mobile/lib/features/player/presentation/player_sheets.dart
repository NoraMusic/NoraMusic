import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/spectrum_bars.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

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
  return showNoraSheet<void>(
    context,
    heightFactor: 0.72,
    fullBleed: true,
    animationStyle: animationStyle,
    replaces: replaces,
    child: PlayerCommentsContent(track: track),
  );
}

/// 可嵌入播放选项弹层的原有评论内容。
class PlayerCommentsContent extends ConsumerWidget {
  const PlayerCommentsContent({super.key, required this.track});

  final PlaybackQueueItem track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playerProvider);
    return _CommentsBody(
      key: ValueKey(state.currentTrack?.id ?? track.id),
      track: state.currentTrack ?? track,
      comments: state.comments,
      remote: state.catalogTrack != null,
      loading: state.commentsLoading,
      error: state.commentsError,
      sort: state.commentsSort,
      onSort: (sort) =>
          ref.read(playerProvider.notifier).loadComments(sort: sort),
      onRetry: () =>
          ref.read(playerProvider.notifier).loadComments(forceRefresh: true),
    );
  }
}

/// 评论弹层主体：远程歌曲走服务端排序与刷新，本地歌曲仅做展示。
class _CommentsBody extends StatefulWidget {
  const _CommentsBody({
    super.key,
    required this.track,
    this.comments,
    this.remote = false,
    this.loading = false,
    this.error,
    required this.sort,
    required this.onSort,
    required this.onRetry,
  });

  final PlaybackQueueItem track;
  final CommentsDocument? comments;
  final bool remote;
  final bool loading;
  final String? error;
  final CommentSort sort;
  final ValueChanged<CommentSort> onSort;
  final VoidCallback onRetry;

  /// 创建评论正文状态。
  @override
  State<_CommentsBody> createState() => _CommentsBodyState();
}

/// 评论正文状态：点赞与回复展开只是弹层内的临时交互态，不落库。
class _CommentsBodyState extends State<_CommentsBody> {
  String _tab = 'hot';
  final _liked = <String>{};
  final _repliesOpen = <String>{};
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

  /// 按 加载/错误/空态/列表 四态渲染评论内容。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    // 播放器开始请求时会清空结果；同歌曲、同排序的刷新期间保留已显示的内容。
    final comments =
        widget.comments ??
        (widget.loading && _lastComments?.sort == widget.sort
            ? _lastComments
            : null);
    final list = comments?.items ?? const <CommentItem>[];
    final hasMoreInNewest =
        widget.sort == CommentSort.hot && (comments?.total ?? 0) > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Semantics(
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
        ),
        Padding(
          padding: const EdgeInsets.only(left: 2, right: 2, bottom: 14),
          child: Text(
            widget.track.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.typo.caption.copyWith(
              color: tokens.colors.textSecondary,
            ),
          ),
        ),
        if (widget.remote)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                _tabChip('热门', 'hot'),
                const SizedBox(width: 10),
                _tabChip('最新', 'new'),
                const Spacer(),
                if (comments != null) ...[
                  Text(
                    '共 ${comments.total} 条',
                    style: tokens.typo.label.copyWith(
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                NoraGlassIconButton(
                  tooltip: '刷新评论',
                  icon: Icons.refresh_rounded,
                  size: 36,
                  iconSize: 18,
                  onTap: widget.loading ? null : widget.onRetry,
                ),
              ],
            ),
          ),
        Expanded(
          child: NoraSkeletonTransition(
            loading: widget.loading && list.isEmpty,
            skeleton: SingleChildScrollView(
              child: SettingsListSkeleton(
                padding: EdgeInsets.zero,
                leadingSize: tokens.space.xl * 2,
                circle: true,
                trailing: false,
                widthFactors: const [0.36, 0.28, 0.9, 0.62],
                label: '加载歌曲评论',
              ),
            ),
            child: widget.error != null
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 34,
                            color: tokens.colors.textTertiary,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            widget.error!,
                            textAlign: TextAlign.center,
                            style: tokens.typo.caption.copyWith(
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: widget.onRetry,
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('重试'),
                          ),
                        ],
                      ),
                    ),
                  )
                : !widget.remote
                ? const _CommentsEmptyPlaceholder(
                    icon: Icons.music_note_outlined,
                    title: '本地歌曲暂无评论',
                    subtitle: '在线音源播放的歌曲可查看评论',
                  )
                : list.isEmpty
                ? hasMoreInNewest
                      ? _CommentsEmptyPlaceholder(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: '暂无热门评论',
                          subtitle: '该歌曲共有 ${comments!.total} 条评论',
                          actionLabel: '查看最新评论',
                          onAction: () => widget.onSort(CommentSort.newest),
                        )
                      : const _CommentsEmptyPlaceholder(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: '暂无评论',
                          subtitle: '这首歌还没有收到评论',
                        )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: list.length,
                    itemBuilder: (context, i) =>
                        _commentRow(list[i], i, i == list.length - 1),
                  ),
          ),
        ),
      ],
    );
  }

  /// 排序切换胶囊；远程歌曲触发服务端重新拉取，本地只切换标签。
  Widget _tabChip(String label, String tab) {
    final active = widget.remote
        ? widget.sort == (tab == 'hot' ? CommentSort.hot : CommentSort.newest)
        : _tab == tab;
    return NoraGlassPillButton(
      label: label,
      selected: active,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 7),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      onTap: () {
        if (active) return;
        if (widget.remote) {
          widget.onSort(tab == 'hot' ? CommentSort.hot : CommentSort.newest);
        } else {
          setState(() => _tab = tab);
        }
      },
    );
  }

  /// 单条评论行：渐变首字母头像、点赞开关与可折叠的回复区。
  Widget _commentRow(CommentItem cmt, int i, bool last) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final commentId = cmt.id;
    final liked = _liked.contains(commentId);
    final col = i.isEven
        ? const [Color(0xFF3B82F6), Color(0xFF22D3EE)]
        : const [Color(0xFFF59E0B), Color(0xFFEF4444)];
    final showReplies = _repliesOpen.contains(commentId);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: tokens.colors.hairline)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: col,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              cmt.userName.characters.first,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 12),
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
                            cmt.userName,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: tokens.colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            cmt.time,
                            style: TextStyle(
                              fontSize: 11,
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() {
                        liked
                            ? _liked.remove(commentId)
                            : _liked.add(commentId);
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          '${cmt.likes + (liked ? 1 : 0)} 赞',
                          style: TextStyle(
                            fontSize: 12,
                            color: liked
                                ? tokens.colors.favorite
                                : tokens.colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  cmt.text,
                  style: TextStyle(
                    fontSize: 13,
                    color: tokens.colors.textPrimary,
                    height: 1.6,
                  ),
                ),
                if (cmt.replies.isNotEmpty) ...[
                  GestureDetector(
                    onTap: () => setState(() {
                      showReplies
                          ? _repliesOpen.remove(commentId)
                          : _repliesOpen.add(commentId);
                    }),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        showReplies
                            ? '收起回复（${cmt.replies.length}）'
                            : '查看回复（${cmt.replies.length}）',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.accent,
                        ),
                      ),
                    ),
                  ),
                  if (showReplies)
                    GlassCard(
                      intensity: GlassIntensity.light,
                      enableBlur: false,
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      borderRadius: BorderRadius.circular(tokens.shape.sm),
                      child: SizedBox(
                        width: double.infinity,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var r = 0; r < cmt.replies.length; r++)
                              Padding(
                                padding: EdgeInsets.only(top: r > 0 ? 8 : 0),
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '${cmt.replies[r].userName}:',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: tokens.colors.accent,
                                          height: 1.65,
                                        ),
                                      ),
                                      TextSpan(
                                        text: cmt.replies[r].text,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: tokens.colors.textPrimary,
                                          height: 1.65,
                                        ),
                                      ),
                                      TextSpan(
                                        text: ' ${cmt.replies[r].time}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: tokens.colors.textSecondary,
                                          height: 1.65,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 评论空态占位：居中柔和图标 + 主副文案 + 可选快捷切换按钮。
class _CommentsEmptyPlaceholder extends StatelessWidget {
  const _CommentsEmptyPlaceholder({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.colors.textPrimary.withValues(
                  alpha: isDark ? 0.08 : 0.05,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 22, color: tokens.colors.textTertiary),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: tokens.typo.bodyStrong.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: tokens.typo.label.copyWith(
                color: tokens.colors.textTertiary,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              NoraGlassPillButton(
                label: actionLabel!,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 7,
                ),
                textStyle: tokens.typo.caption.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                onTap: onAction,
              ),
            ],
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
