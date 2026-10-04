/// 一起听房间协议模型与编解码。
///
/// 契约以 Go 实现为准（backend/internal/server/rooms.go、catalog.go），
/// 与 docs/详细开发设计文档/16 的差异（track.key 为字符串、roomItemId、
/// currentItemId、无增量补差等）已在 P2-08 交接文档记录。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/domain/models/shared_track_snapshot.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

final class RoomMember {
  const RoomMember({required this.userId, required this.role});

  final String userId;
  final String role;

  factory RoomMember.fromJson(Map<String, dynamic> json) => RoomMember(
    userId: json['userId'] as String,
    role: json['role'] as String,
  );
}

final class RoomTrack {
  const RoomTrack({
    required this.key,
    required this.title,
    required this.artistNames,
    this.albumTitle,
    this.durationMs,
    this.coverUrl,
  });

  /// `"<sourceCode>:<remoteSongId>"`，source 禁止 `local`。
  final String key;
  final String title;
  final List<String> artistNames;
  final String? albumTitle;
  final int? durationMs;
  final String? coverUrl;

  factory RoomTrack.fromTrack(Track track) {
    if (track.key.sourceCode == SourceCode.local ||
        track.key.sourceCode.value == 'demo') {
      throw const RoomOpException('INVALID_TRACK_SNAPSHOT');
    }
    return RoomTrack.fromJson(SharedTrackSnapshot.fromTrack(track).toJson());
  }

  Track toTrack() => Track(
    key: SongKey.parse(key),
    title: title,
    artists: [for (final name in artistNames) ArtistRef(name: name)],
    album: albumTitle == null ? null : AlbumRef(title: albumTitle!),
    duration: durationMs == null ? null : Duration(milliseconds: durationMs!),
    coverUrl: coverUrl == null ? null : Uri.tryParse(coverUrl!),
    sourceLabel: SongKey.parse(key).sourceCode.value,
    createdAt: DateTime.now().toUtc(),
    updatedAt: DateTime.now().toUtc(),
  );

  factory RoomTrack.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != 1) {
      throw const FormatException('Invalid track snapshot schema');
    }
    final key = json['key'];
    final title = json['title'];
    final artists = json['artistNames'];
    if (key is! String ||
        !key.contains(':') ||
        key.startsWith('local:') ||
        title is! String ||
        title.trim().isEmpty ||
        artists is! List ||
        artists.isEmpty ||
        artists.any((name) => name is! String || name.trim().isEmpty)) {
      throw const FormatException('Invalid track snapshot');
    }
    final durationMs = json['durationMs'];
    final coverUrl = json['coverUrl'];
    return RoomTrack(
      key: key,
      title: title,
      artistNames: List<String>.from(artists),
      albumTitle: json['albumTitle'] as String?,
      durationMs: durationMs is int && durationMs >= 0 ? durationMs : null,
      coverUrl:
          coverUrl is String &&
              (coverUrl.startsWith('http://') ||
                  coverUrl.startsWith('https://'))
          ? coverUrl
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'key': key,
    'title': title,
    'artistNames': artistNames,
    if (albumTitle != null) 'albumTitle': albumTitle,
    if (durationMs != null) 'durationMs': durationMs,
    if (coverUrl != null) 'coverUrl': coverUrl,
  };
}

final class RoomQueueItem {
  const RoomQueueItem({
    required this.roomItemId,
    required this.track,
    required this.position,
    required this.requestedBy,
  });

  final String roomItemId;
  final RoomTrack track;
  final int position;
  final String requestedBy;

  factory RoomQueueItem.fromJson(Map<String, dynamic> json) => RoomQueueItem(
    roomItemId: json['roomItemId'] as String,
    track: RoomTrack.fromJson(Map<String, dynamic>.from(json['track'] as Map)),
    position: json['position'] as int,
    requestedBy: json['requestedBy'] as String,
  );
}

final class RoomSongRequest {
  const RoomSongRequest({
    required this.requestId,
    required this.requestedBy,
    required this.track,
  });

  final String requestId;
  final String requestedBy;
  final RoomTrack track;

