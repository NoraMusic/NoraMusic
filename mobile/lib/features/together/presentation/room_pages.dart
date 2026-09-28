import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/features/together/application/room_invitation.dart';
import 'package:noramusic/features/together/presentation/room_invite_sheet.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/together/presentation/room_widgets.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_playback.dart';
import 'package:noramusic/features/together/application/room_search.dart';
import 'package:noramusic/features/together/application/room_session.dart';
import 'package:noramusic/features/together/presentation/together_pages.dart'
    show roomErrorText;
import 'package:noramusic/routing/route_pages.dart' show routeBack;

class RoomEntryPage extends ConsumerStatefulWidget {
  const RoomEntryPage({super.key, required this.create});
  final bool create;
  @override
  ConsumerState<RoomEntryPage> createState() => _RoomEntryPageState();
}

class _RoomEntryPageState extends ConsumerState<RoomEntryPage> {
  final name = TextEditingController();
  final code = TextEditingController();
  bool duo = false;
  bool showCode = false;
  bool busy = false;
  String? error;
  String? entryError;
  ServiceCall? clipboardCall;
  @override
  void dispose() {
    if (busy) ref.read(roomHubProvider.notifier).cancelEntry();
    clipboardCall?.cancel();
    name.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || clipboardCall != null) return;
    if (!widget.create) {
      try {
        final invitation = ref
            .read(roomInvitationServiceProvider)
            .decode(name.text);
        name.text = invitation.roomId;
        if (invitation.accessCode != null) code.text = invitation.accessCode!;
      } catch (failure) {
        setState(() => entryError = invitationError(failure));
        return;
      }
    }
    setState(() {
      busy = true;
      error = null;
      entryError = null;
    });
    final hub = ref.read(roomHubProvider.notifier);
    final result = widget.create
        ? await hub.createRoom(
            name: name.text,
            duo: duo,
            accessCode: code.text.trim(),
            allowInvite: true,
          )
        : await hub.joinRoom(roomId: name.text, accessCode: code.text.trim());
    if (!mounted) return;
    setState(() {
      busy = false;
      error = result;
    });
    if (result == null) {
      final id = ref.read(roomHubProvider).currentId;
      if (id != null) context.pushReplacement('/together/room/$id');
    }
  }

  Future<void> pasteInvitation() async {
    if (busy || clipboardCall != null) return;
    final call = ServiceCall(timeout: const Duration(seconds: 5));
    final previousName = name.text;
    final previousCode = code.text;
    setState(() => clipboardCall = call);
    try {
      final service = ref.read(roomInvitationServiceProvider);
      final text = await service.paste(call);
      if (!mounted || call.cancelled) return;
      if (name.text != previousName || code.text != previousCode) return;
      final invitation = service.decode(text);
      setState(() {
        name.text = invitation.roomId;
        code.text = invitation.accessCode ?? '';
        entryError = null;
        error = null;
      });
    } catch (failure) {
      if (mounted) setState(() => entryError = invitationError(failure));
    } finally {
      call.finish();
      if (mounted) setState(() => clipboardCall = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return RoomAppearance(
      child: Scaffold(
        key: ValueKey(widget.create ? 'route-roomCreate' : 'route-roomJoin'),
        appBar: AppBar(title: Text(widget.create ? '创建房间' : '加入房间')),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: EdgeInsets.fromLTRB(18, 12, 18, typing ? 24 : 176),
              children: [
                if (widget.create) ...[
                  const RoomFieldHeading('房间类型'),
                  RoomTypeSelector(
                    duo: duo,
                    onChanged: busy
                        ? null
                        : (value) => setState(() => duo = value),
                  ),
                  const SizedBox(height: 28),
                  RoomFieldHeading(
                    '房间名称',
                    trailing: Text(
                      '${name.text.characters.length}/30',
                      style: TextStyle(fontSize: 11, color: ext.textSecondary),
                    ),
                  ),
                ] else ...[
                  const RoomFieldHeading('房间邀请'),
                ],
                TextField(
                  controller: name,
                  enabled: !busy,
                  maxLength: widget.create ? 30 : 8192,
                  maxLines: widget.create ? 1 : 3,
                  style: TextStyle(fontSize: 14, color: ext.textPrimary),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: widget.create ? '给房间起个名字' : '邀请内容或房间 ID',
                    counterText: '',
                    prefixIcon: Icon(
                      widget.create
                          ? Icons.edit_outlined
                          : Icons.meeting_room_outlined,
                    ),
                  ),
                ),
                if (!widget.create)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: busy || clipboardCall != null
                          ? null
                          : pasteInvitation,
                      icon: const Icon(Icons.content_paste),
                      label: const Text('粘贴邀请'),
                    ),
                  ),
                const SizedBox(height: 24),
                RoomFieldHeading(
                  '房间口令',
                  trailing: Text(
                    '可选',
                    style: TextStyle(fontSize: 11, color: ext.textSecondary),
                  ),
                ),
                TextField(
                  controller: code,
                  enabled: !busy,
                  obscureText: !showCode,
                  maxLength: 64,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ext.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: '留空则无需口令',
                    counterText: '',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: showCode ? '隐藏口令' : '显示口令',
                      icon: Icon(
                        showCode
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      onPressed: busy
                          ? null
                          : () => setState(() => showCode = !showCode),
                    ),
                  ),
                ),
                if (widget.create)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              code.text = generateRoomAccessCode();
                              showCode = true;
                            }),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('生成口令'),
                    ),
                  ),
                if (widget.create) ...[
                  const SizedBox(height: 12),
                  const RoomFieldHeading('房间权限'),
                  _permissionRow(
                    ext,
                    Icons.admin_panel_settings_outlined,
                    '播放控制',
                    '房主 / 管理员',
                  ),
                  Divider(color: ext.border, height: 1),
                  _permissionRow(ext, Icons.playlist_add_check, '成员点歌', '需审批'),
                ],
                const SizedBox(height: 24),
                if (entryError != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      entryError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      roomErrorText(error),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: ext.sourceActionGradient),
                    borderRadius: NoraRadii.medium,
                  ),
                  child: FilledButton.icon(
                    key: const ValueKey('room-entry-submit'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      disabledBackgroundColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      disabledForegroundColor: Colors.white70,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: busy || clipboardCall != null ? null : submit,
                    icon: busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            widget.create ? Icons.add : Icons.login,
                            size: 18,
                          ),
                    label: Text(
                      busy
                          ? '处理中'
                          : widget.create
                          ? '创建房间'
                          : '加入房间',
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.push('/account'),
                  child: const Text('云账号与服务器'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _permissionRow(
    NoraThemeExtension ext,
    IconData icon,
    String title,
    String value,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      children: [
        Icon(icon, size: 19, color: ext.accent),
        const SizedBox(width: 10),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 13))),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 12, color: ext.textSecondary),
          ),
        ),
      ],
    ),
  );
}

