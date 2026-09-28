import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/together/application/room_playback.dart';
import 'package:noramusic/features/together/application/room_session.dart';

import 'room_test_doubles.dart';

class RecordingPlayer extends PlayerNotifier {
  final played = <String>[];
  final controls = <(Duration, bool)>[];
  Completer<void>? loading;
  int cancelled = 0;
  int detached = 0;
  @override
  void attachRoom(
    String id, {
    Future<void> Function(String, Duration?)? control,
  }) {}
  @override
  void detachRoom(String id) => detached++;
  @override
  Future<void> stopRoomPlayback(String id) async {}
  @override
  Future<void> cancelRoomResolution(String id) async {
    cancelled++;
    if (loading case final value? when !value.isCompleted) value.complete();
  }

  @override
  Future<void> playRoomTrack(String id, Track track) async {
    played.add(track.key.toString());
    await loading?.future;
  }

  @override
  Future<void> applyRoomControl(
    String id,
    Duration position,
    bool playing,
  ) async {
    controls.add((position, playing));
  }
}

Future<void> flush() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  const room = 'room_abcdefgh0123456789';
  late StreamController<RoomEnvelope> events;
  late FakeRoomSocket socket;
  late RoomSession session;
  late RecordingPlayer player;
  late RoomPlaybackFollower follower;
  var localState = const PlayerState();
  Map<String, dynamic> snapshot(
    int version, {
    String current = 'a',
    bool playing = true,
    String owner = 'me',
  }) => {
    ...fakeSnapshotJson(roomId: room, ownerId: owner, version: version),
    'members': [
      {'userId': 'me', 'role': owner == 'me' ? 'owner' : 'member'},
    ],
    'serverTimeMs': 5000,
    'queue': [
      for (final id in ['a', 'b'])
        {
          'roomItemId': id,
          'position': id == 'a' ? 0 : 1,
          'requestedBy': owner,
          'track': {
            'schemaVersion': 1,
            'key': 'kw:$id',
            'title': id,
            'artistNames': ['Artist'],
            'durationMs': 200000,
          },
        },
    ],
    'playback': {
      'currentItemId': current,
      'serverTimeMs': 4000,
      'positionMs': 2000,
      'isPlaying': playing,
    },
  };
  void emit(Map<String, dynamic> json) => events.add(
    RoomEnvelope(
      type: 'room.snapshot',
      operationId: '',
      roomId: room,
      version: (json['room'] as Map)['version'] as int,
      payload: json,
    ),
  );

  setUp(() async {
    events = StreamController<RoomEnvelope>();
    socket = FakeRoomSocket(events);
    session = RoomSession(
      roomId: room,
      rest: FakeRoomsRestClient(roomId: room, ownerId: 'me', name: 'Test'),
      connectSocket: ({
        required String roomId,
        required int lastKnownVersion,
        required List<String> operationIds,
        String? accessCode,
      }) async => (socket: socket, events: events.stream),
      sessionClient: fakeCloudSessionClient('me'),
    );
    await session.connect();
    player = RecordingPlayer();
    localState = const PlayerState();
    follower = RoomPlaybackFollower(session, player, () => localState);
    addTearDown(() {
      follower.dispose();
      session.dispose();
    });
  });

  test(
    'real tracks prepare once and pause/seek follow without replay',
    () async {
      emit(snapshot(1));
      await flush();
      expect(player.played, ['kw:a']);
      expect(player.controls.single.$1.inMilliseconds, closeTo(3000, 200));
      expect(follower.status, LocalRoomPlaybackStatus.following);
      emit(snapshot(2, playing: false));
      await flush();
      expect(player.played, ['kw:a']);
      expect(player.controls.last, (const Duration(milliseconds: 2000), false));
    },
  );

  test(
    'new item cancels old resolve and never applies its old position',
    () async {
      player.loading = Completer<void>();
      emit(snapshot(1));
      await flush();
      emit(snapshot(2, current: 'b', playing: false));
      await flush();
      expect(player.cancelled, 1);
      expect(player.played, ['kw:a', 'kw:b']);
      expect(player.controls.length, 1);
      expect(player.controls.single.$2, isFalse);
    },
  );

  test('no source is local and retry never sends a room pause', () async {
    localState = const PlayerState(playbackError: '音源未激活');
    emit(snapshot(1));
    await flush();
    expect(follower.status, LocalRoomPlaybackStatus.blockedBySource);
    expect(socket.sent, isEmpty);
    localState = const PlayerState();
    follower.retry();
    await flush();
    expect(player.played.length, 2);
    expect(follower.status, LocalRoomPlaybackStatus.following);
    expect(socket.sent, isEmpty);
  });

  test('member cannot issue system media controls to the room', () async {
    emit(snapshot(1, owner: 'other'));
    await flush();
    await expectLater(
      follower.control('room.pause', null),
      throwsA(isA<RoomOpException>()),
    );
    expect(socket.sent, isEmpty);
  });

  test('dispose while preparing prevents late playback control', () async {
    player.loading = Completer<void>();
    emit(snapshot(1));
    await flush();
    follower.dispose();
    player.loading!.complete();
    await flush();
    expect(player.controls, isEmpty);
    // Replace with an inert follower for the shared teardown.
    follower = RoomPlaybackFollower(session, player, () => localState);
  });
}