  factory RoomSongRequest.fromJson(Map<String, dynamic> json) =>
      RoomSongRequest(
        requestId: json['requestId'] as String,
        requestedBy: json['requestedBy'] as String,
        track: RoomTrack.fromJson(
          Map<String, dynamic>.from(json['track'] as Map),
        ),
      );
}

final class RoomChatMessage {
  const RoomChatMessage({
    required this.messageId,
    required this.senderId,
    required this.text,
    this.createdAt,
  });

  final String messageId;
  final String senderId;
  final String text;
  final DateTime? createdAt;

  factory RoomChatMessage.fromJson(Map<String, dynamic> json) {
    final createdAt = json['createdAt'];
    return RoomChatMessage(
      messageId: json['messageId'] as String,
      senderId: json['senderId'] as String,
      text: json['text'] as String,
      createdAt: createdAt is String ? DateTime.tryParse(createdAt) : null,
    );
  }
}

final class RoomPlayback {
  const RoomPlayback({
    this.currentItemId = '',
    this.positionMs = 0,
    this.serverTimeMs = 0,
    this.isPlaying = false,
    this.mode = 'listLoop',
  });

  final String currentItemId;
  final int positionMs;

  /// 服务端时钟（epoch ms），用于本地推算当前进度。
  final int serverTimeMs;
  final bool isPlaying;
  final String mode;

  factory RoomPlayback.fromJson(Map<String, dynamic> json) => RoomPlayback(
    currentItemId: json['currentItemId'] as String? ?? '',
    positionMs: json['positionMs'] as int? ?? 0,
    serverTimeMs: json['serverTimeMs'] as int? ?? 0,
    isPlaying: json['isPlaying'] as bool? ?? false,
    mode: json['mode'] as String? ?? 'listLoop',
  );

  /// 以 [nowMs]（本机时钟，须与服务端时钟大致对齐）推算播放进度。
  int elapsedMs(int nowMs) =>
      isPlaying ? positionMs + max(0, nowMs - serverTimeMs) : positionMs;
}

final class RoomSnapshot {
  const RoomSnapshot({
    required this.roomId,
    required this.name,
    required this.type,
    required this.status,
    required this.joinPolicy,
    required this.ownerId,
    required this.playbackPermission,
    required this.songRequestPolicy,
    required this.version,
    required this.members,
    required this.queue,
    required this.playback,
    required this.messages,
    required this.requests,
    this.serverNowMs,
  });

  final String roomId;
  final String name;
  final String type;
  final String status;
  final String joinPolicy;
  final String ownerId;
  final String playbackPermission;
  final String songRequestPolicy;
  final int version;
  final List<RoomMember> members;
  final List<RoomQueueItem> queue;
  final RoomPlayback playback;
  final List<RoomChatMessage> messages;

  /// 待审核点歌；服务端只向 owner/admin 下发。
  final List<RoomSongRequest> requests;
  final int? serverNowMs;

  bool get isDuo => type == 'duo';

  bool get codeRequired => joinPolicy == 'code_required';

  factory RoomSnapshot.fromJson(Map<String, dynamic> json) {
    final room = Map<String, dynamic>.from(json['room'] as Map);
    return RoomSnapshot(
      roomId: room['roomId'] as String,
      name: room['name'] as String,
      type: room['type'] as String,
      status: room['status'] as String? ?? 'active',
      joinPolicy: room['joinPolicy'] as String? ?? 'open',
      ownerId: room['ownerId'] as String,
      playbackPermission:
          room['playbackPermission'] as String? ?? 'owner_admin',
      songRequestPolicy: room['songRequestPolicy'] as String? ?? 'approval',
      version: room['version'] as int,
      serverNowMs: json['serverTimeMs'] as int?,
      members: [
        for (final member in (json['members'] as List? ?? const []))
          RoomMember.fromJson(Map<String, dynamic>.from(member as Map)),
      ],
      queue: [
        for (final item in (json['queue'] as List? ?? const []))
          RoomQueueItem.fromJson(Map<String, dynamic>.from(item as Map)),
      ],
      playback: RoomPlayback.fromJson(
        Map<String, dynamic>.from((json['playback'] as Map?) ?? const {}),
      ),
      messages: [
        for (final message in (json['messages'] as List? ?? const []))
          RoomChatMessage.fromJson(Map<String, dynamic>.from(message as Map)),
      ],
      requests: [
        for (final request in (json['requests'] as List? ?? const []))
          RoomSongRequest.fromJson(Map<String, dynamic>.from(request as Map)),
      ],
    );
  }
}

