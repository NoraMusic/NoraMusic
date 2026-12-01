import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/together/room_protocol.dart' hide RoomMember;
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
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
import 'package:noramusic/features/together/presentation/room_library_song_list.dart';
import 'package:noramusic/features/together/application/room_song_metadata.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';

/// 一起听房间入口页：根据 [create] 分支为「创建房间」或「加入房间」两种表单模式。
class RoomEntryPage extends ConsumerStatefulWidget {
  /// 创建入口页；[create] 为 true 表示创建房间模式，false 表示加入房间模式。
  const RoomEntryPage({super.key, required this.create});

  /// 是否以创建房间模式展示表单。
  final bool create;
  @override
  ConsumerState<RoomEntryPage> createState() => _RoomEntryPageState();
}

/// 入口页状态：管理房间名/口令输入、双人房间开关、播放权限与点歌策略选择，
/// 以及提交与剪贴板粘贴期间的忙碌态和错误提示。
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

  /// 页面销毁时若仍处于提交中，取消进行中的进入房间请求，并释放剪贴板调用与控制器。
  @override
  void dispose() {
    if (busy) ref.read(roomHubProvider.notifier).cancelEntry();
    clipboardCall?.cancel();
    name.dispose();
    code.dispose();
    super.dispose();
  }

  /// 提交表单：加入模式下先尝试把输入解析为邀请内容（提取房间 ID 与口令），
  /// 失败则提示邀请错误；随后经 roomHub 创建或加入房间，成功后以当前房间 ID
  /// 替换路由进入房间主页。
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

  /// 从剪贴板读取并解析邀请内容：用带超时的 ServiceCall 防止剪贴板阻塞；
  /// 等待期间若用户已改动房间名/口令输入，则丢弃解析结果以免覆盖手动输入。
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
        body: NoraPageBackdrop(
          child: ImmersiveGlassAppBar(
            header: NoraGlassToolbar(
              title: widget.create ? '创建房间' : '加入房间',
              onBack: () => routeBack(context, '/together'),
            ),
            bodyBuilder: (topPadding) => Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    topPadding,
                    18,
                    typing ? 24 : 176,
                  ),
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
                          DropdownMenuItem(
                            value: 'all_members',
                            child: Text('全员'),
                          ),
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
                          DropdownMenuItem(
                            value: 'approval',
                            child: Text('需审批'),
                          ),
                          DropdownMenuItem(
                            value: 'direct',
                            child: Text('直接加入队列'),
                          ),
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
                        onPressed: busy || clipboardCall != null
                            ? null
                            : submit,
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
        ),
      ),
    );
  }
}

