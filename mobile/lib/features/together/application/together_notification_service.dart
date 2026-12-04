import 'package:flutter/services.dart';

import 'package:noramusic/data/together/room_protocol.dart';

/// 「一起听」设置页可开关的通知类别。
enum TogetherNotificationKind { chat, approvalRequest, approvalResult }

/// 可由平台通知服务渲染的一条「一起听」通知。
final class TogetherNotification {
  /// 构造通知：指定类别、标题与正文。
  const TogetherNotification({
    required this.kind,
    required this.title,
    required this.body,
  });

  final TogetherNotificationKind kind;
  final String title;
  final String body;
}

/// 把房间广播映射为符合用户设置的通知。
///
/// 服务端会把申请/审核事件广播给所有在线成员，因此下面的接收者判断
/// 刻意放在本地执行：聊天通知排除发送者本人，新点歌申请只发给主持人/管理员，
/// 审核结果只发给原始申请人。
TogetherNotification? notificationForRoomEvent({
  required RoomEnvelope event,
  required String roomName,
  required String currentUserId,
  required String currentRole,
  required bool enabled,
  Map<String, String> memberNicknames = const {},
}) {
  if (!enabled) return null;
  final payload = event.payload;
  switch (event.type) {
    case 'room.chat.send':
      final senderId = payload['senderId'];
      final text = payload['text'];
      if (senderId is! String ||
          senderId.isEmpty ||
          senderId == currentUserId ||
          text is! String ||
          text.trim().isEmpty) {
        return null;
      }
      final senderName = _displayName(
        senderId,
        currentUserId,
        nickname: payload['senderNickname'] as String?,
        memberNicknames: memberNicknames,
      );
      return TogetherNotification(
        kind: TogetherNotificationKind.chat,
        title: roomName,
        body: '$senderName：${_trim(text)}',
      );
    case 'room.request-song':
      final requester = payload['requestedBy'];
      if (currentRole != 'owner' && currentRole != 'admin' ||
          requester is! String ||
          requester.isEmpty ||
          requester == currentUserId) {
        return null;
      }
      final track = payload['track'];
      final title = track is Map ? track['title'] : null;
      final requesterName = _displayName(
        requester,
        currentUserId,
        nickname: payload['requestedByNickname'] as String?,
        memberNicknames: memberNicknames,
      );
      return TogetherNotification(
        kind: TogetherNotificationKind.approvalRequest,
        title: roomName,
        body:
            '$requesterName 发起了点歌申请${title is String && title.isNotEmpty ? '：《$title》' : ''}',
      );
    case 'room.request-review':
      final requester = payload['requestedBy'];
      final status = payload['status'];
      if (requester != currentUserId ||
          (status != 'approved' && status != 'rejected')) {
        return null;
      }
      return TogetherNotification(
        kind: TogetherNotificationKind.approvalResult,
        title: roomName,
        body: status == 'approved' ? '你的点歌申请已通过' : '你的点歌申请已拒绝',
      );
    default:
      return null;
  }
}

/// 把用户 ID 转成通知正文中的可读显示名：优先服务端昵称，其次本人显示「我」，邮箱取账号段，过长截断。
String _displayName(
  String userId,
  String currentUserId, {
  String? nickname,
  Map<String, String> memberNicknames = const {},
}) {
  final direct = nickname?.trim();
  if (direct != null && direct.isNotEmpty) return direct;
  final mapped = memberNicknames[userId]?.trim();
  if (mapped != null && mapped.isNotEmpty) return mapped;
  if (userId == currentUserId && currentUserId.isNotEmpty) return '我';
  if (userId.contains('@')) return userId.split('@').first;
  if (userId.length > 12) return userId.substring(0, 10);
  return userId.isEmpty ? '成员' : userId;
}

/// 把聊天正文裁剪到通知可展示的长度。
String _trim(String value) {
  final text = value.trim();
  if (text.length <= 80) return text;
  return '${text.substring(0, 80)}…';
}

/// 平台通知的轻量适配层：Android 端负责通知渠道与生命周期；
/// 不支持的宿主直接忽略调用，保证房间消息功能不受影响。
class TogetherNotificationService {
  /// 无状态服务，通过固定 MethodChannel 与原生通信。
  const TogetherNotificationService();

  static const _channel = MethodChannel('noramusic/notifications');

  /// 展示通知；缺少插件实现或平台异常时静默返回 false，不打断房间流程。
  Future<bool> show(TogetherNotification notification) async {
    try {
      return await _channel.invokeMethod<bool>('showTogetherNotification', {
            'title': notification.title,
            'body': notification.body,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