/// WebSocket / 回执统一信封。
final class RoomEnvelope {
  const RoomEnvelope({
    required this.type,
    required this.operationId,
    required this.roomId,
    required this.version,
    this.payload = const {},
    this.error,
  });

  final String type;
  final String operationId;
  final String roomId;
  final int version;
  final Map<String, dynamic> payload;
  final RoomWireError? error;

  factory RoomEnvelope.fromJson(Map<String, dynamic> json) {
    final payload = json['payload'];
    final error = json['error'];
    return RoomEnvelope(
      type: json['type'] as String,
      operationId: json['operationId'] as String? ?? '',
      roomId: json['roomId'] as String? ?? '',
      version: json['version'] as int? ?? 0,
      payload: payload is Map ? Map<String, dynamic>.from(payload) : const {},
      error: error is Map
          ? RoomWireError.fromJson(Map<String, dynamic>.from(error))
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'operationId': operationId,
    'roomId': roomId,
    'version': version,
    'payload': payload,
  };
}

final class RoomWireError {
  const RoomWireError({
    required this.code,
    this.message,
    this.retryable = false,
  });

  final String code;
  final String? message;
  final bool retryable;

  factory RoomWireError.fromJson(Map<String, dynamic> json) => RoomWireError(
    code: json['code'] as String? ?? 'UNKNOWN',
    message: json['message'] as String?,
    retryable: json['retryable'] == true,
  );
}

/// 服务端拒绝的业务错误（room.error 或 REST 错误信封）。
class RoomOpException implements Exception {
  const RoomOpException(this.code, {this.message});

  final String code;
  final String? message;

  @override
  String toString() => 'RoomOpException($code)';
}

/// operationId 生成器：`op-<毫秒时间戳>-<序号>-<随机段>`，
/// 满足服务端 4-128 位 [A-Za-z0-9_-] 约束且会话内唯一。
class OperationIdGenerator {
  OperationIdGenerator({Random? random}) : _random = random ?? Random();

  final Random _random;
  int _sequence = 0;

  String next() {
    _sequence++;
    final stamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final tail = _random.nextInt(1 << 20).toRadixString(36).padLeft(4, '0');
    return 'op-$stamp-${_sequence.toRadixString(36)}-$tail';
  }
}

/// 房间 REST 客户端（创建 / 加入 / 快照），全部走鉴权通道。
class RoomsRestClient {
  RoomsRestClient(this._session);

  final CloudSessionClient _session;

  Future<({String roomId, String name, String type, int version})> createRoom({
    required String operationId,
    required String name,
    required bool duo,
    String playbackPermission = 'owner_admin',
    String songRequestPolicy = 'approval',
    String? accessCode,
  }) async {
    final code = accessCode?.trim() ?? '';
    final data = await _session.sendAuthed(
      'POST',
      ['api', 'v1', 'rooms'],
      body: {
        'operationId': operationId,
        'name': name,
        'type': duo ? 'duo' : 'multi',
        'playbackPermission': playbackPermission,
        'songRequestPolicy': songRequestPolicy,
        'joinPolicy': code.isEmpty ? 'open' : 'code_required',
        if (code.isNotEmpty) 'accessCode': code,
      },
    );
    final room = Map<String, dynamic>.from(data['room'] as Map);
    return (
      roomId: room['roomId'] as String,
      name: room['name'] as String,
      type: room['type'] as String,
      version: room['version'] as int,
    );
  }

