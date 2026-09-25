import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/account/presentation/account_state.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_session.dart';
import 'package:noramusic/routing/route_ids.dart';

/// 服务端错误码 → 可展示文案。
String roomErrorText(String? code) => switch (code) {
  'NOT_LOGGED_IN' => '请先登录云账号',
  'NOT_CONNECTED' => '房间连接尚未就绪，请稍候',
  'SESSION_CLOSED' => '房间连接已关闭',
  'OPERATION_TIMEOUT' => '操作超时，请重试',
  'ROOM_ACCESS_DENIED' => '房间口令错误或已被拒绝',
  'ROOM_CLOSED' => '房间已解散或关闭',
  'ROOM_FULL' => '房间人数已满',
  'ROOM_FORBIDDEN' => '没有该房间权限',
  'NOT_FOUND' => '房间不存在',
  'VERSION_CONFLICT' => '房间状态已更新，请重试',
  'ROOM_QUEUE_FULL' => '共享队列已满(500 首)',
  'ROOM_CHAT_RATE_LIMITED' => '发言太快了，稍后再试',
  'ROOM_CHAT_FULL' => '房间聊天记录已满',
  'REQUEST_ALREADY_REVIEWED' => '该点歌申请已被处理',
  'AUTH_EXPIRED' => '登录已过期，请重新登录',
  'INVALID_ROOM_ID' => '房间 ID 格式不正确',
  'BUSY' => '正在处理上一个请求',
  'CONNECT_FAILED' => '无法连接房间服务',
  _ => code == null ? '操作失败' : '操作失败($code)',
};

class TogetherPage extends ConsumerWidget {
  const TogetherPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hub = ref.watch(roomHubProvider);
    final loggedIn = ref.watch(
      accountSessionProvider.select((session) => session.loggedIn),
    );
    return _TogetherScaffold(
      key: const ValueKey('route-together'),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
        children: [
          const PageHead(
            '一起听',
            sub: '和朋友实时同步听歌',
            trailing: NoraBadge('Beta'),
          ),
          const SizedBox(height: 12),
          _HeroPanel(
            onCreate: () => context.push('/together/create'),
            onJoin: () => context.push('/together/join'),
          ),
          if (!loggedIn) ...[
            const SizedBox(height: 16),
            _LoginNotice(
              onGoLogin: () => context.push('/account'),
            ),
          ],
          const SizedBox(height: 24),
          SectionTitle(
            '最近房间',
            trailing: TextButton(
              onPressed: () => context.push('/together/recent'),
              child: const Text('历史 ›'),
            ),
          ),
          const SizedBox(height: 12),
          if (hub.recentRefs.isEmpty)
            const _InlineEmpty(
              title: '暂无最近房间',
              description: '创建或加入房间后会显示在这里',
            )
          else
            for (final entry in hub.recentRefs.take(3))
              _RoomSummaryRow(
                key: ValueKey('home-room-${entry.roomId}'),
                id: entry.roomId,
                room: hub.room(entry.roomId),
                fallbackName: entry.name,
                onTap: () => _enterRoom(context, ref, entry.roomId),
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

/// 进入房间：无会话时先从最近房间凭据重连，路由页负责加载态。
void _enterRoom(BuildContext context, WidgetRef ref, String roomId) {
  if (ref.read(roomHubProvider).session(roomId) == null) {
    unawaited(ref.read(roomHubProvider.notifier).rejoinRecent(roomId));
  }
  context.push(RouteIds.room(roomId));
}

class _LoginNotice extends StatelessWidget {
  const _LoginNotice({required this.onGoLogin});

  final VoidCallback onGoLogin;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: ext.accent.withValues(alpha: 0.08),
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined, size: 18, color: ext.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '一起听需要登录云账号并连接服务器',
              style: TextStyle(color: ext.textSecondary, height: 1.35),
            ),
          ),
          TextButton(onPressed: onGoLogin, child: const Text('去登录')),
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
    _code = ref.read(roomHubProvider.notifier).nextAccessCode();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_submitting) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入房间名称');
      return;
    }
    if (!ref.read(accountSessionProvider).loggedIn) {
      setState(() => _error = '请先登录云账号后再创建房间');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final hub = ref.read(roomHubProvider.notifier);
    // 服务端没有独立审批开关：成员点歌一律进入待审核（request-song），
    // 房主/管理员点歌直接入队。开关保留为创建时的本地意向展示。
    final error = await hub.createRoom(
      name: name,
      duo: _duo,
      accessCode: _code,
      allowInvite: _invite,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _submitting = false;
        _error = roomErrorText(error);
      });
      return;
    }
    final id = ref.read(roomHubProvider).currentId;
    if (id == null) {
      setState(() {
        _submitting = false;
        _error = '创建失败，请重试';
      });
      return;
    }
    context.go(RouteIds.room(id));
  }

  @override
  Widget build(BuildContext context) {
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
                  description: '亲密共享,双方均可控制播放,点歌无需审批。',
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
                  description: '2-50 人,房主 / 管理员 / 成员三级权限,默认点歌需审批。',
                  onTap: () => setState(() => _duo = false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const SectionTitle('房间名称'),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            decoration: BoxDecoration(
              color: NoraThemeExtension.of(context).surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(color: NoraThemeExtension.of(context).border),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: NoraThemeExtension.of(context).textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    maxLength: 30,
                    onChanged: (_) => setState(() => _error = null),
                    decoration: const InputDecoration(
                      hintText: '给房间起个名字(1-30 字)',
                      border: InputBorder.none,
                      counterText: '',
                    ),
                  ),
                ),
                Text(
                  '${_nameController.text.length}/30',
                  style: TextStyle(
                    fontSize: 11,
                    color: NoraThemeExtension.of(context).textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionTitle('房间口令'),
          const SizedBox(height: 12),
          _CodePanel(
            code: _code,
            onRefresh: () => setState(
              () => _code = ref.read(roomHubProvider.notifier).nextAccessCode(),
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
                onChanged: (value) {
                  if (_duo) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(content: Text('双人房点歌无需审批')),
                      );
                    return;
                  }
                  setState(() => _approval = value);
                },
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
            onTap: _submitting ? null : _create,
          ),
          const SizedBox(height: 10),
          Text(
            '创建后可通过口令 / 链接 / 深链邀请好友',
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
  final _idController = TextEditingController();
  final _codeController = TextEditingController();
  String? _error;
  bool _joining = false;

  @override
  void dispose() {
    _idController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (_joining) return;
    final roomId = _idController.text.trim();
    if (roomId.isEmpty) {
      setState(() => _error = '请输入或粘贴房间 ID');
      return;
    }
    if (!ref.read(accountSessionProvider).loggedIn) {
      setState(() => _error = '请先登录云账号后再加入房间');
      return;
    }
    setState(() {
      _joining = true;
      _error = null;
    });
    final error = await ref
        .read(roomHubProvider.notifier)
        .joinRoom(roomId: roomId, accessCode: _codeController.text.trim());
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _joining = false;
        _error = roomErrorText(error);
      });
      return;
    }
    final id = ref.read(roomHubProvider).currentId;
    if (id == null) {
      setState(() {
        _joining = false;
        _error = '加入失败，请重试';
      });
      return;
    }
    context.go(RouteIds.room(id));
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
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
              '输入房间 ID 加入',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 5),
          Center(
            child: Text(
              '向房主索取房间 ID 或邀请链接；口令房还需填写房间口令',
              textAlign: TextAlign.center,
              style: TextStyle(color: ext.textSecondary),
            ),
          ),
          const SizedBox(height: 18),
          _JoinField(
            key: const ValueKey('join-roomid-input'),
            controller: _idController,
            label: '房间 ID',
            hint: 'room_…',
            icon: Icons.meeting_room_outlined,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 12),
          _JoinField(
            key: const ValueKey('join-code-input'),
            controller: _codeController,
            label: '房间口令（可选）',
            hint: '口令房需要填写',
            icon: Icons.password_outlined,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _InlineError(_error!),
          ],
          const SizedBox(height: 18),
          _GradientButton(
            key: const ValueKey('join-room-button'),
            label: _joining ? '加入中…' : '加入房间',
            icon: Icons.login,
            onTap: _joining ? null : _join,
          ),
          const SizedBox(height: 18),
          Divider(height: 1, color: ext.border),
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(color: ext.border),
            ),
            child: const _UnavailableEntry(
              icon: Icons.qr_code_scanner,
              title: '扫码加入',
              description: '扫描好友分享的邀请二维码',
            ),
          ),
        ],
      ),
    );
  }
}

