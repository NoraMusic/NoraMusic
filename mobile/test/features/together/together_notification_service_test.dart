import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/together/application/together_notification_service.dart';

RoomEnvelope event(String type, Map<String, dynamic> payload) => RoomEnvelope(
  type: type,
  operationId: 'op-1',
  roomId: 'room-1',
  version: 2,
  payload: payload,
);

void main() {
  test('chat notifications exclude messages sent by the current user', () {
    final notification = notificationForRoomEvent(
      event: event('room.chat.send', {
        'senderId': 'alice@example.com',
        'text': 'hello',
      }),
      roomName: '客厅',
      currentUserId: 'bob@example.com',
      currentRole: 'member',
      enabled: true,
    );

    expect(notification?.title, '客厅');
    expect(notification?.body, 'alice：hello');
    expect(
      notificationForRoomEvent(
        event: event('room.chat.send', {
          'senderId': 'bob@example.com',
          'text': 'hello',
        }),
        roomName: '客厅',
        currentUserId: 'bob@example.com',
        currentRole: 'member',
        enabled: true,
      ),
      isNull,
    );
  });

  test('approval events target the right room members', () {
    final request = notificationForRoomEvent(
      event: event('room.request-song', {
        'requestedBy': 'member@example.com',
        'track': {'title': '海阔天空'},
      }),
      roomName: '客厅',
      currentUserId: 'owner@example.com',
      currentRole: 'owner',
      enabled: true,
    );
    expect(request?.kind, TogetherNotificationKind.approvalRequest);
    expect(request?.body, 'member 发起了点歌申请：《海阔天空》');

    final result = notificationForRoomEvent(
      event: event('room.request-review', {
        'requestedBy': 'member@example.com',
        'status': 'approved',
      }),
      roomName: '客厅',
      currentUserId: 'member@example.com',
      currentRole: 'member',
      enabled: true,
    );
    expect(result?.kind, TogetherNotificationKind.approvalResult);
    expect(result?.body, '你的点歌申请已通过');

    expect(
      notificationForRoomEvent(
        event: event('room.request-review', {
          'requestedBy': 'member@example.com',
          'status': 'rejected',
        }),
        roomName: '客厅',
        currentUserId: 'owner@example.com',
        currentRole: 'owner',
        enabled: true,
      ),
      isNull,
    );
  });

  test('disabled settings do not produce notifications', () {
    expect(
      notificationForRoomEvent(
        event: event('room.chat.send', {
          'senderId': 'alice@example.com',
          'text': 'hello',
        }),
        roomName: '客厅',
        currentUserId: 'bob@example.com',
        currentRole: 'member',
        enabled: false,
      ),
      isNull,
    );
  });
}
