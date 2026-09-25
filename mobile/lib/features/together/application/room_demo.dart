import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

@immutable
class DemoTrack {
  const DemoTrack(this.id, this.title, this.artist);
  final String id;
  final String title;
  final String artist;
}

const demoTracks = [
  DemoTrack('demo-track-1', '夜曲', '周杰伦'),
  DemoTrack('demo-track-2', '晴天', '周杰伦'),
  DemoTrack('demo-track-3', '起风了', '买辣椒也用券'),
];

@immutable
class RoomQueueEntry {
  const RoomQueueEntry(this.id, this.track, this.requestedBy);
  final String id;
  final DemoTrack track;
  final String requestedBy;
}

@immutable
class RoomMessage {
  const RoomMessage(this.id, this.text, {this.system = false});
  final String id;
  final String text;
  final bool system;
}

@immutable
class DemoRoom {
  const DemoRoom({
    required this.id,
    required this.code,
    required this.name,
    required this.isDuo,
    required this.isOwner,
    required this.owner,
    required this.needApproval,
    required this.allowInvite,
    required this.queue,
    required this.messages,
    this.requests = const [],
    this.playing = false,
  });

  final String id;
  final String code;
  final String name;
  final bool isDuo;
  final bool isOwner;
  final String owner;
  final bool needApproval;
  final bool allowInvite;
  final List<RoomQueueEntry> queue;
  final List<RoomQueueEntry> requests;
  final List<RoomMessage> messages;
  final bool playing;

  DemoRoom copyWith({
    String? name,
    bool? needApproval,
    bool? allowInvite,
    List<RoomQueueEntry>? queue,
    List<RoomQueueEntry>? requests,
    List<RoomMessage>? messages,
    bool? playing,
  }) => DemoRoom(
    id: id,
    code: code,
    name: name ?? this.name,
    isDuo: isDuo,
    isOwner: isOwner,
    owner: owner,
    needApproval: isDuo ? false : (needApproval ?? this.needApproval),
    allowInvite: allowInvite ?? this.allowInvite,
    queue: queue ?? this.queue,
    requests: requests ?? this.requests,
    messages: messages ?? this.messages,
    playing: playing ?? this.playing,
  );
}

@immutable
class RoomHubState {
  const RoomHubState({
    this.rooms = const {},
    this.recentIds = const [],
    this.currentId,
  });

  final Map<String, DemoRoom> rooms;
  final List<String> recentIds;
  final String? currentId;

  DemoRoom? room(String id) => rooms[id];
  DemoRoom? get current => currentId == null ? null : room(currentId!);
  DemoRoom? findCode(String code) {
    for (final room in rooms.values) {
      if (room.code == code) return room;
    }
    return null;
  }
}

class RoomDemoNotifier extends Notifier<RoomHubState> {
  int _sequence = 0;
  final _random = Random();

  @override
  RoomHubState build() {
    if (!kDebugMode) return const RoomHubState();
    final rooms = <String, DemoRoom>{};
    for (final (id, code, name) in [
      ('demo-room-1', '836254', '深夜华语金曲房'),
      ('demo-room-2', '520131', '学习自习室·轻音乐'),
      ('demo-room-3', '775852', '周末嗨歌派对'),
    ]) {
      rooms[id] = DemoRoom(
        id: id,
        code: code,
        name: name,
        isDuo: false,
        isOwner: false,
        owner: '乐小星',
        needApproval: true,
        allowInvite: true,
        queue: [
          RoomQueueEntry('$id-track-1', demoTracks[0], '乐小星'),
          RoomQueueEntry('$id-track-2', demoTracks[1], '乐小星'),
        ],
        messages: [RoomMessage('$id-welcome', '乐小星：欢迎一起听歌')],
      );
    }
    return RoomHubState(rooms: rooms, recentIds: rooms.keys.toList());
  }

  String nextCode() {
    String code;
    do {
      code = (100000 + _random.nextInt(900000)).toString();
    } while (state.findCode(code) != null);
    return code;
  }

  String _nextId() =>
      'demo-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';

  void _store(DemoRoom room) {
    state = RoomHubState(
      rooms: {...state.rooms, room.id: room},
      recentIds: state.recentIds,
      currentId: state.currentId,
    );
  }

