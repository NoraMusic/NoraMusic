import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/dialog.dart';
import '../../widgets/icons.dart';
import '../../widgets/sheet.dart';
import '../../widgets/toast.dart';
import '../discover/discover_sheets.dart';
import '../main/discover_screen.dart';
import 'd_widgets.dart';

class _QItem {
  final String songId;
  final String by;
  const _QItem(this.songId, this.by);
}

class _Appr {
  final String id;
  final String songId;
  final String by;
  final String time;
  const _Appr(this.id, this.songId, this.by, this.time);
}

class _Done {
  final String songId;
  final String by;
  final bool ok;
  final String time;
  const _Done(this.songId, this.by, this.ok, this.time);
}

class _ChatItem {
  final String? sys;
  final String? user;
  final String? role;
  final Color? color;
  final String? text;
  final String? songId;
  final bool me;
  const _ChatItem._({
    this.sys,
    this.user,
    this.role,
    this.color,
    this.text,
    this.songId,
    this.me = false,
  });
  factory _ChatItem.sys(String text) => _ChatItem._(sys: text);
  factory _ChatItem.me(String text) => _ChatItem._(text: text, me: true);
  factory _ChatItem.msg(String user, String text) => _ChatItem._(
    user: user,
    text: text,
    role: '房主',
    color: const Color(0xFF3B82F6),
  );
  factory _ChatItem.song(String user, String songId) =>
      _ChatItem._(user: user, songId: songId);
}

