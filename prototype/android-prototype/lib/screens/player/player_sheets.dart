import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/dialog.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';
import '../discover/discover_sheets.dart';
import '../sheets/song_ops.dart';

const _playOrderIcon = '<path d="M4 6h16M4 12h16M4 18h10"/>';
const _favIcon =
    '<path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/>';
const _downloadIcon = '<path d="M12 3v12M6 11l6 6 6-6M4 21h16"/>';
const _commentIcon =
    '<path d="M21 11.5a8.38 8.38 0 0 1-.9 3.8 8.5 8.5 0 0 1-7.6 4.7 8.38 8.38 0 0 1-3.8-.9L3 21l1.9-5.7a8.38 8.38 0 0 1-.9-3.8 8.5 8.5 0 0 1 4.7-7.6 8.38 8.38 0 0 1 3.8-.9h.5a8.48 8.48 0 0 1 8 8v.5z"/>';
const _driveIcon =
    '<path d="M5 16l1.5-5.5A2 2 0 0 1 8.4 9h7.2a2 2 0 0 1 1.9 1.5L19 16M5 16h14M5 16v3M19 16v3M7.5 13h.01M16.5 13h.01"/>';
const _castIcon =
    '<rect x="2" y="4" width="20" height="13" rx="2"/><path d="M8 21h8M12 17v4"/>';
const _infoIcon =
    '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 7.5h.01"/>';
const _linkIcon =
    '<path d="M10 14a5 5 0 0 0 7.1 0l3-3a5 5 0 0 0-7.1-7.1l-1.5 1.5M14 10a5 5 0 0 0-7.1 0l-3 3a5 5 0 0 0 7.1 7.1l1.5-1.5"/>';
const _posterIcon =
    '<rect x="3" y="3" width="18" height="18" rx="3"/><circle cx="9" cy="9" r="2"/><path d="M21 15l-4.5-4.5L7 20"/>';
const _copyIcon =
    '<rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/>';
const _jumpIcon =
    '<path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><path d="M15 3h6v6M10 14L21 3"/>';
const _closeIcon = '<path d="M6 6l12 12M18 6L6 18"/>';

void _close(BuildContext ctx) => Navigator.of(ctx).pop();

void _afterClose(BuildContext sheetCtx, VoidCallback fn) {
  _close(sheetCtx);
  WidgetsBinding.instance.addPostFrameCallback((_) => fn());
}

Song _cur() => appState.currentSong ?? SONGS.first;

Widget _srcTag(String source) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
  decoration: BoxDecoration(
    color: C.surface2,
    borderRadius: BorderRadius.circular(6),
  ),
  child: Text(SRC_NAMES[source] ?? source, style: ts(10, color: C.text2)),
);