  Future<RoomSnapshot> joinRoom({
    required String operationId,
    required String roomId,
    String? accessCode,
  }) async {
    final code = accessCode?.trim() ?? '';
    final data = await _session.sendAuthed(
      'POST',
      ['api', 'v1', 'rooms', 'join'],
      body: {
        'operationId': operationId,
        'roomId': roomId,
        if (code.isNotEmpty) 'accessCode': code,
      },
    );
    return RoomSnapshot.fromJson(
      Map<String, dynamic>.from(data['room'] as Map),
    );
  }

  Future<RoomSnapshot> fetchSnapshot(String roomId) async {
    final data = await _session.sendAuthed('GET', [
      'api',
      'v1',
      'rooms',
      roomId,
    ]);
    return RoomSnapshot.fromJson(data);
  }
}

/// 房间 WebSocket 通道抽象（测试注入替身）。
abstract interface class RoomSocket {
  void send(Map<String, dynamic> message);
  void close();
}

typedef RoomSocketConnector =
    Future<({RoomSocket socket, Stream<RoomEnvelope> events})> Function({
      required String roomId,
      required int lastKnownVersion,
      required List<String> operationIds,
      String? accessCode,
    });

class _IoRoomSocket implements RoomSocket {
  _IoRoomSocket(this._socket);

  final WebSocket _socket;

  @override
  void send(Map<String, dynamic> message) {
    if (_socket.readyState != WebSocket.open) {
      throw const RoomOpException('NOT_CONNECTED');
    }
    _socket.add(jsonEncode(message));
  }

  @override
  void close() => _socket.close();
}

/// 生产连接器：dart:io WebSocket，握手带 Authorization header；
/// 连接成功后立即发出首帧 room.join（服务端要求 10 秒内到达）。
RoomSocketConnector ioRoomSocketConnector(CloudSessionClient session) {
  return ({
    required String roomId,
    required int lastKnownVersion,
    required List<String> operationIds,
    String? accessCode,
  }) async {
    await session.ready;
    final partition = session.partition;
    final expiry = session.data.expiresAt;
    if (expiry != null &&
        expiry.isBefore(DateTime.now().add(const Duration(seconds: 30)))) {
      await session.refresh();
    }
    if (partition != session.partition) {
      throw const RoomOpException('SESSION_CLOSED');
    }
    // REST preserves structured 401/403/410 responses that a failed native
    // WebSocket handshake otherwise reduces to a generic transport error.
    await session.sendAuthed('GET', ['api', 'v1', 'rooms', roomId]);
    if (partition != session.partition) {
      throw const RoomOpException('SESSION_CLOSED');
    }
    final url = session.endpoint([
      'api',
      'v1',
      'rooms',
      roomId,
      'ws',
    ], websocket: true);
    final token = session.data.accessToken;
    if (token == null) {
      throw const RoomOpException('NOT_LOGGED_IN');
    }
    var expired = false;
    final connection =
        WebSocket.connect(
          url.toString(),
          headers: {'Authorization': 'Bearer $token'},
        ).then((socket) {
          if (expired || partition != session.partition) {
            socket.close();
            throw const RoomOpException('SESSION_CLOSED');
          }
          return socket;
        });
    final socket = await connection.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        expired = true;
        throw const RoomOpException('CONNECT_FAILED');
      },
    );
    final controller = StreamController<RoomEnvelope>();
    socket.listen(
      (raw) {
        if (raw is! String) return;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            controller.add(RoomEnvelope.fromJson(decoded));
          }
        } on FormatException {
          // 非法帧丢弃，连接继续。
        } on TypeError {
          controller.addError(const RoomOpException('INVALID_RESPONSE'));
        }
      },
      onError: controller.addError,
      onDone: controller.close,
      cancelOnError: true,
    );
    final result = _IoRoomSocket(socket);
    result.send({
      'type': 'room.join',
      'operationId': OperationIdGenerator().next(),
      'roomId': roomId,
      'version': 0,
      'payload': {
        'lastKnownVersion': lastKnownVersion,
        if (operationIds.isNotEmpty) 'operationIds': operationIds,
        if (accessCode != null && accessCode.isNotEmpty)
          'accessCode': accessCode,
      },
    });
    return (socket: result, events: controller.stream);
  };
}
