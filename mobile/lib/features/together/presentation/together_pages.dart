import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/together/application/room_demo.dart';
import 'package:noramusic/routing/route_ids.dart';

class TogetherPage extends ConsumerWidget {
  const TogetherPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(roomDemoProvider);
    return _TogetherScaffold(
      key: const ValueKey('route-together'),
      child: !kDebugMode
          ? const EmptyState(title: '一起听暂不可用', description: '云房间和实时同步将在后续版本接入。')
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
              children: [
                const PageHead(
                  '一起听',
                  sub: '和朋友实时同步听歌',
                  trailing: NoraBadge('Beta'),
                ),
                const _DemoNotice(),
                const SizedBox(height: 12),
                _HeroPanel(
                  onCreate: () => context.push('/together/create'),
                  onJoin: () => context.push('/together/join'),
                ),
                const SizedBox(height: 24),
                SectionTitle(
                  '最近房间',
                  trailing: TextButton(
                    onPressed: () => context.push('/together/recent'),
                    child: const Text('历史 ›'),
                  ),
                ),
                const SizedBox(height: 12),
                if (rooms.recentIds.isEmpty)
                  const _InlineEmpty(
                    title: '暂无最近房间',
                    description: '创建或加入房间后会显示在这里',
                  )
                else
                  for (final id in rooms.recentIds.take(3))
                    if (rooms.room(id) case final room?)
                      _RoomSummaryRow(
                        key: ValueKey('home-room-$id'),
                        room: room,
                        onTap: () {
                          ref.read(roomDemoProvider.notifier).enter(room.id);
                          context.push(RouteIds.room(room.id));
                        },
                      ),
                const SizedBox(height: 24),
                const SectionTitle('功能说明'),
                const SizedBox(height: 12),
                const _FeatureList(),
              ],
            ),
    );
  }
}

class RoomCreatePage extends ConsumerStatefulWidget {
  const RoomCreatePage({super.key});

  @override
  ConsumerState<RoomCreatePage> createState() => _RoomCreatePageState();
}