String _fmt(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

class _RoomDemoState {
  bool playing = true;
  int progress = 0;
  final queue = <_QItem>[];
  final approvals = <_Appr>[];
  final done = <_Done>[];
  final chat = <_ChatItem>[];
}

// Keep the local simulation when visiting room settings and returning.
final _roomDemos = <String, _RoomDemoState>{};

void clearRoomDemo(String code) => _roomDemos.remove(code);

class LtRoomScreen extends StatefulWidget {
  const LtRoomScreen({super.key});

  @override
  State<LtRoomScreen> createState() => _LtRoomScreenState();
}

class _LtRoomScreenState extends State<LtRoomScreen> {
  late final _RoomDemoState _demo;
  bool get _ltPlaying => _demo.playing;
  set _ltPlaying(bool value) => _demo.playing = value;
  int get _ltProg => _demo.progress;
  set _ltProg(int value) => _demo.progress = value;
  int _tab = 0;
  bool _showDone = false;
  bool _emojiOpen = false;
  Timer? _timer;
  final _scrollCtl = ScrollController();
  final _chatCtl = TextEditingController();
  final _reqCtl = TextEditingController();
  String _reqQuery = '';

  List<_QItem> get _queue => _demo.queue;
  List<_Appr> get _approvals => _demo.approvals;
  List<_Done> get _done => _demo.done;
  List<_ChatItem> get _chat => _demo.chat;

  @override
  void initState() {
    super.initState();
    _demo = _roomDemos.putIfAbsent(_roomCode, () {
      final demo = _RoomDemoState();
      if (appState.currentRoom?.isOwner == true) {
        demo.queue.add(_QItem((appState.currentSong ?? SONGS[1]).id, '我'));
        demo.chat.add(_ChatItem.sys('房间已创建'));
      } else {
        final owner = appState.currentRoom?.owner ?? '房主';
        demo.queue.addAll([
          for (final id in ['s02', 's04', 's08', 's14', 's07'])
            _QItem(findSong(id)!.id, owner),
        ]);
        demo.chat.add(_ChatItem.sys('已加入$_roomName'));
        demo.chat.add(_ChatItem.msg(owner, '欢迎一起听歌'));
        demo.chat.add(_ChatItem.song(owner, demo.queue.first.songId));
      }
      return demo;
    });
    if (appState.currentRoom?.needApproval != true) _approvals.clear();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_ltPlaying || _queue.isEmpty) return;
      setState(() {
        _ltProg++;
        if (_ltProg >= _curSong.duration) {
          _ltProg = 0;
          _queue.add(_queue.removeAt(0));
        }
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scrollCtl.dispose();
    _chatCtl.dispose();
    _reqCtl.dispose();
    super.dispose();
  }

  Song get _curSong =>
      findSong(_queue.isNotEmpty ? _queue.first.songId : 's02') ?? SONGS[1];

  String get _roomName => appState.currentRoom?.name ?? '未加入房间';

  String get _roomCode => appState.currentRoom?.code ?? '';

  List<Member> get _members {
    final room = appState.currentRoom;
    if (room == null) return [];
    if (room.isOwner) return [Member('我', C.accent, '房主')];
    final members = [
      Member(room.owner, C.accent, '房主'),
      Member('我', C.accent2, '成员'),
      ...MEMBERS
          .where((m) => m.name != room.owner)
          .map((m) => Member(m.name, m.color, m.role)),
    ];
    while (members.length < room.members) {
      members.add(Member('成员${members.length + 1}', C.text2, '成员'));
    }
    return members.take(room.members).toList();
  }

  int get _onlineCnt => _members.length;
  bool get _canControl =>
      appState.currentRoom?.isOwner == true ||
      appState.currentRoom?.type == 'duo';

  void _scrollBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtl.hasClients) return;
      _scrollCtl.animateTo(
        _scrollCtl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: kEase,
      );
    });
  }

  void _setTab(int i) {
    setState(() => _tab = i);
    if (i == 2) _scrollBottom();
  }

  void _copyCode() {
    Clipboard.setData(ClipboardData(text: _roomCode));
    toast('口令已复制:$_roomCode');
  }

  void _roomBack() {
    showAppDialog(
      context,
      title: '退出房间?',
      message: '退出后将恢复个人播放,不再接收房间内的同步进度。',
    ).then((ok) {
      if (ok == true && mounted) {
        appState.leaveRoom();
        toast('已退出房间');
        go('together');
      }
    });
  }

  void _toggle() {
    if (_queue.isEmpty) return;
    if (!_canControl) {
      toast('仅房主可控制多人房播放');
      return;
    }
    setState(() => _ltPlaying = !_ltPlaying);
    toast('${_ltPlaying ? '继续播放' : '已暂停'},已同步到全房');
  }

  void _stepRoom(int direction) {
    if (!_canControl) {
      toast('仅房主可控制多人房播放');
      return;
    }
    if (_queue.isEmpty) return;
    setState(() {
      if (direction > 0) {
        _queue.add(_queue.removeAt(0));
      } else {
        _queue.insert(0, _queue.removeLast());
      }
      _ltProg = 0;
    });
    toast('已切歌:${_curSong.title}');
  }

  void _openPlayer() {
    toast('房间与全屏播放器联动为演示占位');
  }

  void _queueRemove(int i) {
    if (!_canControl) {
      toast('仅房主可移除共享队列歌曲');
      return;
    }
    final s = findSong(_queue[i].songId);
    if (s == null) return;
    showAppDialog(
      context,
      title: '移除歌曲',
      message: '将把「${s.title}」从共享队列移除,对全房成员生效。',
    ).then((ok) {
      if (ok == true && mounted) {
        setState(() {
          _queue.removeAt(i);
          if (i == 0) _ltProg = 0;
          if (_queue.isEmpty) _ltPlaying = false;
        });
        toast('已从共享队列移除');
      }
    });
  }

  void _onResolve(_Appr a, bool ok) {
    if (!_canControl) {
      toast('仅房主可审批');
      return;
    }
    toast(ok ? '已通过,加入共享队列' : '已拒绝该点歌申请');
    Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() {
        _approvals.removeWhere((x) => x.id == a.id);
        _done.insert(0, _Done(a.songId, a.by, ok, '刚刚'));
        if (ok) _queue.add(_QItem(a.songId, a.by));
      });
    });
  }

  void _send() {
    final v = _chatCtl.text.trim();
    if (v.isEmpty) {
      toast('说点什么再发送');
      return;
    }
    setState(() {
      _chat.add(_ChatItem.me(v));
      _chatCtl.clear();
      _emojiOpen = false;
    });
    _scrollBottom();
  }

  void _showInvite() {
    if (!_canControl && appState.currentRoom?.allowInvite != true) {
      toast('房主已关闭成员邀请');
      return;
    }
    showAppSheet(
      context,
      title: '邀请好友一起听',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Pressable(
            onTap: _copyCode,
            child: Container(
              padding: const EdgeInsets.all(18),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    C.accent.withValues(alpha: 0.14),
                    C.accent2.withValues(alpha: 0.08),
                  ],
                ),
                borderRadius: BorderRadius.circular(kRadiusM),
                border: Border.all(color: C.accent.withValues(alpha: 0.3)),
              ),
              child: Text(
                _roomCode,
                style: numTs(32, w: FontWeight.w800, color: C.text),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(
              '点击口令即可复制',
              textAlign: TextAlign.center,
              style: ts(11, color: C.text2),
            ),
          ),
          const SizedBox(height: 10),
          _invRow(
            '<path d="M10 14a5 5 0 0 0 7.1 0l3-3a5 5 0 0 0-7.1-7.1l-1.5 1.5M14 10a5 5 0 0 0-7.1 0l-3 3a5 5 0 0 0 7.1 7.1l1.5-1.5"/>',
            'novamusic://lt/$_roomCode',
            () {
              Clipboard.setData(
                ClipboardData(text: 'novamusic://lt/$_roomCode'),
              );
              toast('邀请链接已复制');
            },
          ),
          const SizedBox(height: 10),
          _invRow(
            '<path d="M21 12a8 8 0 1 1-3.1-6.3L21 4l-1 3.6A7.9 7.9 0 0 1 21 12z"/>',
            '我正在 $_roomName 听《${_curSong.title}》,口令 $_roomCode,快来一起听!',
            () {
              Clipboard.setData(
                ClipboardData(
                  text:
                      '我正在 $_roomName 听《${_curSong.title}》,口令 $_roomCode,快来一起听!',
                ),
              );
              toast('分享文案已复制');
            },
          ),
          const SizedBox(height: 14),
          NoticeBar(
            margin: EdgeInsets.zero,
            icon: AppSvg(
              '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
              size: 15,
              color: C.accent,
            ),
            children: [
              Expanded(
                child: Text(
                  '口令与链接 24 小时内有效;深链跳转依赖系统注册,正式版接入。',
                  style: ts(12, color: C.text2, height: 1.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _invRow(String icon, String text, VoidCallback onCopy) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Row(
        children: [
          AppSvg(icon, size: 15, color: C.text2),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(12.5, color: C.text2),
            ),
          ),
          const SizedBox(width: 10),
          AppButton(
            '复制',
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            onTap: onCopy,
          ),
        ],
      ),
    );
  }

  void _showRequest() {
    _reqCtl.clear();
    _reqQuery = '';
    showAppSheet(
      context,
      title: '点歌',
      maxHeightFrac: 0.8,
      fillMax: true,
      child: StatefulBuilder(
        builder: (ctx, setSheet) {
          final list = SONGS
              .where(
                (s) =>
                    (_reqQuery.isEmpty ||
                        s.title.contains(_reqQuery) ||
                        s.artist.contains(_reqQuery)) &&
                    (appState.ltSrc == 'all' || s.source == appState.ltSrc),
              )
              .toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: C.surfaceBorder),
                ),
                child: Row(
                  children: [
                    SrcChip(
                      value: appState.ltSrc,
                      onTap: () async {
                        srcPickFor = 'lt';
                        await sheetSrcPick(ctx);
                        setSheet(() {});
                      },
                    ),
                    const SizedBox(width: 9),
                    AppSvg(AppIconPaths.search, size: 14, color: C.text2),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _reqCtl,
                        style: ts(13.5),
                        cursorColor: C.accent,
                        onChanged: (v) => setSheet(() => _reqQuery = v.trim()),
                        decoration: InputDecoration(
                          hintText: '搜索想点的歌',
                          hintStyle: ts(13.5, color: C.text2),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final w in const ['晴天', '周杰伦', '王菲', '海阔天空', '孤勇者'])
                      Pressable(
                        onTap: () {
                          _reqCtl.text = w;
                          setSheet(() => _reqQuery = w);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: C.surface2,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            w,
                            style: ts(13, w: FontWeight.w600, color: C.text2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 44),
                  child: Text(
                    '未找到「$_reqQuery」相关歌曲',
                    textAlign: TextAlign.center,
                    style: ts(13, color: C.text2),
                  ),
                )
              else
                for (final s in list)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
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
                              Text(
                                '${s.artist} · ${s.album}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(12, color: C.text2),
                              ),
                            ],
                          ),
                        ),
                        Pressable(
                          onTap: () {
                            final needsApproval =
                                appState.currentRoom?.needApproval == true &&
                                !_canControl;
                            setState(() {
                              if (needsApproval) {
                                _approvals.add(
                                  _Appr(
                                    'a${DateTime.now().millisecondsSinceEpoch}',
                                    s.id,
                                    '我',
                                    '刚刚',
                                  ),
                                );
                              } else {
                                _queue.add(_QItem(s.id, '我'));
                              }
                            });
                            toast(needsApproval ? '已提交点歌申请,等待审批' : '已加入共享队列');
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              gradient: C.accentGrad,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              '点歌',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  appState.currentRoom?.needApproval == true && !_canControl
                      ? '点歌后等待房主审批'
                      : '点歌后直接加入共享队列',
                  textAlign: TextAlign.center,
                  style: ts(11, color: C.text2),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cur = _curSong;
    return ListView(
      controller: _scrollCtl,
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        _topBar(),
        NoticeBar(
          icon: AppSvg(
            '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
            size: 15,
            color: C.accent,
          ),
          children: [
            const AppBadge('即将支持'),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '完整同步功能即将支持 · 原型演示',
                style: ts(12, color: C.text2, height: 1.5),
              ),
            ),
          ],
        ),
        if (_queue.isNotEmpty)
          RiseIn(index: 0, child: _nowCard(cur))
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text('共享队列为空', style: ts(13, color: C.text2)),
          ),
        const SizedBox(height: 24),
        SectionTitle(
          '成员',
          trailing: Text('$_onlineCnt 人在线', style: numTs(12, color: C.text2)),
        ),
        const SizedBox(height: 12),
        RiseIn(index: 1, child: _memberStrip()),
        _seg(),
        const SizedBox(height: 10),
        if (_tab == 0) _queuePane(),
        if (_tab == 1) _approvalPane(),
        if (_tab == 2) _chatPane(),
      ],
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 16),
      child: Row(
        children: [
          IconBtn(
            icon: AppSvg('<path d="M15 6l-6 6 6 6"/>', size: 18, color: C.text),
            onTap: _roomBack,
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  _roomName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(15, w: FontWeight.w700),
                ),
                Text(
                  appState.currentRoom?.type == 'duo' ? '双人亲密房' : '多人房',
                  style: ts(10, color: C.text2),
                ),
                Pressable(
                  onTap: _copyCode,
                  child: Text(
                    '口令 $_roomCode ⧉',
                    style: numTs(10.5, w: FontWeight.w500, color: C.text2),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              IconBtn(
                size: 34,
                icon: AppSvg(
                  '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M19 8v6M22 11h-6"/>',
                  size: 16,
                  color: C.text,
                ),
                onTap: _showInvite,
              ),
              const SizedBox(width: 8),
              IconBtn(
                size: 34,
                icon: AppSvg(
                  '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9l2.1 2.1M17 17l2.1 2.1M4.9 19.1L7 17M17 7l2.1-2.1"/>',
                  size: 16,
                  color: C.text,
                ),
                onTap: () => go('lt-settings'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _nowCard(Song cur) {
    return Pressable(
      onTap: _openPlayer,
      child: Glass(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                _BreathCover(song: cur, playing: _ltPlaying),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cur.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ts(16.5, w: FontWeight.w800),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '${cur.artist} · ${cur.album}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(12, color: C.text2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 7),
                        child: Row(
                          children: [
                            const _PulseDot(),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '$_onlineCnt 人同步中 · 延迟 32ms',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: numTs(11, color: C.text2),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SpectrumBars(playing: _ltPlaying, color: C.accent2, height: 16),
              ],
            ),
            Container(
              margin: const EdgeInsets.only(top: 14),
              height: 4,
              decoration: BoxDecoration(
                color: C.surface2,
                borderRadius: BorderRadius.circular(2),
              ),
              clipBehavior: Clip.antiAlias,
              child: FractionallySizedBox(
                widthFactor: (_ltProg / cur.duration).clamp(0.0, 1.0),
                heightFactor: 1,
                alignment: Alignment.centerLeft,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: C.accentGrad,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_fmt(_ltProg), style: numTs(10.5, color: C.text2)),
                  Text(cur.durationText, style: numTs(10.5, color: C.text2)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _ctrlBtn(
                    size: 42,
                    color: C.surface2,
                    icon: AppSvg(
                      '<path d="M6 5h2.5v14H6zM19 5.5v13a1 1 0 0 1-1.53.85L8.5 12.85a1 1 0 0 1 0-1.7l8.97-6.5A1 1 0 0 1 19 5.5z"/>',
                      size: 18,
                      color: C.text,
                      filled: true,
                    ),
                    onTap: () => _stepRoom(-1),
                  ),
                  const SizedBox(width: 22),
                  _ctrlBtn(
                    size: 54,
                    gradient: C.accentGrad,
                    shadow: [
                      BoxShadow(
                        color: C.accent.withValues(alpha: 0.4),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                    icon: AppSvg(
                      _ltPlaying
                          ? '<path d="${AppIconPaths.pause}"/>'
                          : '<path d="${AppIconPaths.play}"/>',
                      size: 22,
                      color: Colors.white,
                      filled: true,
                    ),
                    onTap: _toggle,
                  ),
                  const SizedBox(width: 22),
                  _ctrlBtn(
                    size: 42,
                    color: C.surface2,
                    icon: AppSvg(
                      '<path d="M15.5 5H18v14h-2.5zM5 5.5v13a1 1 0 0 0 1.53.85l8.97-6.5a1 1 0 0 0 0-1.7l-8.97-6.5A1 1 0 0 0 5 5.5z"/>',
                      size: 18,
                      color: C.text,
                      filled: true,
                    ),
                    onTap: () => _stepRoom(1),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Text(
                appState.currentRoom?.type == 'duo' ? '双方均可控制播放' : '房主控制播放',
                style: ts(10.5, color: C.text2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ctrlBtn({
    required double size,
    required Widget icon,
    required VoidCallback onTap,
    Color? color,
    Gradient? gradient,
    List<BoxShadow>? shadow,
  }) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          gradient: gradient,
          shape: BoxShape.circle,
          boxShadow: shadow,
        ),
        alignment: Alignment.center,
        child: icon,
      ),
    );
  }

  Widget _memberStrip() {
    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        itemCount: _members.length,
        separatorBuilder: (_, _) => const SizedBox(width: 13),
        itemBuilder: (_, i) => _memberItem(_members[i]),
      ),
    );
  }

  Widget _memberItem(Member m) {
    final isOwner = m.role == '房主';
    final isAdmin = m.role == '管理员';
    Widget avc = Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(color: m.color, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        m.name.characters.first,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
    if (!m.online) {
      avc = ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0, 0, 0, 1, 0,
        ]),
        child: Opacity(opacity: 0.55, child: avc),
      );
    }
    return Pressable(
      onTap: _showInvite,
      child: SizedBox(
        width: 52,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                avc,
                if (isOwner || isAdmin)
                  Positioned(
                    top: -3,
                    right: -3,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        gradient: isOwner
                            ? const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFF6C453), Color(0xFFE8940A)],
                              )
                            : null,
                        color: isOwner ? null : C.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: C.bg, width: 2),
                      ),
                      alignment: Alignment.center,
                      child: AppSvg(
                        isOwner ? '<path d="M3 8l4 4 5-6 5 6 4-4v9H3z"/>' : '<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z"/>',
                        size: 9,
                        color: Colors.white,
                        filled: true,
                      ),
                    ),
                  ),
                Positioned(
                  bottom: -2,
                  right: -2,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: m.online ? C.ok : C.text2,
                      shape: BoxShape.circle,
                      border: Border.all(color: C.bg, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              m.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(10, color: C.text2),
            ),
          ],
        ),
      ),
    );
  }

  Widget _seg() {
    final badge = _approvals.length;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Row(
        children: [
          _segItem(0, '队列', 0),
          _segItem(1, '审批', badge),
          _segItem(2, '聊天', 0),
        ],
      ),
    );
  }

  Widget _segItem(int i, String label, int badge) {
    final active = i == _tab;
    return Expanded(
      child: GestureDetector(
        onTap: () => _setTab(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            gradient: active ? C.accentGrad : null,
            borderRadius: BorderRadius.circular(10),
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
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: ts(
                  13,
                  w: FontWeight.w600,
                  color: active ? Colors.white : C.text2,
                ),
              ),
              if (badge > 0)
                Container(
                  margin: const EdgeInsets.only(left: 5),
                  constraints: const BoxConstraints(minWidth: 16),
                  height: 16,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    color: C.danger,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$badge',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.2,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _queuePane() {
    return Column(
      children: [
        for (var i = 0; i < _queue.length; i++) _queueRow(_queue[i], i),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: AppButton(
            '点歌',
            icon: AppSvg(AppIconPaths.plus, size: 15, color: Colors.white),
            onTap: _showRequest,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Text(
            '共享队列最多 200 首 · 点歌经审批后加入',
            textAlign: TextAlign.center,
            style: ts(11, color: C.text2),
          ),
        ),
      ],
    );
  }

  Widget _queueRow(_QItem item, int i) {
    final s = findSong(item.songId);
    if (s == null) return const SizedBox.shrink();
    final cur = i == 0;
    return Pressable(
      onTap: () {
        appState.playSong(s);
        go('player');
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        decoration: cur
            ? BoxDecoration(
                color: C.surface2,
                borderRadius: BorderRadius.circular(kRadiusS),
              )
            : null,
        child: Row(
          children: [
            if (cur) ...[
              SizedBox(
                width: 26,
                child: Center(
                  child: SpectrumBars(
                    playing: _ltPlaying,
                    color: C.accent,
                    height: 13,
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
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
                  Text(
                    '${s.artist} · by ${item.by}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(12, color: C.text2),
                  ),
                ],
              ),
            ),
            if (cur)
              const AppBadge('播放中', kind: 'ok')
            else
              Pressable(
                onTap: () => _queueRemove(i),
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: Center(
                    child: AppSvg(
                      '<path d="M6 6l12 12M18 6L6 18"/>',
                      size: 14,
                      color: C.text2,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _approvalPane() {
    return Column(
      children: [
        if (_approvals.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 44),
            child: Text(
              '暂无待审批的点歌申请',
              textAlign: TextAlign.center,
              style: ts(13, color: C.text2),
            ),
          )
        else
          for (final a in _approvals)
            _ApprCard(key: ValueKey(a.id), data: a, onResolve: _onResolve),
        Pressable(
          onTap: () => setState(() => _showDone = !_showDone),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('已处理 (${_done.length})', style: ts(12, color: C.text2)),
                const SizedBox(width: 6),
                _RotChevron(
                  open: _showDone,
                  child: AppSvg(
                    '<path d="M6 9l6 6 6-6"/>',
                    size: 13,
                    color: C.text2,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_showDone)
          for (final d in _done)
            Opacity(
              opacity: 0.6,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                child: Row(
                  children: [
                    if (findSong(d.songId) != null)
                      CoverArt(
                        song: findSong(d.songId),
                        size: 44,
                        fontSize: 17,
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            findSong(d.songId)?.title ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(15, w: FontWeight.w600),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${d.by} 点歌 · ${d.time}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(12, color: C.text2),
                          ),
                        ],
                      ),
                    ),
                    AppBadge(
                      d.ok ? '已通过' : '已拒绝',
                      kind: d.ok ? 'ok' : 'blocked',
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _chatPane() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Column(
            children: [
              for (var i = 0; i < _chat.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RiseOnce(child: _chatItem(_chat[i])),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            children: [
              _chatBtn(
                AppSvg(
                  '<circle cx="12" cy="12" r="9"/><path d="M8.5 14.5s1.2 1.6 3.5 1.6 3.5-1.6 3.5-1.6M9 9.5h.01M15 9.5h.01"/>',
                  size: 18,
                  color: C.text2,
                ),
                () => setState(() => _emojiOpen = !_emojiOpen),
              ),
              const SizedBox(width: 8),
              _chatBtn(
                Text(
                  '@',
                  style: ts(15, w: FontWeight.w800, color: C.text2),
                ),
                () => toast('@ 成员:选择要提醒的人(演示)'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: C.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: C.surfaceBorder),
                  ),
                  child: TextField(
                    controller: _chatCtl,
                    style: ts(13.5),
                    cursorColor: C.accent,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: '说点什么…',
                      hintStyle: ts(13.5, color: C.text2),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Pressable(
                onTap: _send,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: C.accentGrad,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const AppSvg(
                    '<path d="M22 2L11 13M22 2l-7 20-4-9-9-4 20-7z"/>',
                    size: 17,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_emojiOpen) _emojiPanel(),
      ],
    );
  }

  Widget _chatBtn(Widget child, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: C.surface,
          shape: BoxShape.circle,
          border: Border.all(color: C.surfaceBorder),
        ),
        alignment: Alignment.center,
        child: child,
      ),
    );
  }

  Widget _emojiPanel() {
    return RiseOnce(
      duration: const Duration(milliseconds: 250),
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: GridView.count(
          crossAxisCount: 8,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          children: [
            for (final e in EMOJIS)
              Pressable(
                onTap: () {
                  _chatCtl.text += e;
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text(
                    e,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 21),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chatItem(_ChatItem m) {
    if (m.sys != null) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          decoration: BoxDecoration(
            color: C.surface2,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(m.sys!, style: ts(11, color: C.text2)),
        ),
      );
    }
    if (m.me) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              decoration: BoxDecoration(
                gradient: C.accentGrad,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(4),
                  bottomRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
              ),
              child: Text(
                m.text!,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.55,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: m.color ?? const Color(0xFF64748B),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            (m.user ?? '').characters.first,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
                child: Text(
                  m.role != null ? '${m.user} · ${m.role}' : m.user ?? '',
                  style: ts(10.5, color: C.text2),
                ),
              ),
              Container(
                padding: m.songId != null
                    ? const EdgeInsets.all(8)
                    : const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                decoration: BoxDecoration(
                  color: C.surface2,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(4),
                    topRight: Radius.circular(16),
                    bottomRight: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                  ),
                  border: Border.all(color: C.surfaceBorder),
                ),
                child: m.songId != null
                    ? _songCard(m.songId!)
                    : Text(m.text!, style: ts(13.5, height: 1.55)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _songCard(String songId) {
    final s = findSong(songId);
    if (s == null) return const SizedBox.shrink();
    return Pressable(
      onTap: () => appState.playSong(s),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 198),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoverArt(song: s, size: 44, fontSize: 17),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(13, w: FontWeight.w700),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '${s.artist} · 一起来听',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(11, color: C.text2),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                gradient: C.accentGrad,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: AppSvg(
                '<path d="${AppIconPaths.play}"/>',
                size: 12,
                color: Colors.white,
                filled: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// 封面呼吸:ltBreath 4.5s ease-in-out infinite(暂停时冻结)
class _BreathCover extends StatefulWidget {
  final Song song;
  final bool playing;
  const _BreathCover({required this.song, required this.playing});

  @override
  State<_BreathCover> createState() => _BreathCoverState();
}

class _BreathCoverState extends State<_BreathCover>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    );
    if (widget.playing) _ctl.repeat();
  }

  @override
  void didUpdateWidget(_BreathCover old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_ctl.isAnimating) {
      _ctl.repeat();
    } else if (!widget.playing && _ctl.isAnimating) {
      _ctl.stop();
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctl,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(
              color: Color(0x59000000),
              blurRadius: 26,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: CoverArt(song: widget.song, size: 86, radius: 18, fontSize: 32),
      ),
      builder: (context, child) {
        final t = _ctl.value;
        final eased = Curves.easeInOut.transform(t < 0.5 ? t * 2 : (1 - t) * 2);
        return Transform.scale(scale: 1 + 0.03 * eased, child: child);
      },
    );
  }
}

// 同步指示点:ltPulse 1.6s ease-in-out infinite
class _PulseDot extends StatefulWidget {
  const _PulseDot();

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctl,
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: C.accent2,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: C.accent2, blurRadius: 8)],
        ),
      ),
      builder: (context, child) {
        final t = _ctl.value;
        final eased = Curves.easeInOut.transform(t < 0.5 ? t * 2 : (1 - t) * 2);
        return Opacity(
          opacity: 1 - 0.6 * eased,
          child: Transform.scale(scale: 1 - 0.25 * eased, child: child),
        );
      },
    );
  }
}

// 已处理箭头:.25s 旋转 180°
class _RotChevron extends StatefulWidget {
  final bool open;
  final Widget child;
  const _RotChevron({required this.open, required this.child});

  @override
  State<_RotChevron> createState() => _RotChevronState();
}

class _RotChevronState extends State<_RotChevron>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );

  @override
  void didUpdateWidget(_RotChevron old) {
    super.didUpdateWidget(old);
    if (widget.open) {
      _ctl.forward();
    } else {
      _ctl.reverse();
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctl,
      child: widget.child,
      builder: (context, child) => Transform.rotate(
        angle:
            CurvedAnimation(parent: _ctl, curve: Curves.ease).value *
            3.141592653589793,
        child: child,
      ),
    );
  }
}

// 审批卡:lt-out(透明度 → 0、右移 46px,.3s)后移除
class _ApprCard extends StatefulWidget {
  final _Appr data;
  final void Function(_Appr, bool ok) onResolve;
  const _ApprCard({super.key, required this.data, required this.onResolve});

  @override
  State<_ApprCard> createState() => _ApprCardState();
}

class _ApprCardState extends State<_ApprCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  bool _resolving = false;

  void _resolve(bool ok) {
    if (_resolving) return;
    _resolving = true;
    _ctl.forward();
    widget.onResolve(widget.data, ok);
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = findSong(widget.data.songId);
    if (s == null) return const SizedBox.shrink();
    final anim = CurvedAnimation(parent: _ctl, curve: kEase);
    return AnimatedBuilder(
      animation: anim,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Row(
          children: [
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
                  Text(
                    '${widget.data.by} 点歌 · ${widget.data.time}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(12, color: C.text2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Pressable(
              onTap: () => _resolve(true),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: C.ok, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const AppSvg(
                  '<path d="M5 13l4 4L19 7"/>',
                  size: 15,
                  color: Colors.white,
                  strokeWidth: 3,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Pressable(
              onTap: () => _resolve(false),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: C.danger,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const AppSvg(
                  '<path d="M6 6l12 12M18 6L6 18"/>',
                  size: 14,
                  color: Colors.white,
                  strokeWidth: 2.5,
                ),
              ),
            ),
          ],
        ),
      ),
      builder: (context, child) => Opacity(
        opacity: 1 - anim.value,
        child: Transform.translate(
          offset: Offset(46 * anim.value, 0),
          child: child,
        ),
      ),
    );
  }
}
