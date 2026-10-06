import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/cast_repository.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/application/remote_playback_output.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/features/sources/application/source_switch_providers.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

typedef CastTrackResolver = Future<Uri> Function(
  Track,
  ServiceCall, {
  CastDevice? device,
});

final castTrackResolverProvider = Provider<CastTrackResolver>((ref) {
  return (track, call, {device}) async {
    final cancellation = CancellationSignal();
    unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
    try {
      final session = ref
          .read(sourceSwitchCoordinatorProvider)
          .session(
            track,
            allowSwitch: ref.read(settingsProvider).autoSourceSwitchEnabled,
            cancellation: cancellation,
            preferred: device?.preferredQuality,
          );
      return await call.wait(
        session.run((resource, _) async => Uri.parse(resource.resolvedUrl.url)),
      );
    } finally {
      cancellation.cancel();
    }
  };
});

class PlayerCastState {
  const PlayerCastState({
    this.devices = const [],
    this.busy = false,
    this.message,
    this.connected,
    this.transport = 'stopped',
  });
  final List<CastDevice> devices;
  final bool busy;
  final String? message;
  final CastDevice? connected;
  final String transport;
}

final playerCastProvider =
    NotifierProvider<PlayerCastNotifier, PlayerCastState>(
      PlayerCastNotifier.new,
    );