Widget _chip(String label, bool active, VoidCallback onTap) {
  return Pressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        gradient: active ? C.accentGrad : null,
        color: active ? null : C.surface2,
        borderRadius: BorderRadius.circular(999),
        boxShadow: active
            ? [
                BoxShadow(
                  color: C.accent.withValues(alpha: 0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Text(
        label,
        style: ts(
          13,
          w: FontWeight.w600,
          color: active ? Colors.white : C.text2,
        ),
      ),
    ),
  );
}

void sheetQueue(BuildContext context) {
  showAppSheet(context, maxHeightFrac: 0.8, child: const _QueueBody());
}

class _QueueBody extends StatefulWidget {
  const _QueueBody();

  @override
  State<_QueueBody> createState() => _QueueBodyState();
}

class _QueueBodyState extends State<_QueueBody> {
  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    appState.removeListener(_onState);
    super.dispose();
  }

  void _remove(String id) {
    appState.removeFromQueue(id);
    toast('已从队列移除');
  }

  Future<void> _clear() async {
    final ok = await showAppDialog(
      context,
      title: '清空播放队列',
      message: '将移除其他歌曲,保留当前播放歌曲和进度。',
      danger: true,
    );
    if (ok == true) {
      if (!mounted) return;
      appState.clearQueueKeepingCurrent();
      toast('已清空其他歌曲');
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = List<String>.of(appState.queue);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text('播放队列 ', style: ts(16, w: FontWeight.w700)),
                Text('(${q.length})', style: numTs(16, w: FontWeight.w700)),
              ],
            ),
            Pressable(
              onTap: _clear,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: C.surface2,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('清空', style: ts(12, color: C.danger)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < q.length; i++) _row(q[i], i),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: SizedBox(
            width: double.infinity,
            child: AppButton(
              '保存为歌单',
              ghost: true,
              onTap: () {
                final ids = List<String>.of(appState.queue);
                _close(context);
                sheetPlCreate(context, songIds: ids);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(String id, int i) {
    final s = findSong(id);
    if (s == null) return const SizedBox.shrink();
    final cur = appState.currentSong?.id == id;
    return Pressable(
      onTap: () {
        appState.playQueuedSong(id);
        _close(context);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        decoration: BoxDecoration(
          color: cur ? C.surface2 : null,
          borderRadius: BorderRadius.circular(kRadiusS),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              child: cur
                  ? Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SpectrumBars(
                          playing: appState.playing,
                          color: C.accent,
                          height: 14,
                        ),
                      ),
                    )
                  : Text(
                      '${i + 1}',
                      textAlign: TextAlign.center,
                      style: numTs(12, color: C.text2),
                    ),
            ),
            const SizedBox(width: 12),
            CoverArt(song: s, size: 44, fontSize: 17),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(15, w: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          s.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(12, color: C.text2),
                        ),
                      ),
                      const SizedBox(width: 4),
                      _srcTag(s.source),
                    ],
                  ),
                ],
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _remove(id),
              child: Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                child: AppSvg(_closeIcon, size: 14, color: C.text2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _cmtColors = [
  ['#3B82F6', '#22D3EE'],
  ['#F59E0B', '#EF4444'],
  ['#0EA5E9', '#34D399'],
  ['#F472B6', '#EF4444'],
  ['#64748B', '#334155'],
  ['#1D4ED8', '#38BDF8'],
  ['#0F766E', '#22D3EE'],
  ['#92400E', '#F59E0B'],
];

final Set<String> _cmtLiked = {};

void sheetComments(BuildContext context) {
  showAppSheet(context, maxHeightFrac: 0.8, child: const _CommentsBody());
}

class _CommentsBody extends StatefulWidget {
  const _CommentsBody();

  @override
  State<_CommentsBody> createState() => _CommentsBodyState();
}

class _CommentsBodyState extends State<_CommentsBody> {
  String _tab = 'hot';
  bool _repliesOpen = false;

  @override
  Widget build(BuildContext context) {
    final s = _cur();
    final list = List<Comment>.of(COMMENTS);
    if (_tab == 'hot') {
      list.sort((a, b) => b.likes.compareTo(a.likes));
    } else {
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
          child: Text('歌曲评论', style: ts(17, w: FontWeight.w700)),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 2, right: 2, bottom: 14),
          child: Text(s.title, style: ts(13, color: C.text2)),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  _cmtTab('热门', 'hot'),
                  const SizedBox(width: 10),
                  _cmtTab('最新', 'new'),
                ],
              ),
              Text('${list.length} 条', style: numTs(12, color: C.text2)),
            ],
          ),
        ),
        for (var i = 0; i < list.length; i++)
          _commentRow(list[i], i, i == list.length - 1),
      ],
    );
  }

  Widget _cmtTab(String label, String tab) {
    final active = _tab == tab;
    return Pressable(
      onTap: () => setState(() {
        _tab = tab;
        _repliesOpen = false;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 7),
        decoration: BoxDecoration(
          color: active ? C.accent2.withValues(alpha: 0.14) : null,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? Colors.transparent : C.surfaceBorder,
          ),
        ),
        child: Text(
          label,
          style: ts(
            13,
            w: FontWeight.w600,
            color: active ? C.accent2 : C.text2,
          ),
        ),
      ),
    );
  }

  Widget _commentRow(Comment cmt, int i, bool last) {
    final liked = _cmtLiked.contains(cmt.user);
    final col = _cmtColors[i % _cmtColors.length];
    final showReplies = _repliesOpen;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: C.surfaceBorder)),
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
                colors: [hexColor(col[0]), hexColor(col[1])],
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              cmt.user.characters.first,
              style: ts(14, w: FontWeight.w700, color: Colors.white),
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
                          Text(cmt.user, style: ts(13, w: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Text(cmt.time, style: ts(11, color: C.text2)),
                        ],
                      ),
                    ),
                    Pressable(
                      onTap: () => setState(() {
                        liked
                            ? _cmtLiked.remove(cmt.user)
                            : _cmtLiked.add(cmt.user);
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          '${cmt.likes + (liked ? 1 : 0)} 赞',
                          style: numTs(
                            12,
                            color: liked ? AppColors.favPink : C.text2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(cmt.text, style: ts(13, height: 1.6)),
                if (cmt.replies.isNotEmpty) ...[
                  Pressable(
                    onTap: () => setState(() => _repliesOpen = !_repliesOpen),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        showReplies
                            ? '收起回复（${cmt.replies.length}）'
                            : '查看回复（${cmt.replies.length}）',
                        style: ts(13, w: FontWeight.w600, color: C.accent),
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
                        color: C.surface2,
                        borderRadius: BorderRadius.circular(kRadiusS),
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
                                      style: ts(
                                        12,
                                        w: FontWeight.w600,
                                        color: C.accent,
                                        height: 1.65,
                                      ),
                                    ),
                                    TextSpan(
                                      text: cmt.replies[r].text,
                                      style: ts(12, height: 1.65),
                                    ),
                                    TextSpan(
                                      text: ' ${cmt.replies[r].time}',
                                      style: ts(
                                        11,
                                        color: C.text2,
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

void sheetPlayerMore(BuildContext context) {
  showAppSheet(context, title: '播放选项', child: const _PlayerMoreBody());
}

class _PlayerMoreBody extends StatefulWidget {
  const _PlayerMoreBody();

  @override
  State<_PlayerMoreBody> createState() => _PlayerMoreBodyState();
}

class _PlayerMoreBodyState extends State<_PlayerMoreBody> {
  int _sleep = 0; // 分钟;0 = 关闭

  @override
  Widget build(BuildContext context) {
    const sleepOpts = [0, 15, 30, 45, 60];
    const sleepLabels = ['关闭', '15 分钟', '30 分钟', '45 分钟', '60 分钟'];
    final customActive = _sleep > 0 && !sleepOpts.contains(_sleep);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, right: 2, bottom: 10),
          child: Text(
            '睡眠定时',
            style: ts(13, w: FontWeight.w700, color: C.text2),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < sleepOpts.length; i++)
              _chip(sleepLabels[i], _sleep == sleepOpts[i], () {
                setState(() => _sleep = sleepOpts[i]);
                toast(_sleep > 0 ? '将于 $_sleep 分钟后停止播放(演示)' : '已关闭睡眠定时');
              }),
            _chip(
              customActive ? '自定义 $_sleep 分钟' : '自定义',
              customActive,
              _pickCustomSleep,
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 16, 2, 10),
          child: Text(
            '倍速播放',
            style: ts(13, w: FontWeight.w700, color: C.text2),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < RATE_OPTIONS.length; i++)
              _chip(
                _rateLabel(RATE_OPTIONS[i]),
                appState.rate == RATE_OPTIONS[i],
                () {
                  appState.setRate(RATE_OPTIONS[i]);
                  setState(() {});
                  toast('倍速播放:${_rateLabel(RATE_OPTIONS[i])}');
                },
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Container(height: 1, color: C.surfaceBorder),
        ),
        SheetItem(
          icon: AppSvg(_driveIcon, size: 18, color: C.text),
          label: '驾驶模式',
          onTap: () => _afterClose(context, () => go('drive-mode')),
        ),
        SheetItem(
          icon: AppSvg(_castIcon, size: 18, color: C.text),
          label: '投屏播放',
          onTap: () => _afterClose(context, () => go('cast')),
        ),
        SheetItem(
          icon: AppSvg(_favIcon, size: 18, color: C.text),
          label: '加入歌单',
          onTap: () {
            appState.actionSong = _cur();
            _close(context);
            sheetPlPick(context);
          },
        ),
        SheetItem(
          icon: AppSvg(_infoIcon, size: 18, color: C.text),
          label: '歌曲信息',
          onTap: () => _afterClose(context, () => go('song-info')),
        ),
      ],
    );
  }

  // 自定义睡眠定时:输入分钟数
  void _pickCustomSleep() {
    final ctl = TextEditingController();
    showAppSheet(
      context,
      title: '自定义定时',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(kRadiusM),
              border: Border.all(color: C.surfaceBorder),
            ),
            child: TextField(
              controller: ctl,
              autofocus: true,
              keyboardType: TextInputType.number,
              style: ts(14),
              cursorColor: C.accent,
              decoration: InputDecoration(
                hintText: '输入分钟数(1-480)',
                hintStyle: ts(14, color: C.text2),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 14),
          AppButton(
            '确定',
            onTap: () {
              final v = int.tryParse(ctl.text.trim()) ?? 0;
              if (v < 1 || v > 480) {
                toast('请输入 1-480 之间的分钟数');
                return;
              }
              setState(() => _sleep = v);
              Navigator.of(context).pop();
              toast('将于 $v 分钟后停止播放(演示)');
            },
          ),
        ],
      ),
    );
  }

  String _rateLabel(double r) => r == 2.0 ? '2.0x' : '${r}x';
}

void sheetSongActions(BuildContext context) {
  showAppSheet(
    context,
    title: '歌曲操作',
    maxHeightFrac: 0.6,
    child: const _SongActionsBody(),
  );
}

class _SongActionsBody extends StatefulWidget {
  const _SongActionsBody();

  @override
  State<_SongActionsBody> createState() => _SongActionsBodyState();
}

class _SongActionsBodyState extends State<_SongActionsBody> {
  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    appState.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _cur();
    final fav = appState.isFav(s.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetItem(
          icon: AppSvg(_playOrderIcon, size: 18, color: C.text),
          label: '下一首播放',
          onTap: () {
            final added = appState.playNext(s);
            _close(context);
            toast(added ? '已加入下一首播放' : '当前正在播放这首歌');
          },
        ),
        SheetItem(
          icon: AppSvg(_favIcon, size: 18, color: C.text),
          label: fav ? '取消收藏' : '收藏',
          onTap: () {
            appState.toggleFav(s.id);
            _close(context);
            toast(fav ? '已取消收藏' : '已收藏');
          },
        ),
        SheetItem(
          icon: AppSvg(_downloadIcon, size: 18, color: C.text),
          label: '下载',
          onTap: () {
            appState.actionSong = s;
            _close(context);
            sheetDlQuality(context);
          },
        ),
        SheetItem(
          icon: AppSvg(_commentIcon, size: 18, color: C.text),
          label: '评论',
          onTap: () => _afterClose(context, () => sheetComments(context)),
        ),
      ],
    );
  }
}