/// 加入房间表单字段（房间 ID / 口令通用样式）。
class _JoinField extends StatelessWidget {
  const _JoinField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 18, color: ext.textSecondary),
        filled: true,
        fillColor: ext.surface,
        border: OutlineInputBorder(
          borderRadius: NoraRadii.medium,
          borderSide: BorderSide(color: ext.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: NoraRadii.medium,
          borderSide: BorderSide(color: ext.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: NoraRadii.medium,
          borderSide: BorderSide(color: ext.accent, width: 1.5),
        ),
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
    if (confirmed == true) ref.read(roomHubProvider.notifier).clearRecent();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(roomHubProvider);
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
              onPressed: state.recentRefs.isEmpty
                  ? null
                  : () => _clear(context, ref),
              style: TextButton.styleFrom(
                foregroundColor: NoraThemeExtension.of(context).error,
              ),
              child: const Text(
                '清空',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const _InfoBanner(text: '滑动或点击右侧按钮可删除该条记录。'),
          const SizedBox(height: 14),
          if (state.recentRefs.isEmpty)
            const _InlineEmpty(title: '暂无最近房间', description: '创建或加入房间后会显示在这里')
          else
            for (final entry in state.recentRefs)
              _RoomSummaryRow(
                key: ValueKey('recent-room-${entry.roomId}'),
                id: entry.roomId,
                room: state.room(entry.roomId),
                fallbackName: entry.name,
                codeFirst: true,
                icon: Icons.headset,
                onDelete: () =>
                    ref.read(roomHubProvider.notifier).removeRecent(entry.roomId),
                onTap: () => _enterRoom(context, ref, entry.roomId),
              ),
        ],
      ),
    );
  }
}


class RoomPage extends ConsumerStatefulWidget {
  const RoomPage({
    super.key,
    required this.roomId,
    required this.session,
    required this.onLeave,
  });
  final String roomId;
  final RoomSession session;
  final VoidCallback onLeave;