class RecentRoomsPage extends ConsumerWidget {
  const RecentRoomsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hub = ref.watch(roomHubProvider);
    final rooms = hub.recentRefs;
    return Scaffold(
      key: const ValueKey('route-recentRooms'),
      appBar: AppBar(title: const Text('最近房间')),
      body: hub.storageError != null
          ? Center(
              child: TextButton.icon(
                onPressed: () async {
                  try {
                    await ref.read(roomHubProvider.notifier).retryRecentSave();
                  } catch (_) {
                    /* Keep the failure visible for another attempt. */
                  }
                },
                icon: const Icon(Icons.refresh),
                label: Text(hub.storageError!),
              ),
            )
          : rooms.isEmpty
          ? const Center(child: Text('暂无最近房间'))
          : ListView(
              children: [
                for (final room in rooms)
                  ListTile(
                    leading: const Icon(Icons.headphones),
                    title: Text(room.name),
                    subtitle: Text(room.roomId),
                    onTap: () => context.push('/together/room/${room.roomId}'),
                    trailing: IconButton(
                      tooltip: '移除记录',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => ref
                          .read(roomHubProvider.notifier)
                          .removeRecent(room.roomId),
                    ),
                  ),
              ],
            ),
    );
  }
}

class RoomPage extends ConsumerStatefulWidget {
  const RoomPage({super.key, required this.roomId, required this.onBack});
  final String roomId;
  final VoidCallback onBack;
  @override
  ConsumerState<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends ConsumerState<RoomPage> {
  final chat = TextEditingController();
  String? error;
  bool busy = false;
  Timer? ticker;
  String? messageId;
  String? messageText;
  bool expandedPlayer = true;
  @override
  void initState() {
    super.initState();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && session?.snapshot?.playback.isPlaying == true) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    chat.dispose();
    super.dispose();
  }