/// 最近房间页：展示 roomHub 持久化的历史房间记录，支持重新进入与移除记录。
class RecentRoomsPage extends ConsumerWidget {
  /// 创建最近房间列表页。
  const RecentRoomsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hub = ref.watch(roomHubProvider);
    final rooms = hub.recentRefs;
    final ready = ref.read(roomHubProvider.notifier).recentsReady;
    return Scaffold(
      key: const ValueKey('route-recentRooms'),
      body: NoraPageBackdrop(
        child: ImmersiveGlassAppBar(
          header: NoraGlassToolbar(
            title: '最近房间',
            onBack: () => routeBack(context, '/together'),
          ),
          bodyBuilder: (topPadding) => CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: topPadding)),
              FutureBuilder<void>(
                future: ready,
                builder: (context, snapshot) => NoraSkeletonTransition.sliver(
                  loading:
                      rooms.isEmpty &&
                      hub.storageError == null &&
                      snapshot.connectionState != ConnectionState.done,
                  skeleton: const SliverToBoxAdapter(
                    child: SettingsListSkeleton(),
                  ),
                  child: hub.storageError != null || rooms.isEmpty
                      ? SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: hub.storageError == null
                                ? const Text('暂无最近房间')
                                : TextButton.icon(
                                    onPressed: () async {
                                      try {
                                        await ref
                                            .read(roomHubProvider.notifier)
                                            .retryRecentSave();
                                      } catch (_) {
                                        /* 保留失败提示，便于用户再次点击重试。 */
                                      }
                                    },
                                    icon: const Icon(Icons.refresh),
                                    label: Text(hub.storageError!),
                                  ),
                          ),
                        )
                      : SliverList.builder(
                          itemCount: rooms.length,
                          itemBuilder: (context, index) {
                            final room = rooms[index];
                            return ListTile(
                              leading: const Icon(Icons.headphones),
                              title: Text(room.name),
                              subtitle: Text(room.roomId),
                              onTap: () =>
                                  context.push('/together/room/${room.roomId}'),
                              trailing: IconButton(
                                tooltip: '移除记录',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => ref
                                    .read(roomHubProvider.notifier)
                                    .removeRecent(room.roomId),
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 房间主页：展示共享队列、播放状态、成员与聊天，并提供点歌、切歌等房间操作入口。
class RoomPage extends ConsumerStatefulWidget {
  /// 创建房间主页；[roomId] 指定要展示的房间，[onBack] 自定义返回行为。
  const RoomPage({super.key, required this.roomId, required this.onBack});

  /// 本页面对应的房间 ID。
  final String roomId;

  /// 点击返回按钮时执行的动作（由路由方决定退出方式）。
  final VoidCallback onBack;
  @override
  ConsumerState<RoomPage> createState() => _RoomPageState();
}

/// 房间主页状态。页面分区：顶部连接状态提示条、可折叠的正在播放大卡与成员横条、
/// 操作栏与错误横幅、三页签内容区（队列 / 点歌审批 / 聊天）；所有房间操作经 [run]
/// 串行化提交并统一展示错误。
class _RoomPageState extends ConsumerState<RoomPage> {
  final chat = TextEditingController();
  String? error;
  bool busy = false;
  Timer? ticker;
  String? messageId;
  String? messageText;
  bool expandedPlayer = true;
  final Map<String, Track> _catalogArtworkTracks = {};

  /// 为房间封面解析复用稳定的 Track 实例。房间页每秒刷新播放进度，若每次都从
  /// RoomTrack 新建对象，目录封面 provider 会被当成不同请求反复取消，导致封面一直
  /// 停留在占位图。
  Track _catalogTrackForArtwork(RoomTrack roomTrack) {
    final next = roomTrack.toTrack();
    final previous = _catalogArtworkTracks[roomTrack.key];
    if (previous != null &&
        previous.title == next.title &&
        previous.artists.map((artist) => artist.name).join('\u0000') ==
            next.artists.map((artist) => artist.name).join('\u0000') &&
        previous.duration == next.duration &&
        previous.coverUrl == next.coverUrl) {
      return previous;
    }
    _catalogArtworkTracks[roomTrack.key] = next;
    return next;
  }

  Track? _catalogTrackForArtworkNullable(RoomTrack? roomTrack) =>
      roomTrack == null ? null : _catalogTrackForArtwork(roomTrack);

  /// 启动每秒心跳：仅在播放中定时重建，让进度条等时间派生 UI 随服务器时间推进。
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

  /// 本页面房间的当前会话实例；用 read 而非 watch，调用处各自负责监听所需状态。
  RoomSession? get session => ref.read(roomHubProvider).session(widget.roomId);

  /// 统一的房间操作执行器：串行化提交（busy 时直接忽略），捕获房间异常码并转为
  /// 页面级错误提示。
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

  /// 向当前会话提交一条房间命令（如 room.play / room.seek）；会话已关闭时抛出
  /// SESSION_CLOSED 交由 [run] 展示。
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
      return Scaffold(
        body: NoraPageBackdrop(
          child: ImmersiveGlassAppBar(
            header: NoraGlassToolbar(title: '房间不可用', onBack: widget.onBack),
            bodyBuilder: (_) => const SizedBox.expand(),
          ),
        ),
      );
    }
    final snapshot = currentSession.snapshot;
    final waitingForSnapshot =
        snapshot == null &&
        !room.roomClosed &&
        room.connection != RoomConnectionStatus.closed;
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
          body: NoraPageBackdrop(
            child: ImmersiveGlassAppBar(
              toolbarHeight: NoraGlassToolbar.heightOf(
                context,
                hasSubtitle: true,
              ),
              header: NoraGlassToolbar(
                title: room.name,
                subtitle: room.isDuo ? '双人房' : '多人房',
                onBack: widget.onBack,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: NoraTokens.of(context).space.xs,
                  children: [
                    NoraGlassIconButton(
                      tooltip: '邀请好友',
                      icon: Icons.share_outlined,
                      minTapSize: kMinInteractiveDimension,
                      onTap: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        backgroundColor: Colors.transparent,
                        elevation: 0,
                        barrierColor: noraGlassBarrierColor(
                          NoraThemeTokens.of(context),
                        ),
                        sheetAnimationStyle: noraSheetAnimationStyle(context),
                        builder: (_) => Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                          child: NoraLiquidGlassSurface(
                            intensity: GlassIntensity.heavy,
                            borderRadius: BorderRadius.circular(28),
                            floatingShadow: true,
                            excludeFromBatch: true,
                            child: Material(
                              type: MaterialType.transparency,
                              child: RoomAppearance(
                                child: RoomInviteSheet(roomId: room.id),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    NoraGlassIconButton(
                      tooltip: '房间设置',
                      icon: Icons.settings_outlined,
                      minTapSize: kMinInteractiveDimension,
                      onTap: () =>
                          context.push('/together/room/${room.id}/settings'),
                    ),
                  ],
                ),
              ),
              bodyBuilder: (topPadding) => Padding(
                padding: EdgeInsets.only(
                  bottom: typing
                      ? 0
                      : 24 + MediaQuery.viewPaddingOf(context).bottom,
                ),
                child: LayoutBuilder(
                  builder: (context, viewport) => NestedScrollView(
                    headerSliverBuilder: (context, _) => [
                      SliverToBoxAdapter(child: SizedBox(height: topPadding)),
                      SliverToBoxAdapter(
                        child: Column(
                          children: [
                            if (room.roomClosed)
                              const ListTile(title: Text('房间已关闭')),
                            if (room.connection != RoomConnectionStatus.online)
                              ListTile(
                                title: Text(
                                  room.connection == RoomConnectionStatus.closed
                                      ? roomErrorText(room.lastErrorCode)
                                      : '正在连接房间',
                                ),
                                trailing:
                                    room.connection ==
                                        RoomConnectionStatus.closed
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
                            if (!typing && expandedPlayer && waitingForSnapshot)
                              Padding(
                                padding: NoraThemeTokens.of(context)
                                    .space
                                    .contentPadding,
                                child: const CardListSkeleton(
                                  rowCount: 1,
                                  actionCount: 1,
                                ),
                              )
                            else if (!typing && expandedPlayer) ...[
                              EnhancedRoomNowPlaying(
                                title: current?.track.title ?? '共享队列暂无播放',
                                artist:
                                    current?.track.artistNames.join(' / ') ??
                                    '等待第一首歌',
                                coverUrl: current?.track.coverUrl,
                                coverImage: current == null
                                    ? null
                                    : catalogTrackCover(
                                        ref,
                                        _catalogTrackForArtwork(current.track),
                                        preferResolved: true,
                                      ),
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
                                          room.playing
                                              ? 'room.pause'
                                              : 'room.play',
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
                                onSeek:
                                    control && current != null && duration > 0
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
                                              track: _catalogTrackForArtwork(
                                                current.track,
                                              ),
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
                                          hasError: follower.error != null,
                                          onRetry: follower.error != null
                                              ? follower.retry
                                              : null,
                                        ),
                                      ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  16,
                                  18,
                                  0,
                                ),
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
                                onToggleExpand: () => setState(
                                  () => expandedPlayer = !expandedPlayer,
                                ),
                                enabled: enabled,
                                onAddSong: () => showModalBottomSheet<void>(
                                  context: context,
                                  isScrollControlled: true,
                                  useSafeArea: true,
                                  backgroundColor: Colors.transparent,
                                  elevation: 0,
                                  barrierColor: noraGlassBarrierColor(
                                    NoraThemeTokens.of(context),
                                  ),
                                  sheetAnimationStyle: noraSheetAnimationStyle(
                                    context,
                                  ),
                                  builder: (_) => Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      8,
                                      0,
                                      8,
                                      8,
                                    ),
                                    child: NoraLiquidGlassSurface(
                                      intensity: GlassIntensity.heavy,
                                      borderRadius: BorderRadius.circular(28),
                                      floatingShadow: true,
                                      excludeFromBatch: true,
                                      child: Material(
                                        type: MaterialType.transparency,
                                        child: RoomAppearance(
                                          child: RoomSongPicker(
                                            roomId: room.id,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  8,
                                  18,
                                  0,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: NoraThemeTokens.of(context)
                                        .colors
                                        .danger
                                        .withValues(alpha: 0.08),
                                    borderRadius: NoraThemeTokens.of(context)
                                        .shape
                                        .rMd,
                                    border: Border.all(
                                      color: NoraThemeTokens.of(context)
                                          .colors
                                          .danger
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
                                        onTap: () =>
                                            setState(() => error = null),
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
                    body: LayoutBuilder(
                      builder: (context, available) {
                        // 折叠房间信息时，标签栏和聊天输入区仍留在顶栏下方。
                        final bodyTop =
                            viewport.maxHeight - available.maxHeight;
                        final clearance = (topPadding - bodyTop).clamp(
                          0.0,
                          topPadding,
                        );
                        return Padding(
                          padding: EdgeInsets.only(top: clearance),
                          child: Column(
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
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      children: [
                                        if (waitingForSnapshot)
                                          const SettingsListSkeleton(
                                            circle: true,
                                          )
                                        else if (room.queue.isEmpty)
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
                                                backgroundColor:
                                                    Colors.transparent,
                                                elevation: 0,
                                                barrierColor:
                                                    noraGlassBarrierColor(
                                                      NoraThemeTokens.of(
                                                        context,
                                                      ),
                                                    ),
                                                sheetAnimationStyle:
                                                    noraSheetAnimationStyle(
                                                      context,
                                                    ),
                                                builder: (_) => Padding(
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                        8,
                                                        0,
                                                        8,
                                                        8,
                                                      ),
                                                  child: NoraLiquidGlassSurface(
                                                    intensity:
                                                        GlassIntensity.heavy,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          28,
                                                        ),
                                                    floatingShadow: true,
                                                    excludeFromBatch: true,
                                                    child: Material(
                                                      type: MaterialType
                                                          .transparency,
                                                      child: RoomAppearance(
                                                        child: RoomSongPicker(
                                                          roomId: room.id,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        for (
                                          var i = 0;
                                          i < room.queue.length;
                                          i++
                                        )
                                          QueueTrackCard(
                                            track: QueueTrack(
                                              title: room.queue[i].track.title,
                                              artist:
                                                  room.queue[i].track.artist,
                                              requestedBy:
                                                  room.queue[i].requestedBy,
                                              coverUrl: snapshot?.queue
                                                  .where(
                                                    (item) =>
                                                        item.roomItemId ==
                                                        room.queue[i].id,
                                                  )
                                                  .firstOrNull
                                                  ?.track
                                                  .coverUrl,
                                              catalogTrack:
                                                  _catalogTrackForArtworkNullable(
                                                    snapshot?.queue
                                                            .where(
                                                              (item) =>
                                                                  item.roomItemId ==
                                                                  room
                                                                      .queue[i]
                                                                      .id,
                                                            )
                                                            .firstOrNull
                                                            ?.track ??
                                                        room.queue[i].track
                                                            .toWire(),
                                                  ),
                                            ),
                                            isPlaying:
                                                room.queue[i].id ==
                                                current?.roomItemId,
                                            canOperate:
                                                enabled &&
                                                (room.canControlPlayback ||
                                                    room.queue[i].requestedBy ==
                                                        '我'),
                                            onTap: control
                                                ? () => run(
                                                    () => command('room.play', {
                                                      'roomItemId':
                                                          room.queue[i].id,
                                                      'positionMs': 0,
                                                    }),
                                                  )
                                                : null,
                                            onMenu: () =>
                                                _showQueueItemMenu(room, i),
                                          ),
                                      ],
                                    ),
                                    ListView(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      children: [
                                        if (waitingForSnapshot)
                                          const SettingsListSkeleton(
                                            circle: true,
                                          )
                                        else if (room.requests.isEmpty)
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
                                                    (item) =>
                                                        item.requestId ==
                                                        request.id,
                                                  )
                                                  .firstOrNull
                                                  ?.track
                                                  .coverUrl,
                                              catalogTrack:
                                                  _catalogTrackForArtworkNullable(
                                                    snapshot?.requests
                                                            .where(
                                                              (item) =>
                                                                  item.requestId ==
                                                                  request.id,
                                                            )
                                                            .firstOrNull
                                                            ?.track ??
                                                        request.track.toWire(),
                                                  ),
                                            ),
                                            requestedBy: request.requestedBy,
                                            isOwner: room.canControlPlayback,
                                            onApprove: () => run(
                                              () => command(
                                                'room.request-review',
                                                {
                                                  'requestId': request.id,
                                                  'approve': true,
                                                },
                                              ),
                                            ),
                                            onReject: () => run(
                                              () => command(
                                                'room.request-review',
                                                {
                                                  'requestId': request.id,
                                                  'approve': false,
                                                },
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    EnhancedChatTab(
                                      roomId: widget.roomId,
                                      enabled: enabled,
                                      loadingMessages: waitingForSnapshot,
                                      onSendMessage: (type, payload) =>
                                          run(() async {
                                            await command(type, payload);
                                          }),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 按 delta 在队列中前后跳曲（对队列长度取模实现首尾循环），通过 room.play
  /// 定位到目标条目开头播放。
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

  /// 队列条目的操作弹层：按权限与位置提供上移（room.queue.move 以“前两条之后”
  /// 为插入锚点，i<2 时置空表示移到队首）与移除歌曲。
  void _showQueueItemMenu(LiveRoom room, int i) {
    showNoraSheet<void>(
      context,
      child: RoomAppearance(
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
    );
  }
}

/// 点歌弹层页：搜索本地曲库/平台音源并把选中的歌曲加入指定房间的共享队列。
class RoomSongPicker extends ConsumerStatefulWidget {
  /// 创建点歌弹层；[roomId] 为要加入歌曲的房间。
  const RoomSongPicker({super.key, required this.roomId});

  /// 目标房间 ID。
  final String roomId;
  @override
  ConsumerState<RoomSongPicker> createState() => _RoomSongPickerState();
}

/// 点歌弹层状态：搜索输入、音源切换、逐条添加的忙碌标记与错误提示。
class _RoomSongPickerState extends ConsumerState<RoomSongPicker> {
  final query = TextEditingController();
  int songSource = 0;
  String? source;
  String? busyKey;
  String? error;
  String? feedback;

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

  /// 把歌曲提交到房间：按房间点歌策略分流——需审批时发 room.request-song 走
  /// 审批流程，否则直接 room.queue.add 入队；期间用 busyKey 锁定该条避免重复提交。
  Future<void> _addTrack(Track track) async {
    if (busyKey != null) return;
    final cancellation = CancellationSignal();
    setState(() {
      busyKey = track.key.toString();
      error = null;
      feedback = null;
    });
    try {
      final hub = ref.read(roomHubProvider);
      final session = hub.session(widget.roomId);
      if (session == null) {
        throw const RoomOpException('SESSION_CLOSED');
      }
      final needApproval = hub.room(widget.roomId)?.needApproval == true;
      final refreshed = await ref
          .read(roomSongMetadataProvider)
          .refresh(
            track,
            scope: RequestScope(
              requestId: 'room-song-${track.key}',
              generation: 0,
              deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
              cancellation: cancellation,
              forceRefresh: true,
            ),
          )
          .timeout(const Duration(seconds: 15), onTimeout: () => track);
      if (!mounted) return;
      await session.submit(
        needApproval ? 'room.request-song' : 'room.queue.add',
        {'track': RoomTrack.fromTrack(refreshed).toJson()},
      );
      if (mounted) {
        final message = needApproval ? '已提交点歌申请，等待房主审批' : '已加入队列';
        setState(() => feedback = message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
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
      cancellation.cancel();
      if (mounted) setState(() => busyKey = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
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
            padding: tokens.space.pageInsets,
            child: SizedBox(
              height: tokens.heights.touchTarget,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: 3,
                separatorBuilder: (_, _) => SizedBox(width: tokens.space.sm),
                itemBuilder: (_, index) {
                  final labels = ['搜索歌曲', '我的收藏', '我的歌单'];
                  return ChoiceChip(
                    label: Text(labels[index]),
                    selected: songSource == index,
                    onSelected: (_) {
                      setState(() {
                        songSource = index;
                        query.clear();
                      });
                      ref
                          .read(roomSearchProvider.notifier)
                          .search('', selectedSource);
                    },
                  );
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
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
                        hintText: songSource == 0
                            ? '搜索歌曲或歌手'
                            : songSource == 1
                            ? '筛选收藏的歌曲或歌手'
                            : '筛选歌单、歌曲或歌手',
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
                      onChanged: (value) {
                        if (songSource == 0) {
                          ref
                              .read(roomSearchProvider.notifier)
                              .search(value, selectedSource);
                        }
                      },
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
          if (songSource == 0)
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
                            : tokens.colors.surfaceVariant.withValues(
                                alpha: 0.6,
                              ),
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

          if (feedback != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 16,
                    color: tokens.colors.accent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      feedback!,
                      style: tokens.typo.caption.copyWith(
                        color: tokens.colors.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 8),
          Divider(height: 1, color: tokens.colors.hairline),

          // 搜索结果
          Expanded(
            child: songSource == 0
                ? _buildResults(tokens, result)
                : RoomLibrarySongList(
                    favorites: songSource == 1,
                    query: query.text,
                    trackBuilder: (track) => _buildTrackRow(tokens, track),
                    onResetQuery: query.clear,
                  ),
          ),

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

  /// 搜索结果区：首屏骨架、空结果引导（区分搜索出错/无结果/未输入），
  /// 列表尾部提供分页“加载更多”或加载失败重试入口。
  Widget _buildResults(NoraThemeTokens tokens, RoomSearchState result) {
    return NoraSkeletonTransition(
      loading: result.loading && result.tracks.isEmpty,
      skeleton: ListView(
        padding: EdgeInsets.symmetric(vertical: tokens.space.xs),
        children: [
          SettingsListSkeleton(
            rowCount: 5,
            leadingSize: tokens.heights.touchTarget,
          ),
        ],
      ),
      child: _buildResultContent(tokens, result),
    );
  }

  Widget _buildResultContent(NoraThemeTokens tokens, RoomSearchState result) {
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

  /// 单条搜索结果行：整行与右侧加号均可点歌，busyKey 命中该曲时显示加载圈。
  Widget _buildTrackRow(NoraThemeTokens tokens, Track track) {
    final adding = busyKey == track.key.toString();
    final unavailable = {'local', 'demo'}.contains(track.key.sourceCode.value);
    final enabled = busyKey == null && !unavailable;
    return ListTile(
      contentPadding: tokens.space.pageInsets,
      leading: CoverImage(
        semanticLabel: '${track.title} 封面',
        size: tokens.heights.touchTarget,
        image: catalogTrackCover(ref, track, preferResolved: true),
        shimmerWhileLoading: true,
      ),
      title: Text(track.title, style: tokens.typo.bodyStrong),
      subtitle: Text(
        unavailable
            ? '本地歌曲暂不支持一起听'
            : '${track.artists.map((a) => a.name).join(' / ')} · ${SourceChip.nameOf(track.key.sourceCode.value)}',
        style: tokens.typo.caption.copyWith(color: tokens.colors.textSecondary),
      ),
      onTap: enabled ? () => _addTrack(track) : null,
      trailing: adding
          ? SizedBox.square(
              dimension: tokens.heights.iconLg,
              child: const CircularProgressIndicator(strokeWidth: 2.5),
            )
          : IconButton(
              tooltip: unavailable ? '本地歌曲暂不支持一起听' : '点歌：${track.title}',
              onPressed: enabled ? () => _addTrack(track) : null,
              icon: Icon(unavailable ? Icons.block : Icons.add_circle_outline),
              color: tokens.colors.accent,
            ),
    );
  }
}

/// 房间设置页：查看房间信息，支持转让房主与退出房间。
class RoomSettingsPage extends ConsumerStatefulWidget {
  /// 创建房间设置页；[roomId] 为要设置的房间。
  const RoomSettingsPage({super.key, required this.roomId});

  /// 目标房间 ID。
  final String roomId;
  @override
  ConsumerState<RoomSettingsPage> createState() => _RoomSettingsPageState();
}

/// 房间设置页状态：转让/退出操作的忙碌标记与错误提示。
class _RoomSettingsPageState extends ConsumerState<RoomSettingsPage> {
  bool busy = false;
  String? error;

  /// 转让房主：候选人取“有 userId 且当前不是房主”的成员，先选人、再二次确认，
  /// 两步任一取消即中止；确认后经 roomHub 提交移交，自己降为普通成员。
  Future<void> _transferOwner(LiveRoom room) async {
    final candidates = room.members
        .where(
          (member) => member.userId.isNotEmpty && !member.role.contains('房主'),
        )
        .toList();
    if (candidates.isEmpty) return;
    final target = await showDialog<String>(
      context: context,
      builder: (context) => NoraGlassSimpleDialog(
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
      builder: (context) => NoraGlassDialog(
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
      body: NoraPageBackdrop(
        child: ImmersiveGlassAppBar(
          header: NoraGlassToolbar(
            title: '房间设置',
            onBack: () => routeBack(context, '/together/room/${widget.roomId}'),
          ),
          bodyBuilder: (topPadding) => ListView(
            padding: EdgeInsets.fromLTRB(16, topPadding, 16, 16),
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
                            builder: (context) => NoraGlassDialog(
                              title: const Text('退出房间？'),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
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
        ),
      ),
    );
  }
}
