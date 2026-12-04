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

String? _optionalNickname(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// 房间成员：用户 ID、角色（owner/admin/member）与可选昵称。
final class RoomMember {
  /// 以用户 ID、角色与可选昵称构造成员条目。
  const RoomMember({required this.userId, required this.role, this.nickname});

  final String userId;
  final String role;
  final String? nickname;

  /// 从服务端 JSON 解析成员。
  factory RoomMember.fromJson(Map<String, dynamic> json) => RoomMember(
    userId: json['userId'] as String,
    role: json['role'] as String,
    nickname: _optionalNickname(json['nickname']),
  );
}

/// 房间内共享的曲目快照（跨设备可还原为 [Track]，不含本地来源）。
final class RoomTrack {
  /// 以快照字段构造房间曲目。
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

  /// 由本地 Track 生成共享快照；local/demo 来源禁止进房间。
  factory RoomTrack.fromTrack(Track track) {
    if (track.key.sourceCode == SourceCode.local ||
        track.key.sourceCode.value == 'demo') {
      throw const RoomOpException('INVALID_TRACK_SNAPSHOT');
    }
    return RoomTrack.fromJson(SharedTrackSnapshot.fromTrack(track).toJson());
  }

  /// 还原为本地 [Track] 模型供播放器使用。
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

  /// 严格解析快照：校验 schema、键格式、标题与歌手非空；
  /// coverUrl 只接受 http(s)，其余非法值按字段丢弃或整体抛错。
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

  /// 序列化为共享快照 JSON（null 字段省略）。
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

/// 播放队列中的一项：房间条目 ID、曲目、位置与点歌人。
final class RoomQueueItem {
  /// 以条目字段构造队列项。
  const RoomQueueItem({
    required this.roomItemId,
    required this.track,
    required this.position,
    required this.requestedBy,
    this.requestedByNickname,
  });

  final String roomItemId;
  final RoomTrack track;
  final int position;
  final String requestedBy;
  final String? requestedByNickname;

  /// 从服务端 JSON 解析队列项。
  factory RoomQueueItem.fromJson(Map<String, dynamic> json) => RoomQueueItem(
    roomItemId: json['roomItemId'] as String,
    track: RoomTrack.fromJson(Map<String, dynamic>.from(json['track'] as Map)),
    position: json['position'] as int,
    requestedBy: json['requestedBy'] as String,
    requestedByNickname: _optionalNickname(json['requestedByNickname']),
  );
}

/// 待审批的点歌请求。
final class RoomSongRequest {
  /// 以请求 ID、点歌人与曲目构造。
  const RoomSongRequest({
    required this.requestId,
    required this.requestedBy,
    required this.track,
    this.requestedByNickname,
  });

  final String requestId;
  final String requestedBy;
  final RoomTrack track;
  final String? requestedByNickname;

  /// 从服务端 JSON 解析点歌请求。
  factory RoomSongRequest.fromJson(Map<String, dynamic> json) =>
      RoomSongRequest(
        requestId: json['requestId'] as String,
        requestedBy: json['requestedBy'] as String,
        track: RoomTrack.fromJson(
          Map<String, dynamic>.from(json['track'] as Map),
        ),
        requestedByNickname: _optionalNickname(json['requestedByNickname']),
      );
}

/// 房间聊天消息。
final class RoomChatMessage {
  /// 以消息 ID、发送者、文本与可选时间构造。
  const RoomChatMessage({
    required this.messageId,
    required this.senderId,
    required this.text,
    this.senderNickname,
    this.createdAt,
  });

  final String messageId;
  final String senderId;
  final String text;
  final String? senderNickname;
  final DateTime? createdAt;

  /// 从服务端 JSON 解析聊天消息。
  factory RoomChatMessage.fromJson(Map<String, dynamic> json) {
    final createdAt = json['createdAt'];
    return RoomChatMessage(
      messageId: json['messageId'] as String,
      senderId: json['senderId'] as String,
      text: json['text'] as String,
      senderNickname: _optionalNickname(json['senderNickname']),
      createdAt: createdAt is String ? DateTime.tryParse(createdAt) : null,
    );
  }
}

/// 房间共享播放状态：当前条目、进度、循环模式与服务端时钟。
final class RoomPlayback {
  /// 各字段带服务端默认值（列表循环、暂停、进度 0）。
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

  /// 从服务端 JSON 解析播放状态，缺省字段用默认值补齐。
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

/// 房间全量快照：配置、成员、队列、播放状态、消息与待审点歌。
final class RoomSnapshot {
  /// 以快照各字段构造（服务端 join/snapshot 响应一次给全）。
  const RoomSnapshot({
    required this.roomId,
    required this.name,
    required this.type,
    required this.status,
    required this.joinPolicy,
    required this.ownerId,
    this.ownerNickname,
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
  final String? ownerNickname;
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

  /// 是否为双人房间（duo 类型）。
  bool get isDuo => type == 'duo';

  /// 加入是否需要访问码。
  bool get codeRequired => joinPolicy == 'code_required';

  /// 从 REST/WS 快照响应解析；可选配置字段带服务端默认值。
  factory RoomSnapshot.fromJson(Map<String, dynamic> json) {
    final room = Map<String, dynamic>.from(json['room'] as Map);
    return RoomSnapshot(
      roomId: room['roomId'] as String,
      name: room['name'] as String,
      type: room['type'] as String,
      status: room['status'] as String? ?? 'active',
      joinPolicy: room['joinPolicy'] as String? ?? 'open',
      ownerId: room['ownerId'] as String,
      ownerNickname: _optionalNickname(room['ownerNickname']),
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
  /// 以信封字段构造；错误响应携带 [error]。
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

  /// 从 WS 帧 JSON 解析信封；可选字段缺省补默认值。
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

  /// 序列化为发送方向的信封（错误由服务端下行，不在此列出）。
  Map<String, dynamic> toJson() => {
    'type': type,
    'operationId': operationId,
    'roomId': roomId,
    'version': version,
    'payload': payload,
  };
}

/// 信封内携带的服务端线协议错误。
final class RoomWireError {
  /// 以错误码、可选消息与可重试标记构造。
  const RoomWireError({
    required this.code,
    this.message,
    this.retryable = false,
  });

  final String code;
  final String? message;
  final bool retryable;

  /// 从错误对象 JSON 解析，缺码按 UNKNOWN 处理。
  factory RoomWireError.fromJson(Map<String, dynamic> json) => RoomWireError(
    code: json['code'] as String? ?? 'UNKNOWN',
    message: json['message'] as String?,
    retryable: json['retryable'] == true,
  );
}

/// 服务端拒绝的业务错误（room.error 或 REST 错误信封）。
class RoomOpException implements Exception {
  /// 以业务错误码和可选消息构造。
  const RoomOpException(this.code, {this.message});

  final String code;
  final String? message;

  /// 输出便于日志排查的异常描述。
  @override
  String toString() => 'RoomOpException($code)';
}

/// operationId 生成器：`op-<毫秒时间戳>-<序号>-<随机段>`，
/// 满足服务端 4-128 位 [A-Za-z0-9_-] 约束且会话内唯一。
class OperationIdGenerator {
  /// 可注入 [random] 以便测试固定输出。
  OperationIdGenerator({Random? random}) : _random = random ?? Random();

  final Random _random;
  int _sequence = 0;

  /// 生成下一个幂等操作 ID（时间戳 + 会话内自增 + 随机尾段）。
  String next() {
    _sequence++;
    final stamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final tail = _random.nextInt(1 << 20).toRadixString(36).padLeft(4, '0');
    return 'op-$stamp-${_sequence.toRadixString(36)}-$tail';
  }
}

/// 房间 REST 客户端（创建 / 加入 / 快照），全部走鉴权通道。
class RoomsRestClient {
  /// 绑定提供鉴权通道的会话客户端。
  RoomsRestClient(this._session);

  final CloudSessionClient _session;

  /// 创建房间；accessCode 非空时自动改为需要口令加入。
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

  /// 加入房间（可带访问码），成功后返回完整快照。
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

  /// 拉取房间当前全量快照（重连或掉线补偿用）。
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
  /// 发送一条已编码的房间消息。
  void send(Map<String, dynamic> message);
  /// 关闭底层连接。
  void close();
}

/// 房间 WS 连接器签名：握手时携带已知版本与待确认操作 ID，
/// 返回套接字与解析后的信封事件流。
typedef RoomSocketConnector =
    Future<({RoomSocket socket, Stream<RoomEnvelope> events})> Function({
      required String roomId,
      required int lastKnownVersion,
      required List<String> operationIds,
      String? accessCode,
    });

/// dart:io WebSocket 的 [RoomSocket] 实现，消息以 JSON 文本帧收发。
class _IoRoomSocket implements RoomSocket {
  /// 包装已建立的原生 WebSocket。
  _IoRoomSocket(this._socket);

  final WebSocket _socket;

  /// 发送 JSON 帧；连接不在 open 状态时立即报 NOT_CONNECTED。
  @override
  void send(Map<String, dynamic> message) {
    if (_socket.readyState != WebSocket.open) {
      throw const RoomOpException('NOT_CONNECTED');
    }
    _socket.add(jsonEncode(message));
  }

  /// 关闭原生连接。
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
    // 原生 WebSocket 握手失败只会得到笼统的传输错误；先用 REST 探测一次，
    // 保留结构化的 401/403/410 错误语义供上层区分。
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