  RoomSession? get session => ref.read(roomHubProvider).session(widget.roomId);

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } on RoomOpException catch (e) {
      if (mounted) setState(() => error = roomErrorText(e.code));
    } catch (_) {
      if (mounted) setState(() => error = '操作失败，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> command(String type, Map<String, dynamic> payload) async {
    final current = session;
    if (current == null) throw const RoomOpException('SESSION_CLOSED');
    await current.submit(type, payload);
  }

  @override
  Widget build(BuildContext context) {
    final hub = ref.watch(roomHubProvider);
    final room = hub.room(widget.roomId);
    final currentSession = hub.session(widget.roomId);
    final follower = ref.watch(roomPlaybackProvider(widget.roomId));
    if (room == null || currentSession == null) {
      return Scaffold(appBar: AppBar(title: const Text('房间不可用')));
    }
    final snapshot = currentSession.snapshot;
    final playback = snapshot?.playback;
    final current = snapshot?.queue
        .where((item) => item.roomItemId == playback?.currentItemId)
        .firstOrNull;
    final enabled = !busy && currentSession.canSubmit;
    final control = enabled && room.canControlPlayback;
    final position = playback?.elapsedMs(currentSession.serverNowMs) ?? 0;
    final duration = current?.track.durationMs ?? 0;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return RoomAppearance(
      child: DefaultTabController(
        length: 3,
        child: Scaffold(
          key: const ValueKey('route-room'),
          appBar: AppBar(
            leading: IconButton(
              tooltip: '返回',
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back),
            ),
            title: Column(
              children: [
                Text(room.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                Text(
                  room.isDuo ? '双人房' : '多人房',
                  style: TextStyle(
                    fontSize: 11,
                    color: NoraThemeExtension.of(context).textSecondary,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: '邀请好友',
                icon: const Icon(Icons.share_outlined),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) =>
                      RoomAppearance(child: RoomInviteSheet(roomId: room.id)),
                ),
              ),
              IconButton(
                tooltip: '房间设置',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () =>
                    context.push('/together/room/${room.id}/settings'),
              ),
            ],
          ),
          body: Padding(
            padding: EdgeInsets.only(bottom: typing ? 0 : 156),
            child: NestedScrollView(
              headerSliverBuilder: (context, innerBoxIsScrolled) => [
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      if (room.roomClosed) const ListTile(title: Text('房间已关闭')),
                      if (room.connection != RoomConnectionStatus.online)
                        ListTile(
                          title: Text(
                            room.connection == RoomConnectionStatus.closed
                                ? roomErrorText(room.lastErrorCode)
                                : '正在连接房间',
                          ),
                          trailing:
                              room.connection == RoomConnectionStatus.closed
                              ? IconButton(
                                  tooltip: '重连',
                                  icon: const Icon(Icons.refresh),
                                  onPressed: () => run(() async {
                                    final result = await ref
                                        .read(roomHubProvider.notifier)
                                        .rejoinRecent(room.id);
                                    if (result != null) {
                                      throw RoomOpException(result);
                                    }
                                  }),
                                )
                              : null,
                        ),
                      if (!typing && expandedPlayer) ...[
                        RoomNowPlaying(
                          title: current?.track.title ?? '共享队列暂无播放',
                          artist:
                              current?.track.artistNames.join(' / ') ??
                              '等待第一首歌',
                          coverUrl: current?.track.coverUrl,
                          playing: room.playing,
                          positionMs: position,
                          durationMs: duration,
                          onPrevious: control && room.queue.isNotEmpty
                              ? () => _skip(room, -1)
                              : null,
                          onNext: control && room.queue.isNotEmpty
                              ? () => _skip(room, 1)
                              : null,
                          onPlay: control && room.queue.isNotEmpty
                              ? () => run(
                                  () => command(
                                    room.playing ? 'room.pause' : 'room.play',
                                    {
                                      'roomItemId':
                                          current?.roomItemId ??
                                          room.queue.first.id,
                                      'positionMs': current == null
                                          ? 0
                                          : position,
                                    },
                                  ),
                                )
                              : null,
                          onSeek: control && current != null && duration > 0
                              ? (value) => run(
                                  () => command('room.seek', {
                                    'roomItemId': current.roomItemId,
                                    'positionMs': value.round(),
                                  }),
                                )
                              : null,
                          status: follower == null
                              ? Text(
                                  room.canControlPlayback ? '房主控制播放' : '跟随房间播放',
                                  style: const TextStyle(fontSize: 11),
                                )
                              : ListenableBuilder(
                                  listenable: follower,
                                  builder: (context, _) => Row(
                                    children: [
                                      Icon(
                                        follower.error == null
                                            ? Icons.sync
                                            : Icons.error_outline,
                                        size: 14,
                                        color: NoraThemeExtension.of(context)
                                            .accentSecondary,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          follower.error ??
                                              switch (follower.status) {
                                                LocalRoomPlaybackStatus
                                                    .following =>
                                                  '本机正在跟随',
                                                LocalRoomPlaybackStatus
                                                    .resolving =>
                                                  '本机等待播放资源',
                                                LocalRoomPlaybackStatus
                                                    .blockedBySource =>
                                                  '本机播放不可用',
                                                LocalRoomPlaybackStatus
                                                    .offline =>
                                                  '本机已暂停跟随',
                                              },
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: NoraThemeExtension.of(
                                              context,
                                            ).textSecondary,
                                          ),
                                        ),
                                      ),
                                      if (follower.error != null)
                                        IconButton(
                                          tooltip: '重试本机播放',
                                          icon: const Icon(Icons.refresh),
                                          onPressed: follower.retry,
                                        ),
                                    ],
                                  ),
                                ),
                        ),
                        RoomMemberStrip(members: room.members),
                      ],
                      if (!typing)
                        Row(
                          children: [
                            const SizedBox(width: 12),
                            IconButton(
                              tooltip: expandedPlayer ? '收起播放区' : '展开播放区',
                              icon: Icon(
                                expandedPlayer
                                    ? Icons.unfold_less
                                    : Icons.unfold_more,
                              ),
                              onPressed: () => setState(
                                () => expandedPlayer = !expandedPlayer,
                              ),
                            ),
                            const Spacer(),
                            TextButton.icon(
                              label: const Text('点歌'),
                              icon: const Icon(Icons.add),
                              onPressed: enabled
                                  ? () => showModalBottomSheet<void>(
                                      context: context,
                                      isScrollControlled: true,
                                      useSafeArea: true,
                                      builder: (_) => RoomAppearance(
                                        child: RoomSongPicker(roomId: room.id),
                                      ),
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 12),
                          ],
                        ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(error!),
                        ),
                    ],
                  ),
                ),
              ],
              body: Column(
                children: [
                  TabBar(
                    tabs: [
                      Tab(text: '队列 ${room.queue.length}'),
                      Tab(text: '审批 ${room.requests.length}'),
                      const Tab(text: '聊天'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        ListView(
                          children: [
                            if (room.queue.isEmpty)
                              const RoomEmptyState(
                                icon: Icons.queue_music,
                                title: '暂无歌曲',
                              ),
                            for (var i = 0; i < room.queue.length; i++)
                              ListTile(
                                leading: RoomArtwork(
                                  size: 44,
                                  url: snapshot?.queue
                                      .where(
                                        (item) =>
                                            item.roomItemId == room.queue[i].id,
                                      )
                                      .firstOrNull
                                      ?.track
                                      .coverUrl,
                                ),
                                selected:
                                    room.queue[i].id == current?.roomItemId,
                                title: Text(
                                  room.queue[i].track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${room.queue[i].track.artist} · ${room.queue[i].requestedBy} 点歌',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                onTap: control
                                    ? () => run(
                                        () => command('room.play', {
                                          'roomItemId': room.queue[i].id,
                                          'positionMs': 0,
                                        }),
                                      )
                                    : null,
                                trailing: PopupMenuButton<String>(
                                  tooltip: '歌曲操作',
                                  enabled:
                                      enabled &&
                                      (room.canControlPlayback ||
                                          room.queue[i].requestedBy == '我'),
                                  onSelected: (action) => run(
                                    () => command(
                                      action == 'move'
                                          ? 'room.queue.move'
                                          : 'room.queue.remove',
                                      {
                                        'roomItemId': room.queue[i].id,
                                        if (action == 'move')
                                          'afterItemId': i < 2
                                              ? null
                                              : room.queue[i - 2].id,
                                      },
                                    ),
                                  ),
                                  itemBuilder: (_) => [
                                    if (room.canControlPlayback && i > 0)
                                      const PopupMenuItem(
                                        value: 'move',
                                        child: Text('上移'),
                                      ),
                                    const PopupMenuItem(
                                      value: 'remove',
                                      child: Text('移除歌曲'),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        ListView(
                          children: [
                            if (room.requests.isEmpty)
                              const RoomEmptyState(
                                icon: Icons.playlist_add_check,
                                title: '暂无待审批的点歌申请',
                              ),
                            for (final request in room.requests)
                              ListTile(
                                title: Text(request.track.title),
                                subtitle: Text('${request.requestedBy} · 待审批'),
                                trailing: room.canControlPlayback
                                    ? Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (final approve in [true, false])
                                            IconButton(
                                              tooltip: approve ? '同意' : '拒绝',
                                              icon: Icon(
                                                approve
                                                    ? Icons.check
                                                    : Icons.close,
                                              ),
                                              onPressed: enabled
                                                  ? () => run(
                                                      () => command(
                                                        'room.request-review',
                                                        {
                                                          'requestId':
                                                              request.id,
                                                          'approve': approve,
                                                        },
                                                      ),
                                                    )
                                                  : null,
                                            ),
                                        ],
                                      )
                                    : null,
                              ),
                          ],
                        ),
                        Column(
                          children: [
                            Expanded(
                              child: ListView(
                                children: [
                                  if (room.messages.isEmpty)
                                    const RoomEmptyState(
                                      icon: Icons.chat_bubble_outline,
                                      title: '暂无消息',
                                    ),
                                  for (final message in room.messages)
                                    RoomChatBubble(message: message),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: chat,
                                      maxLength: 500,
                                      decoration: const InputDecoration(
                                        hintText: '说点什么…',
                                        counterText: '',
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '发送',
                                    icon: const Icon(Icons.send),
                                    onPressed: enabled
                                        ? () => run(() async {
                                            final text = chat.text.trim();
                                            if (text.isEmpty ||
                                                utf8.encode(text).length >
                                                    2048) {
                                              return;
                                            }
                                            if (messageText != text) {
                                              messageText = text;
                                              messageId = OperationIdGenerator()
                                                  .next();
                                            }
                                            await command('room.chat.send', {
                                              'messageId': messageId,
                                              'text': text,
                                            });
                                            chat.clear();
                                            messageText = null;
                                          })
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                          ],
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
  }

  void _skip(LiveRoom room, int delta) {
    final index = room.queue.indexWhere(
      (item) => item.id == room.currentItemId,
    );
    final next = (index + delta) % room.queue.length;
    run(
      () => command('room.play', {
        'roomItemId': room.queue[next].id,
        'positionMs': 0,
      }),
    );
  }
}

class RoomSongPicker extends ConsumerStatefulWidget {
  const RoomSongPicker({super.key, required this.roomId});
  final String roomId;
  @override
  ConsumerState<RoomSongPicker> createState() => _RoomSongPickerState();
}

class _RoomSongPickerState extends ConsumerState<RoomSongPicker> {
  final query = TextEditingController();
  String source = 'kw';
  bool busy = false;
  String? error;
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(roomSearchProvider);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .85,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('点歌', style: TextStyle(fontSize: 20)),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            DropdownButton<String>(
              value: source,
              isExpanded: true,
              items: [
                for (final entry in const {
                  'kw': '酷我',
                  'kg': '酷狗',
                  'tx': 'QQ音乐',
                  'wy': '网易云',
                  'mg': '咪咕',
                }.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => source = value);
                ref
                    .read(roomSearchProvider.notifier)
                    .search(query.text, source);
              },
            ),
            TextField(
              controller: query,
              decoration: const InputDecoration(labelText: '搜索歌曲或歌手'),
              onChanged: (value) =>
                  ref.read(roomSearchProvider.notifier).search(value, source),
            ),
            if (error != null) Text(error!),
            if (result.error != null)
              TextButton.icon(
                onPressed: ref.read(roomSearchProvider.notifier).loadMore,
                icon: const Icon(Icons.refresh),
                label: Text(result.error!),
              ),
            if (result.loading) const LinearProgressIndicator(),
            Expanded(
              child: ListView(
                children: [
                  if (!result.loading && result.tracks.isEmpty)
                    const ListTile(title: Text('暂无歌曲')),
                  for (final track in result.tracks)
                    ListTile(
                      title: Text(track.title),
                      subtitle: Text(
                        track.artists.map((a) => a.name).join(' / '),
                      ),
                      trailing: IconButton(
                        tooltip: '点歌',
                        icon: const Icon(Icons.add),
                        onPressed: busy
                            ? null
                            : () async {
                                setState(() {
                                  busy = true;
                                  error = null;
                                });
                                try {
                                  final hub = ref.read(roomHubProvider);
                                  final session = hub.session(widget.roomId);
                                  if (session == null) {
                                    throw const RoomOpException(
                                      'SESSION_CLOSED',
                                    );
                                  }
                                  await session.submit(
                                    hub.room(widget.roomId)?.needApproval ==
                                            true
                                        ? 'room.request-song'
                                        : 'room.queue.add',
                                    {
                                      'track': RoomTrack.fromTrack(track)
                                          .toJson(),
                                    },
                                  );
                                  if (context.mounted) Navigator.pop(context);
                                } on RoomOpException catch (e) {
                                  if (mounted) {
                                    setState(
                                      () => error = roomErrorText(e.code),
                                    );
                                  }
                                } catch (_) {
                                  if (mounted) {
                                    setState(() => error = '点歌失败，请重试');
                                  }
                                } finally {
                                  if (mounted) setState(() => busy = false);
                                }
                              },
                      ),
                    ),
                  if (result.hasMore)
                    TextButton(
                      onPressed: result.loading
                          ? null
                          : ref.read(roomSearchProvider.notifier).loadMore,
                      child: const Text('加载更多'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RoomSettingsPage extends ConsumerStatefulWidget {
  const RoomSettingsPage({super.key, required this.roomId});
  final String roomId;
  @override
  ConsumerState<RoomSettingsPage> createState() => _RoomSettingsPageState();
}

class _RoomSettingsPageState extends ConsumerState<RoomSettingsPage> {
  bool busy = false;
  String? error;
  @override
  Widget build(BuildContext context) {
    final room = ref.watch(roomHubProvider).room(widget.roomId);
    return Scaffold(
      key: const ValueKey('route-roomSettings'),
      appBar: AppBar(
        title: const Text('房间设置'),
        leading: IconButton(
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () =>
              routeBack(context, '/together/room/${widget.roomId}'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            title: const Text('房间名称'),
            subtitle: Text(room?.name ?? '房间不可用'),
          ),
          ListTile(
            title: const Text('房间 ID'),
            subtitle: SelectableText(widget.roomId),
          ),
          if (error != null) Text(error!),
          if (room != null)
            FilledButton.icon(
              icon: const Icon(Icons.logout),
              label: Text(room.isOwner ? '解散房间' : '退出房间'),
              onPressed: busy
                  ? null
                  : () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(room.isOwner ? '解散房间？' : '退出房间？'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('取消'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('确认'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed != true || !mounted) return;
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        final hub = ref.read(roomHubProvider.notifier);
                        if (room.isOwner) {
                          await hub.dissolve(room.id);
                        } else {
                          await hub.leaveRoom(room.id);
                        }
                        if (context.mounted) context.go('/together');
                      } on RoomOpException catch (e) {
                        if (mounted) {
                          setState(() => error = roomErrorText(e.code));
                        }
                      } finally {
                        if (mounted) setState(() => busy = false);
                      }
                    },
            ),
        ],
      ),
    );
  }
}
