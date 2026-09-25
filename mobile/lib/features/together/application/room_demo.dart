import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

@immutable
class DemoTrack {
  const DemoTrack(
    this.id,
    this.title,
    this.artist, {
    required this.album,
    required this.durationSeconds,
    required this.assetPath,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationSeconds;
  final String assetPath;
}

const demoTracks = [
  DemoTrack(
    'demo-track-1',
    '夜曲',
    '周杰伦',
    album: '十一月的萧邦',
    durationSeconds: 226,
    assetPath: 'assets/together/s_r014.jpg',
  ),
  DemoTrack(
    'demo-track-2',
    'The Truth That You Leave',
    'Pianoboy高至豪',
    album: '默认专辑',
    durationSeconds: 223,
    assetPath: 'assets/together/s_r002.jpg',
  ),
  DemoTrack(
    'demo-track-3',
    '江南',
    '林俊杰',
    album: '第二天堂',
    durationSeconds: 267,
    assetPath: 'assets/together/s_r013.jpg',
  ),
  DemoTrack(
    'demo-track-4',
    '偏爱',
    '张芸京',
    album: '破天荒',
    durationSeconds: 212,
    assetPath: 'assets/together/s_r015.jpg',
  ),
  DemoTrack(
    'demo-track-5',
    '黄昏',
    '周传雄',
    album: 'Transfer',
    durationSeconds: 344,
    assetPath: 'assets/together/s_r017.jpg',
  ),
];

@immutable
class RoomQueueEntry {
  const RoomQueueEntry(this.id, this.track, this.requestedBy);
  final String id;
  final DemoTrack track;
  final String requestedBy;
}

@immutable
class DemoMember {
  const DemoMember(
    this.name, {
    required this.role,
    required this.color,
    this.online = true,
  });

  final String name;
  final String role;
  final Color color;
  final bool online;
}

@immutable
class RoomMessage {
  const RoomMessage(
    this.id,
    this.text, {
    this.system = false,
    this.author = '我',
  });

  final String id;
  final String text;
  final bool system;
  final String author;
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
    required this.members,
    required this.queue,
    required this.messages,
    this.requests = const [],
    this.playing = false,
    this.progressSeconds = 0,
    this.onlineCount = 1,
  });

  final String id;
  final String code;
  final String name;
  final bool isDuo;
  final bool isOwner;
  final String owner;
  final bool needApproval;
  final bool allowInvite;
  final List<DemoMember> members;
  final List<RoomQueueEntry> queue;
  final List<RoomQueueEntry> requests;
  final List<RoomMessage> messages;
  final bool playing;
  final int progressSeconds;
  final int onlineCount;

  DemoRoom copyWith({
    String? name,
    bool? needApproval,
    bool? allowInvite,
    List<DemoMember>? members,
    List<RoomQueueEntry>? queue,
    List<RoomQueueEntry>? requests,
    List<RoomMessage>? messages,
    bool? playing,
    int? progressSeconds,
  }) => DemoRoom(
    id: id,
    code: code,
    name: name ?? this.name,
    isDuo: isDuo,
    isOwner: isOwner,
    owner: owner,
    needApproval: isDuo ? false : (needApproval ?? this.needApproval),
    allowInvite: allowInvite ?? this.allowInvite,
    members: members ?? this.members,
    queue: queue ?? this.queue,
    requests: requests ?? this.requests,
    messages: messages ?? this.messages,
    playing: playing ?? this.playing,
    progressSeconds: progressSeconds ?? this.progressSeconds,
    onlineCount: onlineCount,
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
    for (final (id, code, name, online) in [
      ('demo-room-1', '836254', '深夜华语金曲房', 5),
      ('demo-room-2', '520131', '学习自习室·轻音乐', 3),
      ('demo-room-3', '775852', '周末嗨歌派对', 8),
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
        members: const [
          DemoMember('乐小星', role: '房主', color: Color(0xFF3B82F6)),
          DemoMember('我', role: '成员', color: Color(0xFF22D3EE)),
          DemoMember('Echo', role: '管理员', color: Color(0xFFF59E0B)),
          DemoMember('大圣', role: '成员', color: Color(0xFF34D399)),
          DemoMember('青柠', role: '成员', color: Color(0xFFF472B6)),
        ],
        queue: [
          RoomQueueEntry('$id-track-1', demoTracks[0], '乐小星'),
          RoomQueueEntry('$id-track-2', demoTracks[1], '乐小星'),
          RoomQueueEntry('$id-track-3', demoTracks[2], '大圣'),
          RoomQueueEntry('$id-track-4', demoTracks[3], '青柠'),
          RoomQueueEntry('$id-track-5', demoTracks[4], 'Echo'),
        ],
        messages: [
          RoomMessage('$id-welcome', '欢迎一起听歌', author: '乐小星'),
          RoomMessage('$id-message-1', '这首的前奏绝了', author: 'Echo'),
          RoomMessage('$id-message-2', '点一首海阔天空!', author: '大圣'),
        ],
        playing: true,
        progressSeconds: 32,
        onlineCount: online,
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
      members: const [DemoMember('我', role: '房主', color: Color(0xFF3B82F6))],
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
    _store(room.copyWith(queue: queue, progressSeconds: 0));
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
        progressSeconds: room.queue.length <= 1 ? 0 : room.progressSeconds,
      ),
    );
    return true;
  }

  bool sendMessage(String id, String text) {
    final room = state.room(id);
    if (room == null || text.trim().isEmpty) return false;
    _store(
      room.copyWith(
        messages: [
          ...room.messages,
          RoomMessage(_nextId(), text.trim(), author: '我'),
        ],
      ),
    );
    return true;
  }
}

final roomDemoProvider = NotifierProvider<RoomDemoNotifier, RoomHubState>(
  RoomDemoNotifier.new,
);
