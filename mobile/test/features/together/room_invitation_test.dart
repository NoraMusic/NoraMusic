import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/features/together/application/room_invitation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const roomId = 'room_abcdefgh0123456789';
  final service = RoomInvitationService(
    currentServer: () => 'http://localhost:8090/nora',
  );

  test('invitation round trip preserves server subpath and optional code', () {
    final invite = service.create(roomId, accessCode: 'secret_fixture');
    final decoded = service.decode(invite.text('一起听 / 测试房间'));
    expect(decoded.roomId, roomId);
    expect(decoded.server.toString(), 'http://localhost:8090/nora/');
    expect(decoded.accessCode, 'secret_fixture');
    expect(
      service.decode(service.create(roomId).text('Room')).accessCode,
      isNull,
    );
    expect(service.decode(roomId).roomId, roomId);
  });

  test('foreign server cannot silently change account destination', () {
    final invite = RoomInvitation(
      roomId: roomId,
      server: Uri.parse('https://other.invalid/'),
    );
    expect(
      () => service.decode(invite.link),
      throwsA(
        isA<ServiceFailure>().having(
          (e) => e.code,
          'code',
          'ROOM_INVITATION_SERVER_MISMATCH',
        ),
      ),
    );
  });

  test(
    'malformed, ambiguous and credential-bearing invitations are rejected',
    () {
      final valid = service.create(roomId).link;
      for (final text in [
        '',
        'room_short',
        '$valid\n$valid',
        '$valid&room=$roomId',
        '$valid&token=fixture',
        '$valid#fragment',
        RoomInvitation(
          roomId: roomId,
          server: Uri.parse('https://user:pass@example.invalid/'),
        ).link,
        RoomInvitation(roomId: roomId, server: Uri.parse('file:///tmp/')).link,
        RoomInvitation(
          roomId: roomId,
          server: Uri.parse('https://example.invalid/'),
          accessCode: 'bad',
        ).link,
      ]) {
        expect(
          () => RoomInvitation.parse(text),
          throwsA(isA<ServiceFailure>()),
        );
      }
    },
  );

  test(
    'system share gets invitation text and propagates failure for retry',
    () async {
      const channel = MethodChannel('noramusic/system');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      MethodCall? received;
      messenger.setMockMethodCallHandler(channel, (call) async {
        received = call;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final call = ServiceCall();
      addTearDown(call.finish);
      final text = service.create(roomId).text('Room');
      await service.share(text, call);
      expect(received!.method, 'shareText');
      expect(received!.arguments, {'text': text});
      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(code: 'FAILED');
      });
      expect(service.share(text, call), throwsA(isA<PlatformException>()));
    },
  );
}
