import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/cast_repository.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/features/sources/application/source_switch_providers.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

typedef CastTrackResolver = Future<Uri> Function(Track, ServiceCall);

final castTrackResolverProvider = Provider<CastTrackResolver>((ref) {
  return (track, call) async {
    final cancellation = CancellationSignal();
    unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
    try {
      final session = ref
          .read(sourceSwitchCoordinatorProvider)
          .session(
            track,
            allowSwitch: ref.read(settingsProvider).autoSourceSwitchEnabled,
            cancellation: cancellation,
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
    NotifierProvider.autoDispose<PlayerCastNotifier, PlayerCastState>(
      PlayerCastNotifier.new,
    );

class PlayerCastNotifier extends Notifier<PlayerCastState> {
  ServiceCall? _call;
  late CastRepository _repository;

  @override
  PlayerCastState build() {
    _repository = ref.read(castRepositoryProvider);
    ref.onDispose(() => _call?.cancel());
    return PlayerCastState(
      connected: _repository.connected,
      transport: _repository.state,
    );
  }

  void cancel() {
    _call?.cancel();
    _call = null;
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
  }) async {
    if (state.busy) return;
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
    } catch (_) {
      message = '投屏操作失败，请检查音源、同一 Wi-Fi 和设备后重试';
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

  Future<void> play(CastDevice device, Track track) => _run(
    (call) async {
      final uri = await ref.read(castTrackResolverProvider)(track, call);
      call.check();
      if (ref.read(playerProvider).catalogTrack?.key != track.key) {
        return '歌曲已切换，请重新选择设备';
      }
      final control = ServiceCall(timeout: const Duration(seconds: 35));
      unawaited(call.token.whenCancel.then((_) => control.cancel()));
      try {
        await _repository.play(device, uri, control, key: track.key.toString());
      } finally {
        control.cancel();
      }
      call.check();
      if (!ref.mounted ||
          ref.read(playerProvider).catalogTrack?.key != track.key) {
        return '设备已接收原歌曲；手机歌曲已切换，未暂停手机';
      }
      // Only silence the phone after the renderer acknowledges playback.
      await ref.read(playerProvider.notifier).expireSleepTimer();
      call.check();
      return '已发送到 ${device.name}';
    },
    timeout:
        SourceSwitchCoordinator.maxResolutionBudget +
        const Duration(seconds: 35),
  );

  Future<void> pause() => _run((call) async {
    await _repository.pause(call);
    return '已暂停';
  });
  Future<void> resume() => _run((call) async {
    await _repository.resume(call);
    return '已继续播放';
  });
  Future<void> stop() => _run((call) async {
    await _repository.stop(call);
    return '已停止投屏';
  });
}
