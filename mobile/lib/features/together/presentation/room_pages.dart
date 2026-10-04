import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/together/room_protocol.dart' hide RoomMember;
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/together/application/room_invitation.dart';
import 'package:noramusic/features/together/presentation/room_invite_sheet.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/together/presentation/room_widgets.dart'
    hide RoomMemberStrip, RoomEmptyState;
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_playback.dart';
import 'package:noramusic/features/together/application/room_search.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/features/together/application/room_session.dart';
import 'package:noramusic/features/together/presentation/together_pages.dart'
    show roomErrorText;
import 'package:noramusic/routing/route_pages.dart' show routeBack;
import 'package:noramusic/features/together/presentation/enhanced_chat_tab.dart';
import 'package:noramusic/features/together/presentation/room_ui_components.dart';
import 'package:noramusic/features/together/presentation/room_entry_components.dart';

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
  String playbackPermission = 'owner_admin';
  String songRequestPolicy = 'approval';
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
            playbackPermission: playbackPermission,
            songRequestPolicy: songRequestPolicy,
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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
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
                      style: TextStyle(
                        fontSize: 11,
                        color: tokens.colors.textSecondary,
                      ),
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
                  style: TextStyle(
                    fontSize: 14,
                    color: tokens.colors.textPrimary,
                  ),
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
                    style: TextStyle(
                      fontSize: 11,
                      color: tokens.colors.textSecondary,
                    ),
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
                    color: tokens.colors.textPrimary,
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
                  DropdownButtonFormField<String>(
                    initialValue: playbackPermission,
                    decoration: const InputDecoration(
                      labelText: '播放控制',
                      prefixIcon: Icon(Icons.admin_panel_settings_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'owner_admin',
                        child: Text('房主 / 管理员'),
                      ),
                      DropdownMenuItem(value: 'all_members', child: Text('全员')),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(() {
                            if (value != null) playbackPermission = value;
                          }),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: songRequestPolicy,
                    decoration: const InputDecoration(
                      labelText: '成员点歌',
                      prefixIcon: Icon(Icons.playlist_add_check),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'approval', child: Text('需审批')),
                      DropdownMenuItem(value: 'direct', child: Text('直接加入队列')),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(() {
                            if (value != null) songRequestPolicy = value;
                          }),
                  ),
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
                    gradient: LinearGradient(
                      colors: [tokens.colors.accent, tokens.colors.accent],
                    ),
                    borderRadius: tokens.shape.rMd,
                  ),
                  child: NoraPrimaryButton(
                    key: const ValueKey('room-entry-submit'),
                    label: busy
                        ? '处理中'
                        : widget.create
                        ? '创建房间'
                        : '加入房间',
                    icon: widget.create ? Icons.add : Icons.login,
                    loading: busy,
                    fullWidth: true,
                    onPressed: busy || clipboardCall != null ? null : submit,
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
    final favKey = current?.track.key;
    final isFav =
        favKey != null &&
        ref.watch(
          playerProvider.select((state) => state.favorites.contains(favKey)),
        );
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
                    color: NoraThemeTokens.of(context).colors.textSecondary,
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
            padding: EdgeInsets.only(
              bottom: typing
                  ? 0
                  : 24 + MediaQuery.viewPaddingOf(context).bottom,
            ),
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
                        EnhancedRoomNowPlaying(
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
                          isFavorite: isFav,
                          onToggleFavorite: current == null
                              ? null
                              : () {
                                  HapticFeedback.lightImpact();
                                  ref
                                      .read(playerProvider.notifier)
                                      .toggleFav(
                                        current.track.key,
                                        track: current.track.toTrack(),
                                      );
                                },
                          status: follower == null
                              ? RoomSyncStatus(
                                  statusText: room.canControlPlayback
                                      ? '房主控制播放'
                                      : '跟随房间播放',
                                )
                              : ListenableBuilder(
                                  listenable: follower,
                                  builder: (context, _) => RoomSyncStatus(
                                    statusText:
                                        follower.error ??
                                        switch (follower.status) {
                                          LocalRoomPlaybackStatus.following =>
                                            '本机正在跟随',
                                          LocalRoomPlaybackStatus.resolving =>
                                            '本机等待播放资源',
                                          LocalRoomPlaybackStatus
                                              .blockedBySource =>
                                            '本机播放不可用',
                                          LocalRoomPlaybackStatus.offline =>
                                            '本机已暂停跟随',
                                        },
                                    hasError: follower.error != null,
                                    onRetry: follower.error != null
                                        ? follower.retry
                                        : null,
                                  ),
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                          child: Row(
                            children: [
                              const Text(
                                '成员',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${room.members.length} 位成员',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: NoraThemeTokens.of(context)
                                      .colors
                                      .textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        RoomMemberStrip(
                          members: [
                            for (final member in room.members)
                              RoomMember(
                                name: member.name,
                                color: member.color,
                                isOwner: member.role == '房主',
                                online: member.online,
                              ),
                          ],
                        ),
                      ],
                      if (!typing)
                        RoomActionBar(
                          expanded: expandedPlayer,
                          onToggleExpand: () =>
                              setState(() => expandedPlayer = !expandedPlayer),
                          enabled: enabled,
                          onAddSong: () => showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (_) => RoomAppearance(
                              child: RoomSongPicker(roomId: room.id),
                            ),
                          ),
                        ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: NoraThemeTokens.of(context).colors.danger
                                  .withValues(alpha: 0.08),
                              borderRadius: NoraThemeTokens.of(context)
                                  .shape
                                  .rMd,
                              border: Border.all(
                                color: NoraThemeTokens.of(context).colors.danger
                                    .withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  size: 16,
                                  color: NoraThemeTokens.of(context)
                                      .colors
                                      .danger,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    error!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: NoraThemeTokens.of(context)
                                          .colors
                                          .danger,
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => setState(() => error = null),
                                  child: Icon(
                                    Icons.close,
                                    size: 16,
                                    color: NoraThemeTokens.of(context)
                                        .colors
                                        .danger,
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
              body: Column(
                children: [
                  RoomSegmentedTabs(
                    items: [
                      ('队列', room.queue.length, false),
                      ('审批', room.requests.length, true),
                      ('聊天', 0, false),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        ListView(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          children: [
                            if (room.queue.isEmpty)
                              RoomEmptyState(
                                icon: Icons.queue_music,
                                title: '队列还是空的',
                                description: '点几首歌，和成员一起听',
                                action: RoomGradientPillButton(
                                  icon: Icons.add,
                                  label: '点歌',
                                  enabled: enabled,
                                  onTap: () => showModalBottomSheet<void>(
                                    context: context,
                                    isScrollControlled: true,
                                    useSafeArea: true,
                                    builder: (_) => RoomAppearance(
                                      child: RoomSongPicker(roomId: room.id),
                                    ),
                                  ),
                                ),
                              ),
                            for (var i = 0; i < room.queue.length; i++)
                              QueueTrackCard(
                                track: QueueTrack(
                                  title: room.queue[i].track.title,
                                  artist: room.queue[i].track.artist,
                                  requestedBy: room.queue[i].requestedBy,
                                  coverUrl: snapshot?.queue
                                      .where(
                                        (item) =>
                                            item.roomItemId == room.queue[i].id,
                                      )
                                      .firstOrNull
                                      ?.track
                                      .coverUrl,
                                ),
                                isPlaying:
                                    room.queue[i].id == current?.roomItemId,
                                canOperate:
                                    enabled &&
                                    (room.canControlPlayback ||
                                        room.queue[i].requestedBy == '我'),
                                onTap: control
                                    ? () => run(
                                        () => command('room.play', {
                                          'roomItemId': room.queue[i].id,
                                          'positionMs': 0,
                                        }),
                                      )
                                    : null,
                                onMenu: () => _showQueueItemMenu(room, i),
                              ),
                          ],
                        ),
                        ListView(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          children: [
                            if (room.requests.isEmpty)
                              const RoomEmptyState(
                                icon: Icons.playlist_add_check,
                                title: '暂无待审批的点歌申请',
                                description: '成员点歌后会出现在这里，由房主审批',
                              ),
                            for (final request in room.requests)
                              ApprovalRequestCard(
                                track: QueueTrack(
                                  title: request.track.title,
                                  artist: request.track.artist,
                                  requestedBy: request.requestedBy,
                                  coverUrl: snapshot?.requests
                                      .where(
                                        (item) => item.requestId == request.id,
                                      )
                                      .firstOrNull
                                      ?.track
                                      .coverUrl,
                                ),
                                requestedBy: request.requestedBy,
                                isOwner: room.canControlPlayback,
                                onApprove: () => run(
                                  () => command('room.request-review', {
                                    'requestId': request.id,
                                    'approve': true,
                                  }),
                                ),
                                onReject: () => run(
                                  () => command('room.request-review', {
                                    'requestId': request.id,
                                    'approve': false,
                                  }),
                                ),
                              ),
                          ],
                        ),
                        EnhancedChatTab(
                          roomId: widget.roomId,
                          enabled: enabled,
                          onSendMessage: (type, payload) => run(() async {
                            await command(type, payload);
                          }),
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

  void _showQueueItemMenu(LiveRoom room, int i) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (_) => RoomAppearance(
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (room.canControlPlayback && i > 0)
                ListTile(
                  leading: const Icon(Icons.arrow_upward),
                  title: const Text('上移'),
                  onTap: () {
                    Navigator.pop(context);
                    run(
                      () => command('room.queue.move', {
                        'roomItemId': room.queue[i].id,
                        'afterItemId': i < 2 ? null : room.queue[i - 2].id,
                      }),
                    );
                  },
                ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('移除歌曲'),
                onTap: () {
                  Navigator.pop(context);
                  run(
                    () => command('room.queue.remove', {
                      'roomItemId': room.queue[i].id,
                    }),
                  );
                },
              ),
            ],
          ),
        ),
      ),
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
  String? source;
  String? busyKey;
  String? error;

  @override
  void initState() {
    super.initState();
    query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> _addTrack(Track track) async {
    if (busyKey != null) return;
    setState(() {
      busyKey = track.key.toString();
      error = null;
    });
    try {
      final hub = ref.read(roomHubProvider);
      final session = hub.session(widget.roomId);
      if (session == null) {
        throw const RoomOpException('SESSION_CLOSED');
      }
      final needApproval = hub.room(widget.roomId)?.needApproval == true;
      await session.submit(
        needApproval ? 'room.request-song' : 'room.queue.add',
        {'track': RoomTrack.fromTrack(track).toJson()},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(needApproval ? '已提交点歌申请，等待房主审批' : '已加入共享队列'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 1),
          ),
        );
      }
    } on RoomOpException catch (e) {
      if (mounted) setState(() => error = roomErrorText(e.code));
    } catch (_) {
      if (mounted) setState(() => error = '点歌失败，请重试');
    } finally {
      if (mounted) setState(() => busyKey = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final result = ref.watch(roomSearchProvider);
    final defaultPlatform = ref.watch(
      settingsProvider.select((settings) => settings.defaultPlatform),
    );
    final selectedSource =
        source ?? (defaultPlatform == 'agg' ? 'all' : defaultPlatform);
    final needApproval =
        ref.watch(roomHubProvider).room(widget.roomId)?.needApproval == true;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .85,
      child: Column(
        children: [
          // 顶部抓手
          const SizedBox(height: 8),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: tokens.colors.hairline,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // 标题栏
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 12, 4),
            child: Row(
              children: [
                Text(
                  '点歌',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                const Spacer(),
                Material(
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  color: tokens.colors.surfaceVariant.withValues(alpha: 0.6),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.pop(context),
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Icon(
                        Icons.close,
                        size: 17,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 搜索框
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: tokens.colors.surfaceVariant.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: tokens.colors.hairline),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.search,
                    size: 18,
                    color: tokens.colors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: query,
                      cursorColor: tokens.colors.accent,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: tokens.colors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: '搜索歌曲或歌手',
                        hintStyle: TextStyle(
                          fontSize: 13.5,
                          color: tokens.colors.textSecondary,
                        ),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                        ),
                      ),
                      onChanged: (value) => ref
                          .read(roomSearchProvider.notifier)
                          .search(value, selectedSource),
                    ),
                  ),
                  if (query.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        query.clear();
                        ref
                            .read(roomSearchProvider.notifier)
                            .search('', selectedSource);
                      },
                      child: Icon(
                        Icons.cancel,
                        size: 16,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ),

          // 音源选择
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              itemCount: catalogSearchSources.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final (code, label) = catalogSearchSources[index];
                final selected = code == selectedSource;
                return GestureDetector(
                  onTap: () {
                    setState(() => source = code);
                    ref
                        .read(roomSearchProvider.notifier)
                        .search(query.text, code);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? tokens.colors.accent.withValues(alpha: 0.12)
                          : tokens.colors.surfaceVariant.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected
                            ? tokens.colors.accent.withValues(alpha: 0.4)
                            : tokens.colors.hairline,
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? tokens.colors.accent
                            : tokens.colors.textSecondary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 15,
                    color: tokens.colors.danger,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      error!,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.colors.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 8),
          Divider(height: 1, color: tokens.colors.hairline),

          // 搜索结果
          Expanded(child: _buildResults(tokens, result)),

          // 底部提示
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: tokens.colors.hairline)),
            ),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SafeArea(
              top: false,
              child: Text(
                needApproval ? '点歌后将由房主审批加入队列' : '点歌后直接加入共享队列',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: tokens.colors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResults(NoraThemeTokens tokens, RoomSearchState result) {
    if (result.loading && result.tracks.isEmpty) {
      return const Center(
        child: SizedBox.square(
          dimension: 26,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }
    if (result.tracks.isEmpty) {
      final searching = query.text.trim().isNotEmpty;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.colors.accent.withValues(alpha: 0.08),
              ),
              child: Icon(
                searching ? Icons.search_off : Icons.music_note_outlined,
                size: 26,
                color: tokens.colors.accent,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              result.error != null
                  ? result.error!
                  : searching
                  ? '没有找到相关歌曲'
                  : '输入歌曲或歌手名称开始搜索',
              style: TextStyle(
                fontSize: 13,
                color: tokens.colors.textSecondary,
              ),
            ),
            if (result.error != null) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => ref
                    .read(roomSearchProvider.notifier)
                    .search(query.text, source ?? 'all'),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('重试'),
              ),
            ],
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      children: [
        for (final track in result.tracks) _buildTrackRow(tokens, track),
        if (result.error != null)
          Center(
            child: TextButton.icon(
              onPressed: ref.read(roomSearchProvider.notifier).loadMore,
              icon: const Icon(Icons.refresh, size: 16),
              label: Text(result.error!),
            ),
          )
        else if (result.hasMore)
          Center(
            child: result.loading
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : TextButton(
                    onPressed: ref.read(roomSearchProvider.notifier).loadMore,
                    child: const Text('加载更多'),
                  ),
          ),
      ],
    );
  }

  Widget _buildTrackRow(NoraThemeTokens tokens, Track track) {
    final key = track.key.toString();
    final adding = busyKey == key;
    return InkWell(
      onTap: () => _addTrack(track),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Row(
          children: [
            RoomArtwork(size: 44, url: track.coverUrl?.toString()),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${track.artists.map((a) => a.name).join(' / ')} · ${SourceChip.nameOf(track.key.sourceCode.value)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (adding)
              const SizedBox.square(
                dimension: 30,
                child: Padding(
                  padding: EdgeInsets.all(5),
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              )
            else
              Material(
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                color: Colors.transparent,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _addTrack(track),
                  child: Ink(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [tokens.colors.accent, tokens.colors.accent],
                      ),
                    ),
                    child: const Icon(Icons.add, size: 16, color: Colors.white),
                  ),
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

  Future<void> _transferOwner(LiveRoom room) async {
    final candidates = room.members
        .where(
          (member) => member.userId.isNotEmpty && !member.role.contains('房主'),
        )
        .toList();
    if (candidates.isEmpty) return;
    final target = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('选择新房主'),
        children: [
          for (final member in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, member.userId),
              child: Text(member.name),
            ),
        ],
      ),
    );
    if (target == null || !mounted) return;
    final selected = candidates.firstWhere((member) => member.userId == target);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('转让房主？'),
        content: Text('确定将房主转让给${selected.name}吗？转让后你将成为普通成员。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认转让'),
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
      await ref.read(roomHubProvider.notifier).transferOwner(room.id, target);
    } on RoomOpException catch (e) {
      if (mounted) setState(() => error = roomErrorText(e.code));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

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
          if (room?.isOwner == true && room!.members.length > 1)
            OutlinedButton.icon(
              icon: const Icon(Icons.swap_horiz),
              label: const Text('转让房主'),
              onPressed: busy ? null : () => _transferOwner(room),
            ),
          if (error != null) Text(error!),
          if (room != null)
            FilledButton.icon(
              icon: const Icon(Icons.logout),
              label: const Text('退出房间'),
              onPressed: busy
                  ? null
                  : () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('退出房间？'),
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
                        await hub.leaveRoom(room.id);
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
