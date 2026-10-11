import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_invitation.dart';

/// 邀请弹层：展示房间信息与口令选项，生成邀请文案供分享或复制。
class RoomInviteSheet extends ConsumerStatefulWidget {
  /// 创建邀请弹层，[roomId] 为要邀请好友加入的房间 ID。
  const RoomInviteSheet({super.key, required this.roomId});
  /// 目标房间 ID。
  final String roomId;
  @override
  ConsumerState<RoomInviteSheet> createState() => _RoomInviteSheetState();
}

/// 邀请弹层的状态：跟踪进行中的服务调用与结果提示。
class _RoomInviteSheetState extends ConsumerState<RoomInviteSheet> {
  /// 当前正在进行的分享/复制调用，非空时禁止再次触发。
  ServiceCall? active;
  /// 是否在邀请文案中包含房间口令。
  bool includeCode = false;
  /// 最近一次操作的结果提示文案。
  String? status;
  /// 最近一次提示是否为失败信息。
  bool failed = false;
  @override
  void dispose() {
    active?.cancel();
    super.dispose();
  }

  /// 生成房间邀请文案并通过系统分享或剪贴板复制发出；
  /// 调用进行中不允许重复发起，房间已关闭时按失败提示处理。
  Future<void> send(bool copy) async {
    if (active != null) return;
    final call = ServiceCall();
    setState(() {
      active = call;
      status = null;
    });
    try {
      final hub = ref.read(roomHubProvider);
      final room = hub.room(widget.roomId);
      final session = hub.session(widget.roomId);
      if (room == null || room.roomClosed) {
        throw const ServiceFailure('ROOM_CLOSED');
      }
      final service = ref.read(roomInvitationServiceProvider);
      final invitation = service.create(
        room.id,
        accessCode: includeCode ? session?.accessCode : null,
      );
      final text = invitation.text(room.name);
      if (copy) {
        await service.copy(text, call);
      } else {
        await service.share(text, call);
      }
      if (!mounted || call.cancelled) return;
      setState(() {
        failed = false;
        status = copy ? '邀请已复制' : '已打开系统分享';
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          failed = true;
          status = invitationError(error);
        });
      }
    } finally {
      call.finish();
      if (mounted) setState(() => active = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hub = ref.watch(roomHubProvider);
    final room = hub.room(widget.roomId);
    final code = hub.session(widget.roomId)?.accessCode;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '邀请好友一起听',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(room?.name ?? '房间不可用', style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            SelectableText(
              widget.roomId,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (code != null && code.isNotEmpty)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('邀请中包含房间口令'),
                subtitle: const Text('收到邀请的人将能使用该口令加入'),
                value: includeCode,
                onChanged: active == null
                    ? (value) => setState(() => includeCode = value ?? false)
                    : null,
              ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: active == null && room != null
                  ? () => send(false)
                  : null,
              icon: const Icon(Icons.share_outlined),
              label: const Text('分享邀请'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: active == null && room != null
                  ? () => send(true)
                  : null,
              icon: const Icon(Icons.copy_outlined),
              label: const Text('复制邀请'),
            ),
            if (status != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  status!,
                  style: TextStyle(
                    color: failed ? Theme.of(context).colorScheme.error : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
