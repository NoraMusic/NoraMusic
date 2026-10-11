import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_session.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

/// 本机跟随播放的状态：正常跟随、音源解析中、音源不可用被阻塞、离线。
enum LocalRoomPlaybackStatus { following, resolving, blockedBySource, offline }

/// 本设备只跟随房间的权威播放指令；本机失败绝不暂停房间。
/// 音频引擎的所有权仍归常规播放器，本类只负责下发跟随动作。
class RoomPlaybackFollower extends ChangeNotifier {
  /// 绑定房间会话与常规播放器：监听会话变化，并把播放控制权挂到房间。
  RoomPlaybackFollower(this.session, this.player, this.readPlayer) {
    session.addListener(_changed);
    player.attachRoom(session.roomId, control: control);
    scheduleMicrotask(_changed);
  }
  final RoomSession session;
  final PlayerNotifier player;
  final PlayerState Function() readPlayer;
  LocalRoomPlaybackStatus status = LocalRoomPlaybackStatus.offline;
  String? error;
  String? _item;
  RoomPlayback? _last;
  bool _disposed = false;
  bool _running = false;
  bool _dirty = false;
  String? _advancedItem;
  Timer? _endTimer;

  /// 提交播放控制：仅主持人/管理员、或房间允许全员控制时可用；
  /// next/previous 先在房间队列内换算出目标条目，再转成 room.play 提交，
  /// 未指定位置时按服务端时钟推算当前播放进度，保证切歌后时间轴连续。
  Future<void> control(String type, Duration? position) async {
    final snapshot = session.snapshot;
    if (_disposed || snapshot == null) return;
    final me = session.sessionClient.data.account?.id;
    final role = snapshot.members
        .where((member) => member.userId == me)
        .map((member) => member.role)
        .firstOrNull;
    final privileged = role == 'owner' || role == 'admin';
    if (!privileged && snapshot.playbackPermission != 'all_members') {
      throw const RoomOpException('ROOM_FORBIDDEN');
    }
    var itemId = snapshot.playback.currentItemId;
    var positionMs =
        position?.inMilliseconds ??
        snapshot.playback.elapsedMs(session.serverNowMs);
    if (type == 'next' || type == 'previous') {
      if (snapshot.queue.isEmpty) return;
      final index = snapshot.queue.indexWhere(
        (item) => item.roomItemId == itemId,
      );
      final next = (index + (type == 'next' ? 1 : -1)) % snapshot.queue.length;
      itemId = snapshot.queue[next].roomItemId;
      positionMs = 0;
      type = 'room.play';
    }
    await session.submit(type, {
      'roomItemId': itemId,
      'positionMs': positionMs,
    });
  }

  /// 依据共享时间轴为当前条目安排曲末自动切歌定时器。
  void _scheduleEnd(RoomQueueItem item, RoomPlayback playback) {
    _endTimer?.cancel();
    if (!playback.isPlaying || (item.track.durationMs ?? 0) <= 0) return;
    // 只有主持人按共享时间轴推进切歌，即使本机没有可用音源；
    // 普通成员绝不自行推进队列，避免多端重复提交 next。
    if (session.snapshot?.ownerId != session.sessionClient.data.account?.id) {
      return;
    }
    final remaining =
        item.track.durationMs! - playback.elapsedMs(session.serverNowMs);
    _endTimer = Timer(
      Duration(milliseconds: remaining.clamp(100, 86400000)),
      () async {
        if (_disposed ||
            session.snapshot?.playback.currentItemId != item.roomItemId ||
            !session.snapshot!.playback.isPlaying) {
          return;
        }
        if (!session.canSubmit) {
          if (session.state.connection == RoomConnectionStatus.online) {
            _endTimer = Timer(
              const Duration(seconds: 1),
              () => _scheduleEnd(item, playback),
            );
          }
          return;
        }
        final identity = '${item.roomItemId}:${playback.serverTimeMs}';
        if (_advancedItem == identity) return;
        _advancedItem = identity;
        try {
          await control('next', null);
        } catch (_) {
          _advancedItem = null;
          if (!_disposed) _scheduleEnd(item, playback);
        }
      },
    );
  }

  /// 手动重试：清空上次跟随记录后重新触发一次同步（音源恢复后使用）。
  void retry() {
    _item = null;
    _last = null;
    _changed();
  }

