import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_session.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

enum LocalRoomPlaybackStatus { following, resolving, blockedBySource, offline }

/// One device follows authoritative room commands; local failures never pause
/// the room. The normal player remains the owner of the audio engine.
class RoomPlaybackFollower extends ChangeNotifier {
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

  void _scheduleEnd(RoomQueueItem item, RoomPlayback playback) {
    _endTimer?.cancel();
    if (!playback.isPlaying || (item.track.durationMs ?? 0) <= 0) return;
    // Only the owner advances, based on the shared timeline, even if this
    // device has no source. Members never independently advance their queue.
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

  void retry() {
    _item = null;
    _last = null;
    _changed();
  }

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
        // A new control while resolving is applied in the next iteration.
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

  @override
  void dispose() {
    _disposed = true;
    _endTimer?.cancel();
    session.removeListener(_changed);
    player.detachRoom(session.roomId);
    super.dispose();
  }
}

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