class PlayerCastNotifier extends Notifier<PlayerCastState>
    implements RemotePlaybackOutput {
  ServiceCall? _call;
  ServiceCall? _pollCall;
  Timer? _pollTimer;
  late CastRepository _repository;
  bool _attached = false;
  int _revision = 0;
  CastPlaybackSnapshot? _lastSnapshot;

  @override
  PlayerCastState build() {
    _repository = ref.read(castRepositoryProvider);
    final player = ref.read(playerProvider.notifier);
    ref.onDispose(() {
      _call?.cancel();
      _pollCall?.cancel();
      _pollTimer?.cancel();
      player.detachRemoteOutput(this, updateState: false);
    });
    return PlayerCastState(
      connected: _repository.connected,
      transport: _repository.state,
    );
  }

  void cancel() {
    _call?.cancel();
    _call = null;
    ++_revision;
    state = PlayerCastState(
      devices: state.devices,
      connected: _repository.connected,
      transport: _repository.state,
      message: '操作已取消；已发送的设备指令可能仍会执行',
    );
  }

  Future<void> _run(
    Future<String> Function(ServiceCall) action, {
    Duration timeout = const Duration(seconds: 35),
    bool replace = false,
    bool propagate = false,
  }) async {
    if (state.busy && !replace) return;
    _call?.cancel();
    _pollCall?.cancel();
    ++_revision;
    _lastSnapshot = null;
    final call = _call = ServiceCall(timeout: timeout);
    state = PlayerCastState(
      devices: state.devices,
      busy: true,
      connected: _repository.connected,
      transport: _repository.state,
    );
    String? message;
    try {
      message = await call.wait(action(call));
    } catch (error) {
      final mapped = failureText(error);
      message = mapped.startsWith('操作未完成')
          ? '投屏操作失败，请检查音源、同一 Wi-Fi 和设备后重试'
          : mapped;
      if (propagate) rethrow;
    } finally {
      call.cancel();
      if (ref.mounted && identical(_call, call)) {
        _call = null;
        state = PlayerCastState(
          devices: state.devices,
          message: message,
          connected: _repository.connected,
          transport: _repository.state,
        );
      }
    }
  }

  Future<void> scan() => _run((call) async {
    final devices = await _repository.discover(call);
    call.check();
    if (!ref.mounted || !identical(_call, call)) return '';
    state = PlayerCastState(
      devices: devices,
      busy: true,
      connected: _repository.connected,
      transport: _repository.state,
    );
    return devices.isEmpty ? '未发现设备' : '请选择设备';
  });

  Future<void> _sendTrack(
    CastDevice device,
    Track track, {
    bool propagate = false,
  }) => _run(
    (call) async {
      final player = ref.read(playerProvider.notifier);
      if (!player.canCast) throw const ServiceFailure('CAST_ROOM_ACTIVE');
      final uri = await ref.read(castTrackResolverProvider)(
        track,
        call,
        device: device,
      );
      call.check();
      if (ref.read(playerProvider).catalogTrack?.key != track.key) {
        throw const ServiceFailure('CANCELLED');
      }
      await _repository.play(device, uri, call, key: track.key.toString());
      call.check();
      if (!_attached) {
        await player.attachRemoteOutput(this);
        call.check();
        _attached = true;
        _pollTimer ??= Timer.periodic(const Duration(seconds: 2), (_) {
          unawaited(_poll());
        });
      }
      // A selection made while the initial connection was being confirmed also
      // belongs to the TV. Do not leave the renderer on the previous song.
      final selected = ref.read(playerProvider).catalogTrack;
      if (selected != null && selected.key != track.key) {
        scheduleMicrotask(() {
          if (ref.mounted && _attached) {
            unawaited(player.playCatalogTrack(selected));
          }
        });
      }
      return '正在 ${device.name} 播放，手机仅控制';
    },
    timeout:
        SourceSwitchCoordinator.maxResolutionBudget +
        const Duration(seconds: 35),
    replace: true,
    propagate: propagate,
  );

  Future<void> play(CastDevice device, Track track) =>
      _sendTrack(device, track);

  @override
  Future<void> playTrack(Track track) async {
    final device = _repository.connected;
    if (device == null) throw const ServiceFailure('SELECT_DEVICE');
    await _sendTrack(device, track, propagate: true);
  }

  Future<void> _pause({bool propagate = false}) => _run(
    (call) async {
      await _repository.pause(call);
      call.check();
      ref
          .read(playerProvider.notifier)
          .updateRemotePlayback(this, playing: false);
      return '已暂停电视播放';
    },
    replace: true,
    propagate: propagate,
  );

  Future<void> pause() => _pause();
  @override
  Future<void> pauseRemote() => _pause(propagate: true);

  Future<void> _resume({bool propagate = false}) async {
    final track = ref.read(playerProvider).catalogTrack;
    if (track != null && _repository.trackKey != track.key.toString()) {
      final device = _repository.connected;
      if (device != null) {
        await _sendTrack(device, track, propagate: propagate);
        ref
            .read(playerProvider.notifier)
            .updateRemotePlayback(this, playing: true);
        return;
      }
    }
    await _run(
      (call) async {
        await _repository.resume(call);
        call.check();
        ref
            .read(playerProvider.notifier)
            .updateRemotePlayback(this, playing: true);
        return '已继续电视播放';
      },
      replace: true,
      propagate: propagate,
    );
  }

  Future<void> resume() => _resume();
  @override
  Future<void> resumeRemote() => _resume(propagate: true);

  @override
  Future<void> seekRemote(Duration position) => _run((call) async {
    await _repository.seek(position, call);
    return '已调整电视播放进度';
  }, propagate: true);

  @override
  Future<void> stopPlayback() => pauseRemote();

  Future<void> stop() => _run((call) async {
    await _repository.stop(call);
    call.check();
    _attached = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    ref.read(playerProvider.notifier).detachRemoteOutput(this);
    return '已退出投屏，点击播放可在手机继续';
  }, replace: true);

  Future<void> _poll() async {
    if (!ref.mounted || !_attached || state.busy || _pollCall != null) return;
    final revision = _revision;
    final call = _pollCall = ServiceCall(timeout: const Duration(seconds: 5));
    try {
      final snapshot = await call.wait(_repository.snapshot(call));
      call.check();
      if (!ref.mounted || revision != _revision || !_attached) return;
      final last = _lastSnapshot;
      final duration = last?.duration;
      final position = last?.position;
      final completed =
          snapshot.transport == 'STOPPED' &&
          last?.playing == true &&
          duration != null &&
          position != null &&
          duration > Duration.zero &&
          duration - position <= const Duration(seconds: 3);
      _lastSnapshot = snapshot;
      if (snapshot.transport == 'PLAYING' ||
          snapshot.transport == 'PAUSED_PLAYBACK' ||
          snapshot.transport == 'STOPPED') {
        _repository.state = snapshot.playing
            ? 'playing'
            : snapshot.transport == 'PAUSED_PLAYBACK'
            ? 'paused'
            : 'stopped';
        state = PlayerCastState(
          devices: state.devices,
          connected: _repository.connected,
          transport: _repository.state,
          message: state.message,
        );
        ref
            .read(playerProvider.notifier)
            .updateRemotePlayback(
              this,
              playing: snapshot.playing,
              position: snapshot.position,
              duration: snapshot.duration,
              completed: completed,
            );
      }
    } catch (_) {
      // A network/status failure must never switch audio back to the phone.
      // The next poll can recover; the user explicitly exits the cast session.
    } finally {
      call.cancel();
      if (identical(_pollCall, call)) _pollCall = null;
    }
  }
}