  /// 会话变化入口：连接断开或房间关闭时解除绑定；播放指令有实质变化时
  /// 标记脏并驱动 _follow 循环。
  void _changed() {
    if (_disposed) return;
    final state = session.state;
    if (state.roomClosed || state.connection == RoomConnectionStatus.closed) {
      _endTimer?.cancel();
      player.detachRoom(session.roomId);
      status = LocalRoomPlaybackStatus.offline;
      notifyListeners();
      return;
    }
    if (state.connection != RoomConnectionStatus.online) {
      _endTimer?.cancel();
      _last = null;
      status = LocalRoomPlaybackStatus.offline;
      notifyListeners();
      return;
    }
    final next = session.snapshot?.playback;
    if (next == null) return;
    if (_last != null &&
        _last!.currentItemId == next.currentItemId &&
        _last!.serverTimeMs == next.serverTimeMs &&
        _last!.positionMs == next.positionMs &&
        _last!.isPlaying == next.isPlaying) {
      return;
    }
    _last = next;
    if (_running && _item != next.currentItemId) {
      unawaited(
        player.cancelRoomResolution(session.roomId).catchError((Object _) {}),
      );
    }
    _dirty = true;
    if (!_running) unawaited(_follow());
  }

  /// 跟随主循环：解析音源、对齐服务端时间轴并应用播/停纠偏；
  /// 循环期间到达的新控制指令置脏，在下一轮迭代生效。
  Future<void> _follow() async {
    _running = true;
    try {
      while (_dirty && !_disposed) {
        _dirty = false;
        final snapshot = session.snapshot;
        if (snapshot == null ||
            session.state.connection != RoomConnectionStatus.online) {
          break;
        }
        final playback = snapshot.playback;
        final item = snapshot.queue
            .where((item) => item.roomItemId == playback.currentItemId)
            .firstOrNull;
        if (item == null) {
          await player.stopRoomPlayback(session.roomId);
          _item = null;
          status = LocalRoomPlaybackStatus.following;
          error = null;
          notifyListeners();
          continue;
        }
        status = LocalRoomPlaybackStatus.resolving;
        error = null;
        notifyListeners();
        _scheduleEnd(item, playback);
        if (_item != item.roomItemId) {
          _item = item.roomItemId;
          await player.playRoomTrack(session.roomId, item.track.toTrack());
        }
        if (_disposed ||
            session.state.roomClosed ||
            session.state.connection != RoomConnectionStatus.online) {
          continue;
        }
        // 解析音源期间到达的新控制指令将在下一轮迭代中应用。
        if (_dirty || session.snapshot?.playback.currentItemId != _item) {
          continue;
        }
        final failure = readPlayer().playbackError;
        if (failure != null) throw StateError(failure);
        await player.applyRoomControl(
          session.roomId,
          Duration(milliseconds: playback.elapsedMs(session.serverNowMs)),
          playback.isPlaying,
        );
        if (_disposed) return;
        status = LocalRoomPlaybackStatus.following;
        notifyListeners();
      }
    } catch (_) {
      if (!_disposed) {
        error = readPlayer().playbackError ?? '本机播放失败，请检查音源后重试';
        status = LocalRoomPlaybackStatus.blockedBySource;
        notifyListeners();
      }
    } finally {
      _running = false;
      if (_dirty && !_disposed) unawaited(_follow());
    }
  }

  /// 释放：取消定时器、移除会话监听并解除播放器上的房间绑定。
  @override
  void dispose() {
    _disposed = true;
    _endTimer?.cancel();
    session.removeListener(_changed);
    player.detachRoom(session.roomId);
    super.dispose();
  }
}

/// 房间跟随 Provider：按房间 ID 绑定当前会话；会话不存在时为 null，
/// 随引用方自动销毁并释放跟随器。
final roomPlaybackProvider = Provider.autoDispose
    .family<RoomPlaybackFollower?, String>((ref, id) {
      final session = ref.watch(
        roomHubProvider.select((hub) => hub.session(id)),
      );
      if (session == null) return null;
      final follower = RoomPlaybackFollower(
        session,
        ref.read(playerProvider.notifier),
        () => ref.read(playerProvider),
      );
      ref.onDispose(follower.dispose);
      return follower;
    });