  String? create({
    required String name,
    required String code,
    required bool isDuo,
    required bool needApproval,
    required bool allowInvite,
  }) {
    if (!kDebugMode ||
        name.trim().isEmpty ||
        name.trim().runes.length > 30 ||
        !RegExp(r'^[0-9]{6}$').hasMatch(code) ||
        state.findCode(code) != null) {
      return null;
    }
    final id = _nextId();
    final room = DemoRoom(
      id: id,
      code: code,
      name: name.trim(),
      isDuo: isDuo,
      isOwner: true,
      owner: '我',
      needApproval: !isDuo && needApproval,
      allowInvite: allowInvite,
      queue: const [],
      messages: [RoomMessage(_nextId(), '房间已创建', system: true)],
    );
    state = RoomHubState(
      rooms: {...state.rooms, id: room},
      recentIds: [id, ...state.recentIds.where((item) => item != id)],
      currentId: id,
    );
    return id;
  }

  String? join(String code) {
    if (!kDebugMode) return null;
    final room = state.findCode(code);
    if (room == null) return null;
    enter(room.id);
    return room.id;
  }

  bool enter(String id) {
    if (!kDebugMode || state.room(id) == null) return false;
    state = RoomHubState(
      rooms: state.rooms,
      recentIds: [id, ...state.recentIds.where((item) => item != id)],
      currentId: id,
    );
    return true;
  }

  void leave(String id, {bool dissolve = false}) {
    if (state.currentId != id) return;
    final room = state.room(id);
    if (room == null || (dissolve && !room.isOwner)) return;
    final rooms = {...state.rooms};
    if (dissolve) rooms.remove(id);
    state = RoomHubState(
      rooms: rooms,
      recentIds: dissolve
          ? state.recentIds.where((item) => item != id).toList()
          : state.recentIds,
    );
  }

  void removeRecent(String id) {
    state = RoomHubState(
      rooms: state.rooms,
      recentIds: state.recentIds.where((item) => item != id).toList(),
      currentId: state.currentId,
    );
  }

  void clearRecent() {
    state = RoomHubState(rooms: state.rooms, currentId: state.currentId);
  }

  bool updateSettings(String id, String name, bool approval, bool invite) {
    final room = state.room(id);
    if (room == null ||
        !room.isOwner ||
        name.trim().isEmpty ||
        name.trim().runes.length > 30) {
      return false;
    }
    _store(
      room.copyWith(
        name: name.trim(),
        needApproval: approval,
        allowInvite: invite,
      ),
    );
    return true;
  }

  bool togglePlayback(String id) {
    final room = state.room(id);
    if (room == null ||
        (room.isOwner == false && !room.isDuo) ||
        room.queue.isEmpty) {
      return false;
    }
    _store(room.copyWith(playing: !room.playing));
    return true;
  }

  bool skip(String id, int direction) {
    final room = state.room(id);
    if (room == null ||
        (!room.isOwner && !room.isDuo) ||
        room.queue.length < 2) {
      return false;
    }
    final queue = [...room.queue];
    if (direction > 0) {
      queue.add(queue.removeAt(0));
    } else {
      queue.insert(0, queue.removeLast());
    }
    _store(room.copyWith(queue: queue));
    return true;
  }

  bool requestTrack(String id, DemoTrack track) {
    final room = state.room(id);
    if (room == null) return false;
    final entry = RoomQueueEntry(_nextId(), track, '我');
    if (room.needApproval && !room.isOwner) {
      _store(room.copyWith(requests: [...room.requests, entry]));
    } else {
      _store(room.copyWith(queue: [...room.queue, entry]));
    }
    return true;
  }

  bool reviewRequest(String id, String entryId, {required bool approve}) {
    final room = state.room(id);
    if (room == null || !room.isOwner) return false;
    final matching = room.requests.where((item) => item.id == entryId).toList();
    if (matching.isEmpty) return false;
    _store(
      room.copyWith(
        requests: room.requests.where((item) => item.id != entryId).toList(),
        queue: approve ? [...room.queue, matching.single] : room.queue,
      ),
    );
    return true;
  }

  bool removeTrack(String id, String entryId) {
    final room = state.room(id);
    if (room == null || (!room.isOwner && !room.isDuo)) return false;
    _store(
      room.copyWith(
        queue: room.queue.where((item) => item.id != entryId).toList(),
        playing: room.queue.length <= 1 ? false : room.playing,
      ),
    );
    return true;
  }

  bool sendMessage(String id, String text) {
    final room = state.room(id);
    if (room == null || text.trim().isEmpty) return false;
    _store(
      room.copyWith(
        messages: [...room.messages, RoomMessage(_nextId(), text.trim())],
      ),
    );
    return true;
  }
}

final roomDemoProvider = NotifierProvider<RoomDemoNotifier, RoomHubState>(
  RoomDemoNotifier.new,
);
