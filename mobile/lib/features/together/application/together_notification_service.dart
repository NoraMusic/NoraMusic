import 'package:flutter/services.dart';

import 'package:noramusic/data/together/room_protocol.dart';

/// The notification categories exposed by the Together settings page.
enum TogetherNotificationKind { chat, approvalRequest, approvalResult }

/// A notification that can be rendered by the platform notification service.
final class TogetherNotification {
  const TogetherNotification({
    required this.kind,
    required this.title,
    required this.body,
  });

  final TogetherNotificationKind kind;
  final String title;
  final String body;
}

/// Maps a room broadcast to the notification described by the user's settings.
///
/// The server broadcasts a request/review event to every connected member. The
/// recipient checks below are therefore deliberately local: chat notifications
/// exclude the sender, new requests target owner/admin, and review results target
/// the original requester.
TogetherNotification? notificationForRoomEvent({
  required RoomEnvelope event,
  required String roomName,
  required String currentUserId,
  required String currentRole,
  required bool enabled,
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
      return TogetherNotification(
        kind: TogetherNotificationKind.chat,
        title: roomName,
        body: '${_displayName(senderId, currentUserId)}：${_trim(text)}',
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
      return TogetherNotification(
        kind: TogetherNotificationKind.approvalRequest,
        title: roomName,
        body:
            '${_displayName(requester, currentUserId)} 发起了点歌申请${title is String && title.isNotEmpty ? '：《$title》' : ''}',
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

String _displayName(String userId, String currentUserId) {
  if (userId == currentUserId && currentUserId.isNotEmpty) return '我';
  if (userId.contains('@')) return userId.split('@').first;
  if (userId.length > 12) return userId.substring(0, 10);
  return userId.isEmpty ? '成员' : userId;
}

String _trim(String value) {
  final text = value.trim();
  if (text.length <= 80) return text;
  return '${text.substring(0, 80)}…';
}

/// Thin platform adapter. Android owns the channel and notification lifecycle;
/// unsupported hosts simply ignore the call so room messaging still works.
class TogetherNotificationService {
  const TogetherNotificationService();

  static const _channel = MethodChannel('noramusic/notifications');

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
