import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/data/cloud/cloud_session_store.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_hub_providers.dart';

import 'room_test_doubles.dart';

const room = 'room_abcdefgh0123456789';

class IdentitySession extends CloudSessionClient {
  IdentitySession()
    : super(
        transport: FakeCloudHttpTransport(),
        store: InMemoryCloudSessionStore(null),
      );
  String user = 'one';
  @override
  CloudSessionData get data => CloudSessionData(
    serverUrl: 'http://localhost/',
    accessToken: 'fixture',
    account: CloudAccountInfo(
      id: user,
      email: 'fixture@example.invalid',
      role: 'user',
    ),
  );
  @override
  bool get loggedIn => true;
  @override
  String? get baseUrl => data.serverUrl;
  void switchUser() {
    user = 'two';
    notifyListeners();
  }
}

class RetryRest extends FakeRoomsRestClient {
  RetryRest() : super(roomId: room, ownerId: 'one', name: 'Room');
  final operations = <String>[];
  Completer<void>? wait;
  bool fail = true;
  @override
  Future<({String roomId, String name, String type, int version})> createRoom({
    required String operationId,
    required String name,
    required bool duo,
    String playbackPermission = 'owner_admin',
    String songRequestPolicy = 'approval',
    String? accessCode,
  }) async {
    operations.add(operationId);
    await wait?.future;
    if (fail) {
      fail = false;
      throw const CloudTransportException('NETWORK_UNAVAILABLE');
    }
    return (roomId: room, name: name, type: 'multi', version: 1);
  }
}

void main() {
  test(
    'create retries the same operation, identity switch closes and isolates',
    () async {
      final client = IdentitySession();
      final rest = RetryRest();
      final socket = FakeRoomSocketConnector(roomId: room, ownerId: 'one');
      final container = ProviderContainer(
        overrides: [
          cloudSessionProvider.overrideWithValue(client),
          roomHubStoreProvider.overrideWithValue(FakeRoomHubStore([])),
          roomsRestClientProvider.overrideWithValue(rest),
          roomSocketConnectorProvider.overrideWithValue(socket.connect),
        ],
      );
      addTearDown(() {
        container.dispose();
        client.dispose();
      });
      final hub = container.read(roomHubProvider.notifier);
      await hub.recentsReady;
      Future<String?> create() => hub.createRoom(
        name: 'Room',
        duo: false,
        accessCode: '',
        allowInvite: true,
        playbackPermission: 'owner_admin',
        songRequestPolicy: 'approval',
      );
      expect(await create(), 'NETWORK_UNAVAILABLE');
      expect(await create(), isNull);
      expect(rest.operations[0], rest.operations[1]);
      final session = container.read(roomHubProvider).session(room)!;
      client.switchUser();
      expect(container.read(roomHubProvider).sessions, isEmpty);
      expect(container.read(roomHubProvider).recentRefs, isEmpty);
      expect(session.canSubmit, isFalse);
    },
  );

  test('cancelled create does not open a late returned room', () async {
    final client = IdentitySession();
    final rest = RetryRest()
      ..fail = false
      ..wait = Completer<void>();
    final socket = FakeRoomSocketConnector(roomId: room, ownerId: 'one');
    final container = ProviderContainer(
      overrides: [
        cloudSessionProvider.overrideWithValue(client),
        roomHubStoreProvider.overrideWithValue(FakeRoomHubStore([])),
        roomsRestClientProvider.overrideWithValue(rest),
        roomSocketConnectorProvider.overrideWithValue(socket.connect),
      ],
    );
    addTearDown(() {
      container.dispose();
      client.dispose();
    });
    final hub = container.read(roomHubProvider.notifier);
    await hub.recentsReady;
    final creating = hub.createRoom(
      name: 'Room',
      duo: false,
      accessCode: '',
      allowInvite: true,
      playbackPermission: 'owner_admin',
      songRequestPolicy: 'approval',
    );
    await Future<void>.delayed(Duration.zero);
    hub.cancelEntry();
    rest.wait!.complete();
    expect(await creating, 'SESSION_CLOSED');
    expect(container.read(roomHubProvider).sessions, isEmpty);
    expect(socket.connections, isEmpty);
  });

  test(
    'safe shared tracks reject local and never contain resolver payload',
    () {
      final track = RoomTrack(
        key: 'kw:123',
        title: 'Track',
        artistNames: ['Artist'],
      ).toTrack();
      final snapshot = RoomTrack.fromTrack(track).toJson();
      expect(snapshot.keys, isNot(contains('providerPayload')));
      expect(snapshot.keys, isNot(contains('url')));
      expect(snapshot['key'], 'kw:123');
      expect(
        () => RoomTrack.fromTrack(
          const RoomTrack(
            key: 'local:123',
            title: 'Local',
            artistNames: ['Artist'],
          ).toTrack(),
        ),
        throwsA(isA<RoomOpException>()),
      );
    },
  );
}