class _RoomCreatePageState extends ConsumerState<RoomCreatePage> {
  final _nameController = TextEditingController();
  String _code = '';
  bool _duo = true;
  bool _approval = false;
  bool _invite = true;
  String? _error;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _code = ref.read(roomDemoProvider.notifier).nextCode();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _create() {
    if (_submitting) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入房间名称');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final id = ref
        .read(roomDemoProvider.notifier)
        .create(
          name: name,
          code: _code,
          isDuo: _duo,
          needApproval: _approval,
          allowInvite: _invite,
        );
    if (!mounted) return;
    if (id == null) {
      setState(() {
        _submitting = false;
        _error = '当前版本仅支持本地演示，房间创建失败，请重试。';
      });
      return;
    }
    context.go(RouteIds.room(id));
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) {
      return _TogetherScaffold(
        key: const ValueKey('route-roomCreate'),
        child: Column(
          children: [
            _SubPageHead(title: '创建房间', onBack: () => context.go('/together')),
            const Expanded(
              child: EmptyState(title: '创建房间暂不可用', description: '云房间将在后续版本接入。'),
            ),
          ],
        ),
      );
    }
    return _TogetherScaffold(
      key: const ValueKey('route-roomCreate'),
      child: ListView(
        key: const ValueKey('room-create-scroll'),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
        children: [
          _SubPageHead(title: '创建房间', onBack: () => context.pop()),
          const SectionTitle('房间类型'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _ChoiceCard(
                  selected: _duo,
                  colors: const [Color(0xFFF472B6), Color(0xFFEF4444)],
                  icon: Icons.favorite,
                  title: '双人亲密房',
                  description: '双方均可控制播放，点歌无需审批。',
                  onTap: () => setState(() {
                    _duo = true;
                    _approval = false;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ChoiceCard(
                  selected: !_duo,
                  colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                  icon: Icons.groups,
                  title: '多人房',
                  description: '2-50 人，默认点歌需审批。',
                  onTap: () => setState(() => _duo = false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const SectionTitle('房间名称'),
          const SizedBox(height: 12),
          TextField(
            controller: _nameController,
            maxLength: 30,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.edit_outlined),
              hintText: '给房间起个名字（1-30 字）',
              counterText: '',
            ),
          ),
          const SizedBox(height: 24),
          const SectionTitle('房间口令'),
          const SizedBox(height: 12),
          _CodePanel(
            code: _code,
            onRefresh: () => setState(
              () => _code = ref.read(roomDemoProvider.notifier).nextCode(),
            ),
          ),
          const SizedBox(height: 24),
          const SectionTitle('权限'),
          const SizedBox(height: 12),
          _SettingsCard(
            children: [
              _SwitchRow(
                title: '点歌需审批',
                description: '成员点歌后需房主或管理员通过',
                value: _approval,
                enabled: !_duo,
                onChanged: (value) => setState(() => _approval = value),
              ),
              _SwitchRow(
                title: '允许成员邀请',
                description: '成员可将口令分享给其他好友',
                value: _invite,
                onChanged: (value) => setState(() => _invite = value),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _InlineError(_error!),
          ],
          const SizedBox(height: 24),
          _GradientButton(
            key: const ValueKey('create-room-button'),
            label: _submitting ? '创建中…' : '创建房间',
            icon: _submitting ? Icons.hourglass_top : Icons.add,
            onTap: _submitting ? null : _create,
          ),
          const SizedBox(height: 10),
          Text(
            '创建后可通过口令或链接邀请好友 · 本地演示',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: NoraThemeExtension.of(context).textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class RoomJoinPage extends ConsumerStatefulWidget {
  const RoomJoinPage({super.key});

  @override
  ConsumerState<RoomJoinPage> createState() => _RoomJoinPageState();
}

class _RoomJoinPageState extends ConsumerState<RoomJoinPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  String? _roomId;
  String? _error;
  bool _joining = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _lookup(String value) {
    final code = value.replaceAll(RegExp(r'\D'), '');
    if (code != value) {
      _controller.value = _controller.value.copyWith(
        text: code,
        selection: TextSelection.collapsed(offset: code.length),
      );
    }
    final room = code.length == 6
        ? ref.read(roomDemoProvider).findCode(code)
        : null;
    setState(() {
      _roomId = room?.id;
      _error = code.length == 6 && room == null ? '口令错误或房间不存在' : null;
    });
  }

  void _join() {
    if (_joining || _roomId == null) return;
    setState(() => _joining = true);
    final id = ref.read(roomDemoProvider.notifier).join(_controller.text);
    if (!mounted) return;
    if (id == null) {
      setState(() {
        _joining = false;
        _error = '加入失败，请重新输入口令。';
      });
      return;
    }
    context.go(RouteIds.room(id));
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) {
      return _TogetherScaffold(
        key: const ValueKey('route-roomJoin'),
        child: Column(
          children: [
            _SubPageHead(title: '加入房间', onBack: () => context.go('/together')),
            const Expanded(
              child: EmptyState(title: '加入房间暂不可用', description: '云房间将在后续版本接入。'),
            ),
          ],
        ),
      );
    }
    final room = _roomId == null
        ? null
        : ref.watch(roomDemoProvider).room(_roomId!);
    return _TogetherScaffold(
      key: const ValueKey('route-roomJoin'),
      child: ListView(
        key: const ValueKey('room-join-scroll'),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
        children: [
          _SubPageHead(title: '加入房间', onBack: () => context.pop()),
          const SizedBox(height: 8),
          const Center(
            child: Text(
              '输入 6 位房间口令',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 5),
          Center(
            child: Text(
              '向房主索取口令，或让好友分享邀请链接',
              style: TextStyle(
                color: NoraThemeExtension.of(context).textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 58,
            child: Stack(
              children: [
                Row(
                  children: [
                    for (var i = 0; i < 6; i++) ...[
                      if (i > 0) const SizedBox(width: 7),
                      Expanded(
                        child: Container(
                          key: ValueKey('join-code-cell-$i'),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: NoraThemeExtension.of(context).surface,
                            borderRadius: NoraRadii.medium,
                            border: Border.all(
                              color: NoraThemeExtension.of(context).border,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            i < _controller.text.length
                                ? _controller.text[i]
                                : '',
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Positioned.fill(
                  child: TextField(
                    key: const ValueKey('join-code-input'),
                    controller: _controller,
                    focusNode: _focusNode,
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(color: Colors.transparent),
                    cursorColor: Colors.transparent,
                    decoration: const InputDecoration(
                      labelText: '6 位房间口令',
                      floatingLabelBehavior: FloatingLabelBehavior.never,
                      labelStyle: TextStyle(color: Colors.transparent),
                      counterText: '',
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                    onChanged: _lookup,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (room != null) _JoinPreview(room: room, onJoin: _join),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _InlineError(_error!),
          ],
          const SizedBox(height: 18),
          const _UnavailableEntry(
            icon: Icons.qr_code_scanner,
            title: '扫码加入',
            description: '扫描好友分享的邀请二维码',
          ),
        ],
      ),
    );
  }
}

class RecentRoomsPage extends ConsumerWidget {
  const RecentRoomsPage({super.key});

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空最近房间'),
        content: const Text('将清空全部最近房间记录。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed == true) ref.read(roomDemoProvider.notifier).clearRecent();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!kDebugMode) {
      return _TogetherScaffold(
        key: const ValueKey('route-recentRooms'),
        child: Column(
          children: [
            _SubPageHead(title: '最近房间', onBack: () => context.go('/together')),
            const Expanded(
              child: EmptyState(title: '暂无最近房间', description: '云房间将在后续版本接入。'),
            ),
          ],
        ),
      );
    }
    final state = ref.watch(roomDemoProvider);
    return _TogetherScaffold(
      key: const ValueKey('route-recentRooms'),
      child: ListView(
        key: const ValueKey('recent-rooms-scroll'),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
        children: [
          _SubPageHead(
            title: '最近房间',
            onBack: () => context.pop(),
            trailing: TextButton(
              onPressed: state.recentIds.isEmpty
                  ? null
                  : () => _clear(context, ref),
              child: const Text('清空'),
            ),
          ),
          const _InfoBanner(text: '长按房间可删除该条记录。'),
          const SizedBox(height: 14),
          if (state.recentIds.isEmpty)
            const _InlineEmpty(title: '暂无最近房间', description: '创建或加入房间后会显示在这里')
          else
            for (final id in state.recentIds)
              if (state.room(id) case final room?)
                _RoomSummaryRow(
                  key: ValueKey('recent-room-$id'),
                  room: room,
                  onDelete: () =>
                      ref.read(roomDemoProvider.notifier).removeRecent(id),
                  onTap: () {
                    ref.read(roomDemoProvider.notifier).enter(id);
                    context.push(RouteIds.room(id));
                  },
                ),
        ],
      ),
    );
  }
}

class RoomPage extends ConsumerStatefulWidget {
  const RoomPage({super.key, required this.roomId, required this.onLeave});
  final String roomId;
  final VoidCallback onLeave;

  @override
  ConsumerState<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends ConsumerState<RoomPage> {
  int _tab = 0;
  final _chatController = TextEditingController();

  @override
  void dispose() {
    _chatController.dispose();
    super.dispose();
  }

  void _feedback(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _requestTrack() async {
    final selected = await showModalBottomSheet<DemoTrack>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
          children: [
            const Text(
              '选择歌曲',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final track in demoTracks)
              ListTile(
                key: ValueKey('demo-track-${track.id}'),
                leading: const GradientIcon(
                  colors: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                  child: Icon(Icons.music_note, color: Colors.white),
                ),
                title: Text(track.title),
                subtitle: Text(track.artist),
                onTap: () => Navigator.pop(sheetContext, track),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    final added = ref
        .read(roomDemoProvider.notifier)
        .requestTrack(widget.roomId, selected);
    _feedback(added ? '已加入房间队列演示' : '当前房间暂不允许点歌');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roomDemoProvider);
    final room = state.room(widget.roomId);
    if (!kDebugMode) {
      return const _TogetherScaffold(
        key: ValueKey('route-room'),
        child: EmptyState(title: '房间暂不可用', description: '云房间和实时同步将在后续版本接入。'),
      );
    }
    if (room == null) {
      return _TogetherScaffold(
        key: const ValueKey('route-room'),
        child: Column(
          children: [
            _SubPageHead(title: '房间', onBack: widget.onLeave),
            const Expanded(
              child: ErrorState(
                title: '房间不存在',
                description: '房间可能已结束，或链接中的房间 ID 无效。',
              ),
            ),
          ],
        ),
      );
    }
    final current = room.queue.isEmpty ? null : room.queue.first;
    return _TogetherScaffold(
      key: const ValueKey('route-room'),
      child: ListView(
        key: const ValueKey('room-scroll'),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
        children: [
          _RoomTopBar(
            room: room,
            onBack: widget.onLeave,
            onCopy: () {
              Clipboard.setData(ClipboardData(text: room.code));
              _feedback('房间口令已复制');
            },
            onSettings: () =>
                context.push('${RouteIds.room(room.id)}/settings'),
          ),
          const _DemoNotice(),
          const SizedBox(height: 12),
          _NowPlayingCard(
            room: room,
            current: current,
            onPrevious: () {
              if (!ref.read(roomDemoProvider.notifier).skip(room.id, -1)) {
                _feedback('多人房仅房主可切歌');
              }
            },
            onToggle: () {
              if (!ref
                  .read(roomDemoProvider.notifier)
                  .togglePlayback(room.id)) {
                _feedback('当前房间没有可播放歌曲，或你没有控制权限');
              }
            },
            onNext: () {
              if (!ref.read(roomDemoProvider.notifier).skip(room.id, 1)) {
                _feedback('多人房仅房主可切歌');
              }
            },
          ),
          const SizedBox(height: 22),
          SectionTitle(
            '成员',
            trailing: Text(
              '演示成员 ${room.isOwner ? 1 : 2} 人',
              style: TextStyle(
                color: NoraThemeExtension.of(context).textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _MemberStrip(room: room),
          const SizedBox(height: 10),
          _SegmentedTabs(
            selected: _tab,
            requestCount: room.requests.length,
            onChanged: (value) => setState(() => _tab = value),
          ),
          const SizedBox(height: 10),
          if (_tab == 0)
            _QueuePane(
              room: room,
              onRequest: _requestTrack,
              onRemove: (entry) {
                if (!ref
                    .read(roomDemoProvider.notifier)
                    .removeTrack(room.id, entry.id)) {
                  _feedback('当前成员没有移除队列歌曲的权限');
                }
              },
            ),
          if (_tab == 1)
            _ApprovalPane(
              room: room,
              onReview: (entry, approve) {
                final ok = ref
                    .read(roomDemoProvider.notifier)
                    .reviewRequest(room.id, entry.id, approve: approve);
                if (!ok) _feedback('只有房主可以处理点歌申请');
              },
            ),
          if (_tab == 2)
            _ChatPane(
              room: room,
              controller: _chatController,
              onSend: () {
                final text = _chatController.text;
                if (ref
                    .read(roomDemoProvider.notifier)
                    .sendMessage(room.id, text)) {
                  _chatController.clear();
                }
              },
            ),
        ],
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
  late final _nameController = TextEditingController();
  bool _approval = false;
  bool _invite = true;
  bool _initialized = false;
  String _savedName = '';
  bool _savedApproval = false;
  bool _savedInvite = true;
  String? _statusMessage;
  bool _statusError = false;
  bool _allowPop = false;
  bool _confirming = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _sync(DemoRoom room) {
    if (_initialized) return;
    _initialized = true;
    _nameController.text = room.name;
    _approval = room.needApproval;
    _invite = room.allowInvite;
    _savedName = room.name;
    _savedApproval = room.needApproval;
    _savedInvite = room.allowInvite;
  }

  bool get _hasUnsavedChanges =>
      _initialized &&
      (_nameController.text != _savedName ||
          _approval != _savedApproval ||
          _invite != _savedInvite);

  Future<void> _handleBack() async {
    if (_allowPop || _confirming) return;
    if (!_hasUnsavedChanges) {
      _allowPop = true;
      if (mounted) context.pop();
      return;
    }
    _confirming = true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('放弃未保存修改？'),
        content: const Text('当前房间设置尚未保存，离开后这些修改会丢失。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('继续编辑'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('放弃修改'),
          ),
        ],
      ),
    );
    _confirming = false;
    if (!mounted || discard != true) return;
    _allowPop = true;
    context.pop();
  }

  Future<void> _dissolve() async {
    final room = ref.read(roomDemoProvider).room(widget.roomId);
    if (room == null || !room.isOwner) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('解散房间？'),
        content: const Text('解散后所有成员将被移出，队列与聊天记录将清空。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('解散'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    ref.read(roomDemoProvider.notifier).leave(widget.roomId, dissolve: true);
    if (mounted) context.go('/together');
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) {
      return PopScope(
        canPop: _allowPop,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_handleBack());
        },
        child: _TogetherScaffold(
          key: const ValueKey('route-roomSettings'),
          child: Column(
            children: [
              _SubPageHead(title: '房间设置', onBack: _handleBack),
              const Expanded(
                child: EmptyState(
                  title: '房间设置暂不可用',
                  description: '云房间将在后续版本接入。',
                ),
              ),
            ],
          ),
        ),
      );
    }
    final room = ref.watch(roomDemoProvider).room(widget.roomId);
    if (room == null) {
      return PopScope(
        canPop: _allowPop,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_handleBack());
        },
        child: _TogetherScaffold(
          key: const ValueKey('route-roomSettings'),
          child: Column(
            children: [
              _SubPageHead(title: '房间设置', onBack: _handleBack),
              const Expanded(
                child: ErrorState(title: '房间不存在', description: '无法加载该房间设置。'),
              ),
            ],
          ),
        ),
      );
    }
    _sync(room);
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleBack());
      },
      child: _TogetherScaffold(
        key: const ValueKey('route-roomSettings'),
        child: ListView(
          key: const ValueKey('room-settings-scroll'),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
          children: [
            _SubPageHead(title: '房间设置', onBack: _handleBack),
            const SectionTitle('房间信息'),
            const SizedBox(height: 12),
            _SettingsCard(
              children: [
                TextField(
                  controller: _nameController,
                  enabled: room.isOwner,
                  maxLength: 30,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: '房间名称',
                    prefixIcon: Icon(Icons.edit_outlined),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '房间口令',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            room.code,
                            style: TextStyle(
                              color: NoraThemeExtension.of(context)
                                  .textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: room.code));
                        setState(() => _statusMessage = '房间口令已复制');
                      },
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('复制口令'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _GradientButton(
                  label: '保存修改',
                  icon: Icons.save_outlined,
                  onTap: room.isOwner
                      ? () {
                          final saved = ref
                              .read(roomDemoProvider.notifier)
                              .updateSettings(
                                room.id,
                                _nameController.text,
                                _approval,
                                _invite,
                              );
                          if (saved) {
                            final name = _nameController.text.trim();
                            _nameController.value = TextEditingValue(
                              text: name,
                              selection: TextSelection.collapsed(
                                offset: name.length,
                              ),
                            );
                            setState(() {
                              _savedName = name;
                              _savedApproval = _approval;
                              _savedInvite = _invite;
                              _statusMessage = '房间设置已保存';
                              _statusError = false;
                            });
                          } else {
                            setState(() {
                              _statusMessage = '房间名称不能为空';
                              _statusError = true;
                            });
                          }
                        }
                      : null,
                ),
              ],
            ),
            if (_statusMessage case final message?) ...[
              const SizedBox(height: 10),
              _InlineStatus(message: message, error: _statusError),
            ],
            const SizedBox(height: 24),
            const SectionTitle('权限'),
            const SizedBox(height: 12),
            _SettingsCard(
              children: [
                _SwitchRow(
                  title: '点歌需审批',
                  description: '成员点歌后需房主或管理员通过',
                  value: _approval,
                  enabled: room.isOwner && !room.isDuo,
                  onChanged: (value) => setState(() {
                    _approval = value;
                    _statusMessage = null;
                  }),
                ),
                _SwitchRow(
                  title: '允许成员邀请',
                  description: '成员可将口令分享给其他好友',
                  value: _invite,
                  enabled: room.isOwner,
                  onChanged: (value) => setState(() {
                    _invite = value;
                    _statusMessage = null;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const SectionTitle('消息通知'),
            const SizedBox(height: 12),
            const _SettingsCard(
              children: [
                _SwitchRow(
                  title: '点歌审批',
                  description: 'P2 接入通知服务后生效',
                  value: true,
                  enabled: false,
                ),
                _SwitchRow(
                  title: '成员变动',
                  description: 'P2 接入通知服务后生效',
                  value: true,
                  enabled: false,
                ),
                _SwitchRow(
                  title: '聊天消息',
                  description: 'P2 接入通知服务后生效',
                  value: false,
                  enabled: false,
                ),
              ],
            ),
            const SizedBox(height: 24),
            const SectionTitle('危险操作'),
            const SizedBox(height: 12),
            _SettingsCard(
              danger: true,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.swap_horiz,
                    color: NoraThemeExtension.of(context).textSecondary,
                  ),
                  title: const Text('转让房主'),
                  subtitle: const Text('P2 暂未开放'),
                  trailing: const NoraBadge('即将支持', kind: NoraBadgeKind.dev),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.delete_outline,
                    color: NoraThemeExtension.of(context).error,
                  ),
                  title: Text(
                    '解散房间',
                    style: TextStyle(
                      color: NoraThemeExtension.of(context).error,
                    ),
                  ),
                  subtitle: const Text('解散后所有成员被移出'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: room.isOwner ? _dissolve : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TogetherScaffold extends StatelessWidget {
  const _TogetherScaffold({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: NoraThemeExtension.of(context).backgroundGradient,
          ),
        ),
        child: SafeArea(child: child),
      ),
    );
  }
}

class _SubPageHead extends StatelessWidget {
  const _SubPageHead({
    required this.title,
    required this.onBack,
    this.trailing,
  });
  final String title;
  final VoidCallback onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 16),
      child: Row(
        children: [
          IconButton(
            tooltip: '返回',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back),
          ),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({required this.onCreate, required this.onJoin});
  final VoidCallback onCreate;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF0891B2)],
          stops: [0, 0.45, 1],
        ),
        borderRadius: NoraRadii.large,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.35),
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '音乐，一起听更有感觉',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                '创建房间邀请好友，播放进度实时同步，\n共享队列、边听边聊。',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _HeroButton(label: '创建房间', onTap: onCreate),
                  const SizedBox(width: 10),
                  _HeroButton(label: '加入房间', ghost: true, onTap: onJoin),
                ],
              ),
            ],
          ),
          Positioned(
            right: 0,
            top: 0,
            child: Icon(
              Icons.graphic_eq,
              color: Colors.white.withValues(alpha: 0.85),
              size: 24,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroButton extends StatelessWidget {
  const _HeroButton({
    required this.label,
    required this.onTap,
    this.ghost = false,
  });
  final String label;
  final VoidCallback onTap;
  final bool ghost;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onTap,
    style: FilledButton.styleFrom(
      backgroundColor: ghost
          ? Colors.white.withValues(alpha: 0.2)
          : Colors.white,
      foregroundColor: ghost ? Colors.white : const Color(0xFF2563EB),
      shape: const RoundedRectangleBorder(borderRadius: NoraRadii.medium),
    ),
    child: Text(label),
  );
}

class _FeatureList extends StatelessWidget {
  const _FeatureList();

  @override
  Widget build(BuildContext context) => _SettingsCard(
    children: const [
      _FeatureItem(
        colors: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
        icon: Icons.headset,
        title: '同步播放',
        description: '房主操作播放 / 暂停 / 切歌，P2 接入后同步到全房。',
      ),
      _FeatureItem(
        colors: [Color(0xFF0EA5E9), Color(0xFF34D399)],
        icon: Icons.queue_music,
        title: '共享队列',
        description: '房间成员都可以点歌，按顺序进入公共播放队列。',
      ),
      _FeatureItem(
        colors: [Color(0xFFF59E0B), Color(0xFFF97316)],
        icon: Icons.chat_bubble_outline,
        title: '房间聊天',
        description: '文字与表情实时互动，P2 接入房间连接后生效。',
      ),
    ],
  );
}

class _FeatureItem extends StatelessWidget {
  const _FeatureItem({
    required this.colors,
    required this.icon,
    required this.title,
    required this.description,
  });
  final List<Color> colors;
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GradientIcon(
          colors: colors,
          size: 34,
          radius: 10,
          child: Icon(icon, size: 17, color: Colors.white),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 7),
                  const NoraBadge('即将支持', kind: NoraBadgeKind.dev),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: TextStyle(
                  color: NoraThemeExtension.of(context).textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _RoomSummaryRow extends StatelessWidget {
  const _RoomSummaryRow({
    super.key,
    required this.room,
    required this.onTap,
    this.onDelete,
  });
  final DemoRoom room;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Dismissible(
      key: ValueKey('dismiss-${room.id}'),
      direction: onDelete == null
          ? DismissDirection.none
          : DismissDirection.endToStart,
      onDismissed: onDelete == null ? null : (_) => onDelete!(),
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: ext.error.withValues(alpha: 0.16),
          borderRadius: NoraRadii.medium,
        ),
        child: Icon(Icons.delete_outline, color: ext.error),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: NoraRadii.medium,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ext.surface,
            borderRadius: NoraRadii.medium,
            border: Border.all(color: ext.border),
            boxShadow: NoraColors.cardShadow,
          ),
          child: Row(
            children: [
              const GradientIcon(
                colors: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                size: 42,
                radius: 12,
                child: Icon(Icons.groups, size: 19, color: Colors.white),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '演示成员 ${room.isOwner ? 1 : 2} 人 · 口令 ${room.code}',
                      style: TextStyle(color: ext.textSecondary),
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: '删除记录',
                  onPressed: onDelete,
                  icon: const Icon(Icons.close),
                )
              else
                Icon(Icons.chevron_right, color: ext.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.selected,
    required this.colors,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });
  final bool selected;
  final List<Color> colors;
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: NoraRadii.medium,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: NoraRadii.medium,
          border: Border.all(
            color: selected ? ext.accent : ext.border,
            width: selected ? 2 : 1,
          ),
          boxShadow: selected ? NoraColors.cardShadow : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GradientIcon(
              colors: colors,
              size: 38,
              radius: 11,
              child: Icon(icon, color: Colors.white, size: 19),
            ),
            const SizedBox(height: 9),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              description,
              style: TextStyle(color: ext.textSecondary, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _CodePanel extends StatelessWidget {
  const _CodePanel({required this.code, required this.onRefresh});
  final String code;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  code.split('').join(' '),
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: ext.accent,
                    letterSpacing: 3,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '好友凭 6 位口令加入房间 · 本地演示',
                  style: TextStyle(color: ext.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '更换口令',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children, this.danger = false});
  final List<Widget> children;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.medium,
        border: Border.all(
          color: danger ? ext.error.withValues(alpha: 0.3) : ext.border,
        ),
        boxShadow: NoraColors.cardShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(children: children),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.description,
    required this.value,
    this.enabled = true,
    this.onChanged,
  });
  final String title;
  final String description;
  final bool value;
  final bool enabled;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(description),
    value: value,
    onChanged: enabled ? onChanged : null,
  );
}

class _GradientButton extends StatelessWidget {
  const _GradientButton({
    super.key,
    required this.label,
    required this.icon,
    this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: onTap == null
            ? LinearGradient(colors: [ext.surfaceVariant, ext.surfaceVariant])
            : LinearGradient(colors: [ext.accent, ext.accentSecondary]),
        borderRadius: NoraRadii.medium,
      ),
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: onTap == null ? ext.textSecondary : Colors.white,
          minimumSize: const Size.fromHeight(50),
          shape: const RoundedRectangleBorder(borderRadius: NoraRadii.medium),
        ),
      ),
    );
  }
}

class _JoinPreview extends StatelessWidget {
  const _JoinPreview({required this.room, required this.onJoin});
  final DemoRoom room;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) => _SettingsCard(
    children: [
      Row(
        children: [
          const GradientIcon(
            colors: [Color(0xFF1D4ED8), Color(0xFF22D3EE)],
            size: 52,
            radius: 12,
            child: Icon(Icons.groups, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  room.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  '房主：${room.owner} · 本地演示房间',
                  style: TextStyle(
                    color: NoraThemeExtension.of(context).textSecondary,
                  ),
                ),
              ],
            ),
          ),
          NoraBadge(room.isDuo ? '双人亲密房' : '多人房', kind: NoraBadgeKind.ok),
        ],
      ),
      const SizedBox(height: 14),
      _GradientButton(
        key: const ValueKey('join-room-button'),
        label: '加入房间',
        icon: Icons.login,
        onTap: onJoin,
      ),
    ],
  );
}

class _NowPlayingCard extends StatelessWidget {
  const _NowPlayingCard({
    required this.room,
    required this.current,
    required this.onPrevious,
    required this.onToggle,
    required this.onNext,
  });
  final DemoRoom room;
  final RoomQueueEntry? current;
  final VoidCallback onPrevious;
  final VoidCallback onToggle;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.large,
        border: Border.all(color: ext.border),
        boxShadow: NoraColors.cardShadow,
      ),
      child: current == null
          ? const _InlineEmpty(title: '共享队列为空', description: '点击“点歌”添加本地演示歌曲')
          : Column(
              children: [
                Row(
                  children: [
                    const GradientIcon(
                      colors: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                      size: 58,
                      radius: 14,
                      child: Icon(
                        Icons.music_note,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            current!.track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${current!.track.artist} · ${current!.requestedBy}',
                            style: TextStyle(color: ext.textSecondary),
                          ),
                          const SizedBox(height: 7),
                          Row(
                            children: [
                              Icon(Icons.circle, size: 8, color: ext.success),
                              const SizedBox(width: 6),
                              Text(
                                room.isOwner ? '本地房主演示' : '等待房主同步',
                                style: TextStyle(color: ext.textSecondary),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      room.playing
                          ? Icons.graphic_eq
                          : Icons.pause_circle_outline,
                      color: ext.accentSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LinearProgressIndicator(
                  value: 0,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [Text('0:00'), Text('演示，无音频播放')],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: '上一首',
                      onPressed: onPrevious,
                      icon: const Icon(Icons.skip_previous),
                    ),
                    const SizedBox(width: 18),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [ext.accent, ext.accentSecondary],
                        ),
                      ),
                      child: IconButton(
                        tooltip: room.playing ? '暂停' : '播放',
                        onPressed: onToggle,
                        color: Colors.white,
                        icon: Icon(
                          room.playing ? Icons.pause : Icons.play_arrow,
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    IconButton(
                      tooltip: '下一首',
                      onPressed: onNext,
                      icon: const Icon(Icons.skip_next),
                    ),
                  ],
                ),
                Text(
                  room.isDuo ? '双方均可控制播放' : '房主控制播放 · P2 接入实时同步',
                  style: TextStyle(color: ext.textSecondary),
                ),
              ],
            ),
    );
  }
}

class _MemberStrip extends StatelessWidget {
  const _MemberStrip({required this.room});
  final DemoRoom room;

  @override
  Widget build(BuildContext context) {
    final names = room.isOwner ? ['我'] : [room.owner, '我'];
    return SizedBox(
      height: 78,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: names.length,
        separatorBuilder: (_, _) => const SizedBox(width: 16),
        itemBuilder: (context, index) {
          final name = names[index];
          return Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 23,
                    backgroundColor: index.isEven
                        ? const Color(0xFF3B82F6)
                        : const Color(0xFF22D3EE),
                    child: Text(
                      name.characters.first,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Positioned(
                    right: -1,
                    bottom: -1,
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: NoraThemeExtension.of(context).success,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: NoraThemeExtension.of(context)
                              .backgroundGradient
                              .last,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                name,
                style: TextStyle(
                  color: NoraThemeExtension.of(context).textSecondary,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({
    required this.selected,
    required this.requestCount,
    required this.onChanged,
  });
  final int selected;
  final int requestCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: NoraThemeExtension.of(context).surface,
      borderRadius: NoraRadii.medium,
      border: Border.all(color: NoraThemeExtension.of(context).border),
    ),
    child: Row(
      children: [
        _Segment(
          label: '队列',
          selected: selected == 0,
          onTap: () => onChanged(0),
        ),
        _Segment(
          label: '审批',
          selected: selected == 1,
          badge: requestCount,
          onTap: () => onChanged(1),
        ),
        _Segment(
          label: '聊天',
          selected: selected == 2,
          onTap: () => onChanged(2),
        ),
      ],
    ),
  );
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });
  final String label;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(colors: [ext.accent, ext.accentSecondary])
                : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : ext.textSecondary,
                ),
              ),
              if (badge > 0) ...[
                const SizedBox(width: 5),
                NoraBadge('$badge', kind: NoraBadgeKind.blocked),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QueuePane extends StatelessWidget {
  const _QueuePane({
    required this.room,
    required this.onRequest,
    required this.onRemove,
  });
  final DemoRoom room;
  final VoidCallback onRequest;
  final ValueChanged<RoomQueueEntry> onRemove;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (room.queue.isEmpty)
        const _InlineEmpty(title: '队列暂无歌曲', description: '添加一首歌开始本地演示')
      else
        for (var index = 0; index < room.queue.length; index++)
          _QueueRow(
            entry: room.queue[index],
            current: index == 0,
            canRemove: index > 0,
            onRemove: () => onRemove(room.queue[index]),
          ),
      const SizedBox(height: 14),
      _GradientButton(label: '点歌', icon: Icons.add, onTap: onRequest),
      const SizedBox(height: 8),
      Text(
        '共享队列最多 200 首 · 本地演示不连接云服务',
        style: TextStyle(color: NoraThemeExtension.of(context).textSecondary),
      ),
    ],
  );
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.entry,
    required this.current,
    required this.canRemove,
    required this.onRemove,
  });
  final RoomQueueEntry entry;
  final bool current;
  final bool canRemove;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
      decoration: BoxDecoration(
        color: current ? ext.surfaceVariant : Colors.transparent,
        borderRadius: NoraRadii.small,
      ),
      child: Row(
        children: [
          if (current) ...[
            Icon(Icons.graphic_eq, color: ext.accent, size: 22),
            const SizedBox(width: 10),
          ],
          const GradientIcon(
            colors: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
            size: 44,
            radius: 11,
            child: Icon(Icons.music_note, color: Colors.white, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  '${entry.track.artist} · ${entry.requestedBy}',
                  style: TextStyle(color: ext.textSecondary),
                ),
              ],
            ),
          ),
          if (current)
            const NoraBadge('播放中', kind: NoraBadgeKind.ok)
          else if (canRemove)
            IconButton(
              tooltip: '移除歌曲',
              onPressed: onRemove,
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }
}

class _ApprovalPane extends StatelessWidget {
  const _ApprovalPane({required this.room, required this.onReview});
  final DemoRoom room;
  final void Function(RoomQueueEntry entry, bool approve) onReview;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    if (!room.isOwner) {
      return const _InlineEmpty(
        title: '暂无待审批的点歌申请',
        description: '多人房由房主处理成员点歌',
      );
    }
    if (room.requests.isEmpty) {
      return const _InlineEmpty(
        title: '暂无待审批的点歌申请',
        description: '成员点歌后会出现在这里',
      );
    }
    return Column(
      children: [
        for (final entry in room.requests)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(color: ext.border),
            ),
            child: Row(
              children: [
                const GradientIcon(
                  colors: [Color(0xFFF59E0B), Color(0xFFF97316)],
                  child: Icon(Icons.music_note, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.track.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${entry.track.artist} · ${entry.requestedBy} 点歌',
                        style: TextStyle(color: ext.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '拒绝',
                  onPressed: () => onReview(entry, false),
                  icon: Icon(Icons.close, color: ext.error),
                ),
                IconButton(
                  tooltip: '通过',
                  onPressed: () => onReview(entry, true),
                  icon: Icon(Icons.check, color: ext.success),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ChatPane extends StatelessWidget {
  const _ChatPane({
    required this.room,
    required this.controller,
    required this.onSend,
  });
  final DemoRoom room;
  final TextEditingController controller;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Column(
      children: [
        for (final message in room.messages)
          Align(
            alignment: message.system
                ? Alignment.center
                : Alignment.centerRight,
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              decoration: BoxDecoration(
                color: message.system ? ext.surfaceVariant : null,
                gradient: message.system
                    ? null
                    : LinearGradient(colors: [ext.accent, ext.accentSecondary]),
                borderRadius: NoraRadii.medium,
              ),
              child: Text(
                message.text,
                style: TextStyle(
                  color: message.system ? ext.textSecondary : Colors.white,
                ),
              ),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: const InputDecoration(
                  hintText: '说点什么…',
                  prefixIcon: Icon(Icons.emoji_emotions_outlined),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: '发送',
              onPressed: onSend,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ],
    );
  }
}

class _RoomTopBar extends StatelessWidget {
  const _RoomTopBar({
    required this.room,
    required this.onBack,
    required this.onCopy,
    required this.onSettings,
  });
  final DemoRoom room;
  final VoidCallback onBack;
  final VoidCallback onCopy;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: '返回',
        onPressed: onBack,
        icon: const Icon(Icons.arrow_back),
      ),
      Expanded(
        child: Column(
          children: [
            Text(
              room.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              '${room.isDuo ? '双人亲密房' : '多人房'} · 本地演示',
              style: TextStyle(
                color: NoraThemeExtension.of(context).textSecondary,
              ),
            ),
            InkWell(
              onTap: onCopy,
              child: Text(
                '口令 ${room.code} 复制',
                style: TextStyle(
                  color: NoraThemeExtension.of(context).textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
      IconButton(
        tooltip: '房间设置',
        onPressed: onSettings,
        icon: const Icon(Icons.settings_outlined),
      ),
    ],
  );
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: NoraThemeExtension.of(context).accent.withValues(alpha: 0.08),
      borderRadius: NoraRadii.small,
      border: Border.all(
        color: NoraThemeExtension.of(context).accent.withValues(alpha: 0.25),
      ),
    ),
    child: Row(
      children: [
        Icon(
          Icons.info_outline,
          size: 17,
          color: NoraThemeExtension.of(context).accent,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '本地演示 · 云房间、WebSocket 和跨设备同步将在 P2 接入',
            style: TextStyle(
              color: NoraThemeExtension.of(context).textSecondary,
            ),
          ),
        ),
      ],
    ),
  );
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: NoraThemeExtension.of(context).surfaceVariant,
      borderRadius: NoraRadii.small,
      border: Border.all(color: NoraThemeExtension.of(context).border),
    ),
    child: Row(
      children: [
        Icon(
          Icons.info_outline,
          size: 16,
          color: NoraThemeExtension.of(context).textSecondary,
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _UnavailableEntry extends StatelessWidget {
  const _UnavailableEntry({
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: 0.58,
    child: ListTile(
      leading: GradientIcon(
        colors: const [Color(0xFF64748B), Color(0xFF334155)],
        child: Icon(icon, color: Colors.white),
      ),
      title: Row(
        children: [
          Text(title),
          const SizedBox(width: 7),
          const NoraBadge('暂不可用', kind: NoraBadgeKind.blocked),
        ],
      ),
      subtitle: Text(description),
    ),
  );
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({required this.title, required this.description});
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Column(
      children: [
        Text(
          title,
          style: TextStyle(
            color: NoraThemeExtension.of(context).textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          description,
          textAlign: TextAlign.center,
          style: TextStyle(color: NoraThemeExtension.of(context).textSecondary),
        ),
      ],
    ),
  );
}

class _InlineError extends StatelessWidget {
  const _InlineError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Text(
    message,
    style: TextStyle(color: NoraThemeExtension.of(context).error),
  );
}

class _InlineStatus extends StatelessWidget {
  const _InlineStatus({required this.message, required this.error});

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) => Text(
    message,
    textAlign: TextAlign.center,
    style: TextStyle(
      color: error
          ? NoraThemeExtension.of(context).error
          : NoraThemeExtension.of(context).accent,
      fontWeight: FontWeight.w600,
    ),
  );
}