  @override
  ConsumerState<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends ConsumerState<RoomPage> {
  int _tab = 0;
  bool _emojiOpen = false;
  final _chatController = TextEditingController();
  final _msgIds = OperationIdGenerator();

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

  /// 执行房间写操作；失败时按服务端错误码提示。
  Future<void> _run(Future<void> action, {String? success}) async {
    try {
      await action;
      if (success != null) _feedback(success);
    } on RoomOpException catch (error) {
      _feedback(roomErrorText(error.code));
    } catch (_) {
      _feedback(roomErrorText('CONNECT_FAILED'));
    }
  }

  Future<void> _requestTrack() async {
    String query = '';
    var source = '聚合来源';
    final selected = await showModalBottomSheet<RoomTrackView>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8004060A),
      builder: (sheetContext) => _SheetGlass(
        child: StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final tracks = demoTracks
                .where(
                  (track) =>
                      query.isEmpty ||
                      track.title.contains(query) ||
                      track.artist.contains(query) ||
                      track.album.contains(query),
                )
                .toList();
            return SafeArea(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 680),
                child: ListView(
                  shrinkWrap: true,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                  children: [
                    const Center(child: _SheetGrabber()),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '点歌',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        _RequestModeBadge(
                          needsApproval:
                              ref.read(roomHubProvider).room(widget.roomId)
                                  ?.needApproval ==
                              true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 44,
                      padding: const EdgeInsets.only(left: 6, right: 12),
                      decoration: BoxDecoration(
                        color: NoraThemeExtension.of(sheetContext)
                            .surfaceVariant,
                        borderRadius: NoraRadii.full,
                        border: Border.all(
                          color: NoraThemeExtension.of(sheetContext).border,
                        ),
                      ),
                      child: Row(
                        children: [
                          PopupMenuButton<String>(
                            tooltip: '选择来源',
                            onSelected: (value) =>
                                setSheetState(() => source = value),
                            padding: EdgeInsets.zero,
                            offset: const Offset(0, 42),
                            shape: const RoundedRectangleBorder(
                              borderRadius: NoraRadii.medium,
                            ),
                            itemBuilder: (context) => const [
                              PopupMenuItem(value: '聚合来源', child: Text('聚合来源')),
                              PopupMenuItem(value: '本地演示', child: Text('本地演示')),
                            ],
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  source,
                                  style: TextStyle(
                                    color: NoraThemeExtension.of(sheetContext)
                                        .textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: NoraThemeExtension.of(sheetContext)
                                      .textSecondary,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 20,
                            color: NoraThemeExtension.of(sheetContext).border,
                          ),
                          const SizedBox(width: 10),
                          Icon(
                            Icons.search,
                            size: 18,
                            color: NoraThemeExtension.of(sheetContext)
                                .textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              autofocus: false,
                              onChanged: (value) =>
                                  setSheetState(() => query = value.trim()),
                              decoration: const InputDecoration(
                                hintText: '搜索想点的歌',
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final keyword in const [
                          '晴天',
                          '周杰伦',
                          '王菲',
                          '海阔天空',
                          '孤勇者',
                        ])
                          InkWell(
                            borderRadius: NoraRadii.full,
                            onTap: () => setSheetState(() => query = keyword),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: NoraThemeExtension.of(sheetContext)
                                    .surfaceVariant,
                                borderRadius: NoraRadii.full,
                              ),
                              child: Text(
                                keyword,
                                style: TextStyle(
                                  color: NoraThemeExtension.of(sheetContext)
                                      .textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (tracks.isEmpty)
                      const _InlineEmpty(
                        title: '未找到相关歌曲',
                        description: '换个关键词试试',
                      )
                    else
                      for (final track in tracks)
                        _RequestTrackRow(
                          key: ValueKey('request-track-${track.id}'),
                          track: track,
                          onSelect: () => Navigator.pop(sheetContext, track),
                        ),
                    const SizedBox(height: 12),
                    Text(
                      '演示曲库 · ${source == '聚合来源' ? '聚合来源' : source} · 平台搜索接入前使用本地曲目',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: NoraThemeExtension.of(sheetContext)
                            .textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    if (!mounted || selected == null) return;
    final room = ref.read(roomHubProvider).room(widget.roomId);
    // 成员点歌进入待审核（request-song），房主/管理员直接入队（queue.add）。
    final type = (room?.needApproval ?? false)
        ? 'room.request-song'
        : 'room.queue.add';
    await _run(
      widget.session.submit(type, {'track': selected.toWire().toJson()}),
      success: (room?.needApproval ?? false) ? '点歌申请已提交，等待房主通过' : '已加入共享队列',
    );
  }

  Future<void> _showInvite() async {
    final room = ref.read(roomHubProvider).room(widget.roomId);
    if (room == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x8004060A),
      builder: (sheetContext) => _SheetGlass(
        child: SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: _SheetGrabber()),
                  const Text(
                    '邀请好友一起听',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: room.id));
                      Navigator.pop(sheetContext);
                      _feedback('房间 ID 已复制');
                    },
                    borderRadius: NoraRadii.medium,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            NoraThemeExtension.of(sheetContext).accent
                                .withValues(alpha: 0.16),
                            NoraThemeExtension.of(sheetContext).accentSecondary
                                .withValues(alpha: 0.12),
                          ],
                        ),
                        borderRadius: NoraRadii.medium,
                        border: Border.all(
                          color: NoraThemeExtension.of(sheetContext).accent
                              .withValues(alpha: 0.3),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            room.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: NoraThemeExtension.of(sheetContext)
                                  .textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            room.id,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              letterSpacing: 0.5,
                              color: NoraThemeExtension.of(sheetContext)
                                  .textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '点击即可复制房间 ID，好友凭此加入',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: NoraThemeExtension.of(sheetContext).textSecondary,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _InviteCopyRow(
                    icon: Icons.link,
                    text: 'noramusic://lt/${room.id}',
                    onCopy: () {
                      Clipboard.setData(
                        ClipboardData(text: 'noramusic://lt/${room.id}'),
                      );
                      _feedback('邀请链接已复制');
                    },
                  ),
                  const SizedBox(height: 10),
                  _InviteCopyRow(
                    icon: Icons.chat_bubble_outline,
                    text: '我正在 NoraMusic 的「${room.name}』一起听，房间 ID ${room.id}，快来加入！',
                    onCopy: () {
                      Clipboard.setData(
                        ClipboardData(
                          text: '我正在 NoraMusic 的「${room.name}』一起听，房间 ID ${room.id}，快来加入！',
                        ),
                      );
                      _feedback('分享文案已复制');
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(roomHubProvider);
    final room = state.room(widget.roomId);
    if (room == null) {
      return _TogetherScaffold(
        key: const ValueKey('route-room'),
        child: Column(
          children: [
            _SubPageHead(title: '房间', onBack: widget.onLeave),
            const Expanded(child: LoadingState(label: '正在连接房间…')),
          ],
        ),
      );
    }
    if (room.roomClosed) {
      return _TogetherScaffold(
        key: const ValueKey('route-room'),
        child: Column(
          children: [
            _SubPageHead(title: '房间', onBack: widget.onLeave),
            const Expanded(
              child: ErrorState(
                title: '房间已解散',
                description: '房主已解散该房间，返回一起听重新创建或加入。',
              ),
            ),
          ],
        ),
      );
    }
    final current = room.currentItem;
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
              Clipboard.setData(ClipboardData(text: room.id));
              _feedback('房间 ID 已复制');
            },
            onInvite: _showInvite,
            onSettings: () =>
                context.push('${RouteIds.room(room.id)}/settings'),
          ),
          _ConnectionBanner(connection: room.connection),
          const SizedBox(height: 12),
          _NowPlayingCard(
            room: room,
            current: current,
            onPrevious: () => _skip(room, -1),
            onToggle: () => _togglePlayback(room),
            onNext: () => _skip(room, 1),
          ),
          const SizedBox(height: 22),
          SectionTitle(
            '成员',
            trailing: Text(
              '${room.onlineCount} 人在线',
              style: TextStyle(
                color: NoraThemeExtension.of(context).textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _MemberStrip(room: room),
          const SizedBox(height: 10),
          _SegmentedTabs(
            key: const ValueKey('room-tabs'),
            selected: _tab,
            requestCount: room.requests.length,
            onChanged: (value) => setState(() => _tab = value),
          ),
          const SizedBox(height: 10),
          if (_tab == 0)
            _QueuePane(
              room: room,
              onRequest: _requestTrack,
              onRemove: (entry) => _run(
                widget.session
                    .submit('room.queue.remove', {'roomItemId': entry.id}),
              ),
            ),
          if (_tab == 1)
            _ApprovalPane(
              room: room,
              onReview: (entry, approve) => _run(
                widget.session.submit('room.request-review', {
                  'requestId': entry.id,
                  'approve': approve,
                }),
              ),
            ),
          if (_tab == 2)
            _ChatPane(
              room: room,
              controller: _chatController,
              emojiOpen: _emojiOpen,
              onToggleEmoji: () => setState(() => _emojiOpen = !_emojiOpen),
              onInsertEmoji: (emoji) {
                _chatController.text = '${_chatController.text}$emoji';
                _chatController.selection = TextSelection.collapsed(
                  offset: _chatController.text.length,
                );
              },
              onMention: () {
                _chatController.text = '${_chatController.text}@';
                _chatController.selection = TextSelection.collapsed(
                  offset: _chatController.text.length,
                );
              },
              onSend: () => _sendMessage(),
            ),
        ],
      ),
    );
  }

  /// 播放/暂停：房主与管理员可控制，服务端最终裁决权限。
  void _togglePlayback(LiveRoom room) {
    if (!room.canControlPlayback) {
      _feedback('仅房主或管理员可控制播放');
      return;
    }
    final itemId = room.currentItemId ?? room.queue.firstOrNull?.id;
    if (itemId == null) {
      _feedback('共享队列为空，请先点歌');
      return;
    }
    final type = room.playing ? 'room.pause' : 'room.play';
    final positionMs = room.playing ? room.progressSeconds * 1000 : 0;
    unawaited(
      _run(
        widget.session.submit(type, {
          'roomItemId': itemId,
          'positionMs': positionMs,
        }),
      ),
    );
  }

  /// 切歌：播放相邻队列项（服务端无独立 skip 操作）。
  void _skip(LiveRoom room, int direction) {
    if (!room.canControlPlayback) {
      _feedback('仅房主或管理员可切歌');
      return;
    }
    final queue = room.queue;
    if (queue.length < 2) {
      _feedback('队列至少需要两首歌才能切换');
      return;
    }
    final currentIndex = queue.indexWhere((item) => item.id == room.currentItemId);
    final base = currentIndex < 0 ? 0 : currentIndex;
    final target = queue[(base + direction + queue.length) % queue.length];
    unawaited(
      _run(
        widget.session.submit('room.play', {
          'roomItemId': target.id,
          'positionMs': 0,
        }),
      ),
    );
  }

  Future<void> _sendMessage() async {
    final text = _chatController.text.trim();
    if (text.isEmpty) return;
    if (!widget.session.canSubmit) {
      _feedback(roomErrorText('NOT_CONNECTED'));
      return;
    }
    final messageId = _msgIds.next();
    _chatController.clear();
    setState(() => _emojiOpen = false);
    await _run(
      widget.session.submit('room.chat.send', {
        'messageId': messageId,
        'text': text,
      }),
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
  bool _acting = false;

  Future<void> _confirmAndRun({
    required String title,
    required String message,
    required String confirmLabel,
    required Future<void> Function() action,
  }) async {
    if (_acting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _acting = true);
    await action();
    if (!mounted) return;
    context.go('/together');
  }

  Future<void> _dissolve() => _confirmAndRun(
    title: '解散房间？',
    message: '解散后所有成员将被移出，队列与聊天记录将清空。',
    confirmLabel: '解散',
    action: () => ref.read(roomHubProvider.notifier).dissolve(widget.roomId),
  );

  Future<void> _leave() => _confirmAndRun(
    title: '退出房间？',
    message: '退出后将从成员列表移除，可凭房间 ID 重新加入。',
    confirmLabel: '退出',
    action: () => ref.read(roomHubProvider.notifier).leaveRoom(widget.roomId),
  );

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(roomHubProvider).room(widget.roomId);
    if (room == null) {
      return _TogetherScaffold(
        key: const ValueKey('route-roomSettings'),
        child: Column(
          children: [
            _SubPageHead(title: '房间设置', onBack: () => context.pop()),
            const Expanded(
              child: ErrorState(title: '房间不存在', description: '无法加载该房间设置。'),
            ),
          ],
        ),
      );
    }
    final ext = NoraThemeExtension.of(context);
    return _TogetherScaffold(
      key: const ValueKey('route-roomSettings'),
      child: ListView(
        key: const ValueKey('room-settings-scroll'),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
        children: [
          _SubPageHead(title: '房间设置', onBack: () => context.pop()),
          const SectionTitle('房间信息'),
          const SizedBox(height: 12),
          _SettingsCard(
            children: [
              _InfoLine(label: '房间名称', value: room.name),
              _InfoLine(
                label: '房间类型',
                value: room.isDuo ? '双人亲密房' : '多人房',
              ),
              _InfoLine(label: '房主', value: room.owner),
              _InfoLine(
                label: '我的身份',
                value: room.isOwner
                    ? '房主'
                    : room.canControlPlayback
                    ? '管理员'
                    : '成员',
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '房间 ID',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          room.id,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: ext.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: room.id));
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(content: Text('房间 ID 已复制')),
                        );
                    },
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('复制 ID'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          const _InfoBanner(
            text: '当前服务端不支持创建后修改房间名称与权限，如需变更请解散后重新创建。',
          ),
          const SizedBox(height: 24),
          const SectionTitle('权限'),
          const SizedBox(height: 12),
          _SettingsCard(
            children: [
              _SwitchRow(
                title: '点歌需审批',
                description: room.needApproval
                    ? '你的点歌将进入待审核队列'
                    : '你可以直接点歌入队',
                value: room.needApproval,
                enabled: false,
              ),
              _SwitchRow(
                title: '允许成员邀请',
                description: '成员可分享房间 ID 邀请好友',
                value: room.allowInvite,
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
              if (room.isOwner)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline, color: ext.error),
                  title: Text(
                    '解散房间',
                    style: TextStyle(color: ext.error),
                  ),
                  subtitle: const Text('解散后所有成员被移出'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _acting ? null : _dissolve,
                )
              else
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.logout, color: ext.error),
                  title: Text(
                    '退出房间',
                    style: TextStyle(color: ext.error),
                  ),
                  subtitle: const Text('退出后可凭房间 ID 重新加入'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _acting ? null : _leave,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: ext.textSecondary),
            ),
          ),
        ],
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
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: _RoomIconButton(
              tooltip: '返回',
              icon: Icons.arrow_back,
              onPressed: onBack,
            ),
          ),
          if (trailing != null)
            Align(alignment: Alignment.centerRight, child: trailing),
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
                '音乐,一起听更有感觉',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                '创建房间邀请好友,播放进度实时同步,\n共享队列、边听边聊。',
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
            child: _SpectrumIndicator(
              playing: true,
              color: Colors.white.withValues(alpha: 0.85),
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
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: ghost
            ? null
            : LinearGradient(colors: [ext.accent, ext.accentSecondary]),
        color: ghost ? Colors.white.withValues(alpha: 0.2) : null,
        borderRadius: NoraRadii.medium,
      ),
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: const RoundedRectangleBorder(borderRadius: NoraRadii.medium),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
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
        description: '房主操作播放 / 暂停 / 切歌,全员进度毫秒级对齐。',
      ),
      _FeatureItem(
        colors: [Color(0xFF0EA5E9), Color(0xFF34D399)],
        icon: Icons.queue_music,
        title: '共享队列',
        description: '房间成员都可以点歌,按顺序进入公共播放队列。',
      ),
      _FeatureItem(
        colors: [Color(0xFFF59E0B), Color(0xFFF97316)],
        icon: Icons.chat_bubble_outline,
        title: '房间聊天',
        description: '文字与表情实时互动,不错过任何一句吐槽。',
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
                  const NoraBadge('即将支持'),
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
    required this.id,
    this.room,
    this.fallbackName = '',
    required this.onTap,
    this.onDelete,
    this.codeFirst = false,
    this.icon = Icons.group_outlined,
  });
  final String id;
  final LiveRoom? room;
  final String fallbackName;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final bool codeFirst;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final name = room?.name ?? (fallbackName.isEmpty ? '房间' : fallbackName);
    final online = room?.onlineCount;
    final subtitle = online == null
        ? 'ID ${id.length > 18 ? '${id.substring(0, 16)}…' : id}'
        : codeFirst
        ? '$online 人 · ${room!.isDuo ? '双人房' : '多人房'}'
        : '$online 人在线 · ${room!.isDuo ? '双人房' : '多人房'}';
    return Dismissible(
      key: ValueKey('dismiss-$id'),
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
              GradientIcon(
                colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                size: 42,
                radius: 12,
                child: Icon(icon, size: 19, color: Colors.white),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: ext.textSecondary),
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: InkWell(
                    key: ValueKey('recent-delete-$id'),
                    onTap: onDelete,
                    borderRadius: NoraRadii.full,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: ext.surfaceVariant,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.close,
                        size: 13,
                        color: ext.textSecondary,
                      ),
                    ),
                  ),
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
                ShaderMask(
                  shaderCallback: (bounds) =>
                      LinearGradient(colors: [ext.accent, ext.accentSecondary])
                          .createShader(bounds),
                  child: Text(
                    code.split('').join('  '),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '好友凭 6 位口令加入房间,24 小时内有效',
                  style: TextStyle(color: ext.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: onRefresh,
            borderRadius: NoraRadii.small,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: ext.surfaceVariant,
                borderRadius: NoraRadii.small,
              ),
              alignment: Alignment.center,
              child: Icon(Icons.refresh, size: 16, color: ext.textSecondary),
            ),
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
    this.icon,
    this.onTap,
  });
  final String label;
  final IconData? icon;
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
        icon: icon == null ? const SizedBox.shrink() : Icon(icon),
        label: Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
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

class _NowPlayingCard extends StatelessWidget {
  const _NowPlayingCard({
    required this.room,
    required this.current,
    required this.onPrevious,
    required this.onToggle,
    required this.onNext,
  });
  final LiveRoom room;
  final RoomQueueEntry? current;
  final VoidCallback onPrevious;
  final VoidCallback onToggle;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final duration = current?.track.durationSeconds ?? 1;
    final progress = current == null
        ? 0.0
        : (room.progressSeconds / duration).clamp(0.0, 1.0).toDouble();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.large,
        border: Border.all(color: ext.border),
        boxShadow: NoraColors.cardShadow,
      ),
      child: current == null
          ? const _InlineEmpty(title: '共享队列为空', description: '点击“点歌”添加歌曲')
          : Column(
              children: [
                Row(
                  children: [
                    CoverImage(
                      semanticLabel: '${current!.track.title}封面',
                      size: 66,
                      image: current!.track.assetPath == null
                          ? null
                          : AssetImage(current!.track.assetPath!),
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
                            '${current!.track.artist} · ${current!.track.album}',
                            style: TextStyle(color: ext.textSecondary),
                          ),
                          const SizedBox(height: 7),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: ext.success,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '${room.onlineCount} 人同步中',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: ext.textSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    _SpectrumIndicator(
                      playing: room.playing,
                      color: ext.accentSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(4),
                  backgroundColor: ext.surfaceVariant,
                  color: ext.accent,
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _formatSeconds(room.progressSeconds),
                      style: TextStyle(
                        color: ext.textSecondary,
                        fontSize: 10.5,
                      ),
                    ),
                    Text(
                      _formatSeconds(duration),
                      style: TextStyle(
                        color: ext.textSecondary,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _PlaybackIconButton(
                      tooltip: '上一首',
                      icon: Icons.skip_previous_rounded,
                      onPressed: onPrevious,
                    ),
                    const SizedBox(width: 22),
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [ext.accent, ext.accentSecondary],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: ext.accent.withValues(alpha: 0.32),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: IconButton(
                        tooltip: room.playing ? '暂停' : '播放',
                        onPressed: onToggle,
                        color: Colors.white,
                        icon: Icon(
                          room.playing ? Icons.pause : Icons.play_arrow,
                          size: 25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 22),
                    _PlaybackIconButton(
                      tooltip: '下一首',
                      icon: Icons.skip_next_rounded,
                      onPressed: onNext,
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  room.canControlPlayback ? '你可以控制播放' : '仅房主 / 管理员可控制播放',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: ext.textSecondary, fontSize: 10.5),
                ),
              ],
            ),
    );
  }
}

String _formatSeconds(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

class _PlaybackIconButton extends StatelessWidget {
  const _PlaybackIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: ext.surfaceVariant,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, color: ext.textPrimary, size: 22),
          ),
        ),
      ),
    );
  }
}

class _SpectrumIndicator extends StatelessWidget {
  const _SpectrumIndicator({required this.playing, required this.color});

  final bool playing;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const heights = [0.42, 0.8, 0.58, 1.0, 0.5];
    return SizedBox(
      width: 24,
      height: 22,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var index = 0; index < heights.length; index++)
            Padding(
              padding: EdgeInsets.only(left: index == 0 ? 0 : 2),
              child: Container(
                width: 3,
                height: 22 * heights[index] * (playing ? 1 : 0.45),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MemberStrip extends StatelessWidget {
  const _MemberStrip({required this.room});
  final LiveRoom room;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: room.members.length,
        separatorBuilder: (_, _) => const SizedBox(width: 16),
        itemBuilder: (context, index) {
          final member = room.members[index];
          return Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 23,
                    backgroundColor: member.color,
                    child: Text(
                      member.name.characters.first,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (member.role == '房主' || member.role == '管理员')
                    Positioned(
                      top: -3,
                      right: -3,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: member.role == '房主'
                              ? const Color(0xFFF59E0B)
                              : ext.accent,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: ext.backgroundGradient.last,
                            width: 2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          member.role == '房主' ? Icons.star_rounded : Icons.add,
                          size: 9,
                          color: Colors.white,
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
                        color: member.online ? ext.success : ext.textSecondary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: ext.backgroundGradient.last,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                member.name,
                style: TextStyle(
                  color: ext.textPrimary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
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
    super.key,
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
  final LiveRoom room;
  final VoidCallback onRequest;
  final ValueChanged<RoomQueueEntry> onRemove;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (room.queue.isEmpty)
        const _InlineEmpty(title: '队列暂无歌曲', description: '点一首歌加入共享队列')
      else
        for (final entry in room.queue)
          _QueueRow(
            entry: entry,
            current: entry.id == room.currentItemId,
            canRemove: room.canControlPlayback || entry.requestedBy == '我',
            onRemove: () => onRemove(entry),
          ),
      const SizedBox(height: 8),
      _GradientButton(
        key: const ValueKey('request-track-button'),
        label: '点歌',
        icon: Icons.add,
        onTap: onRequest,
      ),
      const SizedBox(height: 8),
      Text(
        '共享队列最多 500 首',
        style: TextStyle(color: NoraThemeExtension.of(context).textSecondary),
      ),
    ],
  );
}

class _SheetGlass extends StatelessWidget {
  const _SheetGlass({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const borderRadius = BorderRadius.vertical(top: Radius.circular(22));
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? NoraColors.glassDark : NoraColors.glassLight,
            borderRadius: borderRadius,
            border: Border.all(color: NoraThemeExtension.of(context).border),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _SheetGrabber extends StatelessWidget {
  const _SheetGrabber();

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 4,
    margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(
      color: NoraThemeExtension.of(context).textSecondary
          .withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

class _RequestModeBadge extends StatelessWidget {
  const _RequestModeBadge({required this.needsApproval});

  final bool needsApproval;

  @override
  Widget build(BuildContext context) =>
      NoraBadge(needsApproval ? '需审批' : '直接加入', kind: NoraBadgeKind.plan);
}

class _RequestTrackRow extends StatelessWidget {
  const _RequestTrackRow({
    super.key,
    required this.track,
    required this.onSelect,
  });

  final RoomTrackView track;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onSelect,
        borderRadius: NoraRadii.small,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          child: Row(
            children: [
              CoverImage(
                semanticLabel: '${track.title}封面',
                size: 44,
                image: track.assetPath == null
                    ? null
                    : AssetImage(track.assetPath!),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${track.artist} · ${track.album}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: ext.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                label: '点歌 ${track.title}',
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onSelect,
                    borderRadius: NoraRadii.full,
                    child: Ink(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [ext.accent, ext.accentSecondary],
                        ),
                        borderRadius: NoraRadii.full,
                      ),
                      child: const Text(
                        '点歌',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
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
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 10),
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
          CoverImage(
            semanticLabel: '${entry.track.title}封面',
            size: 44,
            image: entry.track.assetPath == null
                ? null
                : AssetImage(entry.track.assetPath!),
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
                  '${entry.track.artist} · by ${entry.requestedBy}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: ext.textSecondary, fontSize: 11),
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
  final LiveRoom room;
  final void Function(RoomQueueEntry entry, bool approve) onReview;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    if (!room.canControlPlayback) {
      return const _InlineEmpty(
        title: '暂无待审批的点歌申请',
        description: '多人房由房主或管理员处理成员点歌',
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
                CoverImage(
                  semanticLabel: '${entry.track.title}封面',
                  size: 44,
                  image: entry.track.assetPath == null
                      ? null
                      : AssetImage(entry.track.assetPath!),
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
                        '${entry.track.artist} · by ${entry.requestedBy}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
    required this.emojiOpen,
    required this.onToggleEmoji,
    required this.onInsertEmoji,
    required this.onMention,
    required this.onSend,
  });
  final LiveRoom room;
  final TextEditingController controller;
  final bool emojiOpen;
  final VoidCallback onToggleEmoji;
  final ValueChanged<String> onInsertEmoji;
  final VoidCallback onMention;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final message in room.messages)
          Align(
            alignment: message.system
                ? Alignment.center
                : message.fromMe
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.72,
              ),
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: message.system || message.fromMe ? null : ext.surface,
                  gradient: message.system || !message.fromMe
                      ? null
                      : LinearGradient(
                          colors: [ext.accent, ext.accentSecondary],
                        ),
                  border: message.system || message.fromMe
                      ? null
                      : Border.all(color: ext.border),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: message.system || message.fromMe
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    if (!message.system)
                      Text(
                        message.author,
                        style: TextStyle(
                          color: message.fromMe
                              ? Colors.white.withValues(alpha: 0.74)
                              : ext.textSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (!message.system) const SizedBox(height: 4),
                    Text(
                      message.text,
                      style: TextStyle(
                        color: message.system || !message.fromMe
                            ? ext.textPrimary
                            : Colors.white,
                        fontSize: 14,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (emojiOpen) _EmojiPanel(onSelect: onInsertEmoji),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            IconButton(
              tooltip: '表情',
              onPressed: onToggleEmoji,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 36, height: 44),
              icon: Icon(
                Icons.emoji_emotions_outlined,
                color: emojiOpen ? ext.accent : ext.textSecondary,
                size: 25,
              ),
            ),
            Expanded(
              child: TextField(
                controller: controller,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                style: TextStyle(color: ext.textPrimary, fontSize: 15),
                decoration: InputDecoration(
                  hintText: '说点什么…',
                  hintStyle: TextStyle(color: ext.textSecondary, fontSize: 15),
                  isDense: true,
                  contentPadding: const EdgeInsets.only(bottom: 8),
                  border: UnderlineInputBorder(
                    borderSide: BorderSide(color: ext.border),
                  ),
                  enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: ext.border),
                  ),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: ext.accent, width: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 9),
            IconButton(
              tooltip: '提及成员',
              onPressed: onMention,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 36, height: 44),
              icon: Text(
                '@',
                style: TextStyle(
                  color: ext.textSecondary,
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: '发送',
              child: Material(
                color: const Color(0xFFAFC5FF),
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: onSend,
                  customBorder: const CircleBorder(),
                  child: const SizedBox(
                    width: 56,
                    height: 56,
                    child: Icon(
                      Icons.send_rounded,
                      color: Color(0xFF243B77),
                      size: 27,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _EmojiPanel extends StatelessWidget {
  const _EmojiPanel({required this.onSelect});

  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ext.surfaceVariant,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        children: [
          for (final emoji in const ['😀', '😂', '❤️', '👏', '🎵', '🔥', '👍'])
            InkWell(
              onTap: () => onSelect(emoji),
              borderRadius: NoraRadii.small,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(emoji, style: const TextStyle(fontSize: 22)),
              ),
            ),
        ],
      ),
    );
  }
}

class _InviteCopyRow extends StatelessWidget {
  const _InviteCopyRow({
    required this.icon,
    required this.text,
    required this.onCopy,
  });

  final IconData icon;
  final String text;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: ext.surfaceVariant,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: ext.textSecondary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: ext.textSecondary, fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(onPressed: onCopy, child: const Text('复制')),
        ],
      ),
    );
  }
}

class _RoomTopBar extends StatelessWidget {
  const _RoomTopBar({
    required this.room,
    required this.onBack,
    required this.onCopy,
    required this.onInvite,
    required this.onSettings,
  });
  final LiveRoom room;
  final VoidCallback onBack;
  final VoidCallback onCopy;
  final VoidCallback onInvite;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 2, 0, 14),
      child: Row(
        children: [
          _RoomIconButton(
            tooltip: '返回',
            icon: Icons.arrow_back,
            onPressed: onBack,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              children: [
                Text(
                  room.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: ext.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  room.isDuo ? '双人亲密房' : '多人房',
                  style: TextStyle(fontSize: 10.5, color: ext.textSecondary),
                ),
                const SizedBox(height: 2),
                InkWell(
                  onTap: onCopy,
                  borderRadius: NoraRadii.full,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: Text(
                            '口令 ${room.code}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: ext.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(
                          Icons.content_copy_outlined,
                          size: 11,
                          color: ext.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _RoomIconButton(
            tooltip: '邀请成员',
            icon: Icons.person_add_alt_1_outlined,
            onPressed: onInvite,
          ),
          const SizedBox(width: 6),
          _RoomIconButton(
            tooltip: '房间设置',
            icon: Icons.settings_outlined,
            onPressed: onSettings,
          ),
        ],
      ),
    );
  }
}

class _RoomIconButton extends StatelessWidget {
  const _RoomIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: ext.surface,
        borderRadius: NoraRadii.small,
        child: InkWell(
          onTap: onPressed,
          borderRadius: NoraRadii.small,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 18, color: ext.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner({required this.connection});

  final RoomConnectionStatus connection;

  @override
  Widget build(BuildContext context) {
    if (connection == RoomConnectionStatus.online) {
      return const SizedBox.shrink();
    }
    final ext = NoraThemeExtension.of(context);
    final (icon, label, color) = switch (connection) {
      RoomConnectionStatus.connecting => (
        Icons.cloud_sync_outlined,
        '正在连接房间服务…',
        ext.accent,
      ),
      RoomConnectionStatus.reconnecting => (
        Icons.wifi_off_rounded,
        '连接中断，正在重连…',
        ext.warning,
      ),
      RoomConnectionStatus.closed => (
        Icons.cloud_off_outlined,
        '房间连接已关闭',
        ext.error,
      ),
      RoomConnectionStatus.online => (
        Icons.cloud_done_outlined,
        '实时同步中',
        ext.success,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: NoraRadii.small,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: ext.textSecondary, height: 1.35),
            ),
          ),
          if (connection == RoomConnectionStatus.connecting ||
              connection == RoomConnectionStatus.reconnecting)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }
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