void sheetShareMenu(BuildContext context) {
  showAppSheet(
    context,
    title: '分享',
    child: Builder(
      builder: (sheetCtx) {
        final s = _cur();
        final tiles = <(Widget, String, VoidCallback, bool)>[
          (
            AppSvg(_linkIcon, size: 21, color: C.text),
            '分享链接',
            () {
              _close(sheetCtx);
              toast('分享链接已复制(演示)');
            },
            true,
          ),
          (
            AppSvg(_posterIcon, size: 21, color: C.text),
            '生成海报',
            () => _afterClose(sheetCtx, () => go('share-poster')),
            false,
          ),
          (
            AppSvg(_copyIcon, size: 21, color: C.text),
            '复制歌名',
            () {
              _close(sheetCtx);
              toast('已复制:${s.title} - ${s.artist}');
            },
            false,
          ),
          (
            AppSvg(_jumpIcon, size: 21, color: C.text),
            '跳转原平台',
            () {
              _close(sheetCtx);
              toast('即将跳转「${SRC_NAMES[s.source] ?? s.source}」原平台(演示)');
            },
            false,
          ),
        ];
        return Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Row(
            children: [
              for (final t in tiles)
                Expanded(
                  child: Pressable(
                    onTap: t.$3,
                    child: Column(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: C.surface2,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              alignment: Alignment.center,
                              child: IconTheme(
                                data: IconThemeData(color: C.text),
                                child: t.$1,
                              ),
                            ),
                            if (t.$4)
                              Positioned(
                                top: -6,
                                right: -4,
                                child: Transform.scale(
                                  scale: 0.82,
                                  alignment: Alignment.topRight,
                                  child: const AppBadge('开发中', kind: 'dev'),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          t.$2,
                          style: ts(11, color: C.text2),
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
