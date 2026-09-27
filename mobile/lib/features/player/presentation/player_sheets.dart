import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/spectrum_bars.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

/* ---------- 歌曲评论 ---------- */

void showCommentsSheet(BuildContext context, MockTrack track) {
  showNoraSheet(
    context,
    child: Consumer(
      builder: (context, ref, _) {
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
          onRetry: () => ref
              .read(playerProvider.notifier)
              .loadComments(forceRefresh: true),
        );
      },
    ),
  );
}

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

  final MockTrack track;
  final CommentsDocument? comments;
  final bool remote;
  final bool loading;
  final String? error;
  final CommentSort sort;
  final ValueChanged<CommentSort> onSort;
  final VoidCallback onRetry;

  @override
  State<_CommentsBody> createState() => _CommentsBodyState();
}

class _CommentsBodyState extends State<_CommentsBody> {
  String _tab = 'hot';
  final _liked = <String>{};
  final _repliesOpen = <String>{};

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final list = widget.remote
        ? [
            for (final item in widget.comments?.items ?? const <CommentItem>[])
              MockComment(
                user: item.userName,
                time: item.time,
                likes: item.likes,
                text: item.text,
                replies: [
                  for (final reply in item.replies)
                    MockCommentReply(reply.userName, reply.text, reply.time),
                ],
              ),
          ]
        : List<MockComment>.of(MockDiscoverData.comments);
    if (!widget.remote && _tab == 'hot') {
      list.sort((a, b) => b.likes.compareTo(a.likes));
    } else if (!widget.remote) {
      final rev = list.reversed.toList();
      list
        ..clear()
        ..addAll(rev);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            '歌曲评论',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: ext.textPrimary,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 2, right: 2, bottom: 14),
          child: Text(
            widget.track.title,
            style: TextStyle(fontSize: 13, color: ext.textSecondary),
          ),
        ),
        if (widget.remote)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              children: [
                _tabChip('热门', 'hot'),
                const SizedBox(width: 10),
                _tabChip('最新', 'new'),
                const Spacer(),
                if (widget.comments != null)
                  Text(
                    '共 ${widget.comments!.total} 条',
                    style: TextStyle(fontSize: 12, color: ext.textSecondary),
                  ),
                IconButton(
                  tooltip: '刷新评论',
                  onPressed: widget.loading ? null : widget.onRetry,
                  icon: const Icon(Icons.refresh, size: 18),
                ),
              ],
            ),
          ),
        if (widget.loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 56),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (widget.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 56),
            child: Center(
              child: Column(
                children: [
                  Text(
                    widget.error!,
                    style: TextStyle(color: ext.textSecondary),
                  ),
                  TextButton.icon(
                    onPressed: widget.onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('重试'),
                  ),
                ],
              ),
            ),
          ),
        if (widget.remote && !widget.loading && widget.error == null)
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 56),
              child: Center(
                child: Text('暂无评论', style: TextStyle(color: ext.textSecondary)),
              ),
            )
          else ...[
            for (var i = 0; i < list.length; i++)
              _commentRow(list[i], i, i == list.length - 1),
          ],
        if (!widget.remote) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    _tabChip('热门', 'hot'),
                    const SizedBox(width: 10),
                    _tabChip('最新', 'new'),
                  ],
                ),
                Text(
                  '${list.length} 条',
                  style: TextStyle(fontSize: 12, color: ext.textSecondary),
                ),
              ],
            ),
          ),
          for (var i = 0; i < list.length; i++)
            _commentRow(list[i], i, i == list.length - 1),
        ],
      ],
    );
  }

  Widget _tabChip(String label, String tab) {
    final ext = NoraThemeExtension.of(context);
    final active = widget.remote
        ? widget.sort == (tab == 'hot' ? CommentSort.hot : CommentSort.newest)
        : _tab == tab;
    return GestureDetector(
      onTap: () {
        if (active) return;
        if (widget.remote) {
          widget.onSort(tab == 'hot' ? CommentSort.hot : CommentSort.newest);
        } else {
          setState(() => _tab = tab);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 7),
        decoration: BoxDecoration(
          color: active ? ext.accentSecondary.withValues(alpha: 0.14) : null,
          borderRadius: NoraRadii.full,
          border: Border.all(color: active ? Colors.transparent : ext.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? ext.accentSecondary : ext.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _commentRow(MockComment cmt, int i, bool last) {
    final ext = NoraThemeExtension.of(context);
    final commentId = widget.remote ? widget.comments!.items[i].id : cmt.user;
    final liked = !widget.remote && _liked.contains(commentId);
    final col =
        MockDiscoverData.commentAvatarGradients[i %
            MockDiscoverData.commentAvatarGradients.length];
    final showReplies = _repliesOpen.contains(commentId);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: ext.border)),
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
              cmt.user.characters.first,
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
                            cmt.user,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ext.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            cmt.time,
                            style: TextStyle(
                              fontSize: 11,
                              color: ext.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: widget.remote
                          ? null
                          : () => setState(() {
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
                                ? NoraColors.favPink
                                : ext.textSecondary,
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
                    color: ext.textPrimary,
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
                          color: ext.accent,
                        ),
                      ),
                    ),
                  ),
                  if (showReplies)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: ext.surfaceVariant,
                        borderRadius: NoraRadii.small,
                      ),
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
                                      text: '${cmt.replies[r].user}:',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: ext.accent,
                                        height: 1.65,
                                      ),
                                    ),
                                    TextSpan(
                                      text: cmt.replies[r].text,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: ext.textPrimary,
                                        height: 1.65,
                                      ),
                                    ),
                                    TextSpan(
                                      text: ' ${cmt.replies[r].time}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: ext.textSecondary,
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
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* ---------- 分享 ---------- */

void showShareMenuSheet(BuildContext context, MockTrack track) {
  showNoraSheet(
    context,
    title: '分享',
    child: Builder(
      builder: (sheetContext) {
        final tiles = <(IconData, String, bool, VoidCallback)>[
          (
            Icons.link,
            '分享链接',
            true,
            () {
              Clipboard.setData(
                ClipboardData(
                  text: 'https://music.noramusic.top/share/${track.id}',
                ),
              );
              Navigator.of(sheetContext).pop();
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('分享链接已复制(演示)')));
            },
          ),
          (
            Icons.image_outlined,
            '生成海报',
            false,
            () {
              Navigator.of(sheetContext).pop();
              context.push('/share/create');
            },
          ),
          (
            Icons.copy_outlined,
            '复制歌名',
            false,
            () {
              Clipboard.setData(
                ClipboardData(text: '${track.title} - ${track.artist}'),
              );
              Navigator.of(sheetContext).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('已复制:${track.title} - ${track.artist}')),
              );
            },
          ),
          (
            Icons.open_in_new,
            '跳转原平台',
            false,
            () {
              Navigator.of(sheetContext).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '即将跳转「${MockDiscoverData.sourceName(track.source)}」原平台(演示)',
                  ),
                ),
              );
            },
          ),
        ];
        return Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Row(
            children: [
              for (final t in tiles)
                Expanded(
                  child: GestureDetector(
                    onTap: t.$4,
                    child: Column(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: NoraThemeExtension.of(context)
                                    .surfaceVariant,
                                borderRadius: NoraRadii.medium,
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                t.$1,
                                size: 21,
                                color: NoraThemeExtension.of(context)
                                    .textPrimary,
                              ),
                            ),
                            if (t.$3)
                              const Positioned(
                                top: -6,
                                right: -8,
                                child: NoraBadge(
                                  '开发中',
                                  kind: NoraBadgeKind.dev,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          t.$2,
                          style: TextStyle(
                            fontSize: 11,
                            color: NoraThemeExtension.of(context).textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}

/* ---------- 播放队列 ---------- */

void showQueueSheet(BuildContext context) {
  showNoraSheet(context, heightFactor: 0.72, child: const QueuePanel());
}

/// 播放队列内容,弹层与 /player/queue 页面共用,与原型队列弹层一致。
class QueuePanel extends ConsumerWidget {
  const QueuePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final state = ref.watch(playerProvider);
    final queue = state.queue;

    Future<void> clear() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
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
                    color: ext.textPrimary,
                  ),
                ),
                Text(
                  '(${queue.length})',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: ext.textPrimary,
                  ),
                ),
              ],
            ),
            GestureDetector(
              onTap: clear,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: ext.surfaceVariant,
                  borderRadius: NoraRadii.full,
                ),
                child: Text(
                  '清空',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ext.error,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 4),
            children: [
              for (var i = 0; i < queue.length; i++)
                _QueueRow(
                  index: i,
                  track: queue[i],
                  cover: state.catalogTracks[queue[i].id]?.coverUrl,
                  isCurrent: state.currentTrack?.id == queue[i].id,
                  playing: state.isPlaying,
                  onTap: () {
                    ref
                        .read(playerProvider.notifier)
                        .playQueuedTrack(queue[i].id);
                    Navigator.of(context).maybePop();
                  },
                  onRemove: () => ref
                      .read(playerProvider.notifier)
                      .removeFromQueue(queue[i].id),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: GestureDetector(
            onTap: () => _showSavePlaylistSheet(context, ref),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: ext.surface,
                borderRadius: NoraRadii.full,
                border: Border.all(color: ext.border),
                boxShadow:
                    Theme.of(context).brightness == Brightness.dark
                    ? null
                    : NoraColors.cardShadow,
              ),
              alignment: Alignment.center,
              child: Text(
                '保存为歌单',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ext.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showSavePlaylistSheet(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showNoraSheet(
      context,
      title: '新建歌单',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: controller,
            maxLength: 30,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '歌单名称(必填)',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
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
                  child: const Text('创建歌单'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.index,
    required this.track,
    required this.isCurrent,
    required this.playing,
    required this.onTap,
    required this.onRemove,
    this.cover,
  });

  final int index;
  final MockTrack track;
  final bool isCurrent;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final Uri? cover;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: isCurrent ? ext.surface : null,
          borderRadius: NoraRadii.medium,
          border: isCurrent ? Border.all(color: ext.border) : null,
          boxShadow: isCurrent && !isDark ? NoraColors.cardShadow : null,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              child: isCurrent
                  ? Center(
                      child: SpectrumBars(playing: playing, color: ext.accent),
                    )
                  : Text(
                      '${index + 1}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: ext.textSecondary),
                    ),
            ),
            const SizedBox(width: 10),
            CoverImage(
              semanticLabel: '${track.title} 封面',
              size: 44,
              image: cover == null ? null : NetworkImage(cover.toString()),
              gradientColors: track.coverGradient,
              title: track.title,
              borderRadius: BorderRadius.circular(10),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: ext.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: ext.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: ext.surfaceVariant,
                          borderRadius: NoraRadii.small,
                        ),
                        child: Text(
                          SourceChip.nameOf(track.source),
                          style: TextStyle(
                            fontSize: 10,
                            color: ext.textSecondary,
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
                child: Icon(Icons.close, size: 16, color: ext.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
