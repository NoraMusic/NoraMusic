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

/// 投屏时使用的曲目解析器：把曲目解析为投屏设备可直接拉取的播放链接，
/// 可携带目标设备偏好音质。
typedef CastTrackResolver = Future<Uri> Function(
  Track,
  ServiceCall, {
  CastDevice? device,
});

/// 默认曲目解析实现：经切源协调器会话解析直链，遵从自动切源设置，
/// 并把服务调用的取消信号桥接到解析会话以便及时中止。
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

/// 投屏面板的状态快照：发现的设备、是否忙、提示文案、已连接设备与远端传输状态。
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
  /// 远端渲染器的传输状态（'playing' / 'paused' / 'stopped'）。
  final String transport;
}

/// 投屏功能的 Riverpod 入口，供设置页与播放器共用。
final playerCastProvider =
    NotifierProvider<PlayerCastNotifier, PlayerCastState>(
      PlayerCastNotifier.new,
    );

/// 投屏控制器：管理设备扫描、连接/断开与曲目投放，并作为播放器的远端播放输出，
/// 通过周期轮询把 DLNA 渲染器的播放状态同步回本地播放器。
class PlayerCastNotifier extends Notifier<PlayerCastState>
    implements RemotePlaybackOutput {
  /// 当前正在执行的投屏操作；新操作会先取消旧调用，保证同一时刻只有一个生效。
  ServiceCall? _call;
  /// 轮询专用句柄，与用户操作分开，避免互相取消。
  ServiceCall? _pollCall;
  Timer? _pollTimer;
  late CastRepository _repository;
  /// 是否已把播放器输出挂接到本远端，防止重复挂接或漏摘除。
  bool _attached = false;
  /// 操作代号：取消或发起新操作时自增，轮询结果据此判定是否已过期。
  int _revision = 0;
  /// 上一次轮询快照，用于根据「接近播完时转为 STOPPED」推断自然播完。
  CastPlaybackSnapshot? _lastSnapshot;

  /// 构建初始状态；在 provider 销毁时取消未完成的操作并摘除远端输出，避免泄漏。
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

  /// 取消当前操作；已发出到设备的指令无法收回，故在提示文案中说明。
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

  /// 所有投屏操作的统一入口：先取消旧调用并递增代号使在途轮询作废，
  /// 置忙执行动作，结束后只在调用仍是最新时回落状态，保证 UI 状态与操作一致。
  /// [propagate] 为真时把失败抛回调用方（供播放器决定是否回退）。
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

  /// 扫描局域网内的 DLNA 投屏设备并刷新设备列表。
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

  /// 解析曲目直链并投放到设备；首次投屏时把播放器输出挂接到本远端并启动轮询。
  /// 超时预算包含切源协调器的最大解析时间。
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
      // 初始连接确认期间用户切换的曲目同样属于电视端播放队列，
      // 补发一次让渲染器跟随当前选中曲目，不留在上一首。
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

  /// 在指定设备上投屏播放曲目。
  Future<void> play(CastDevice device, Track track) =>
      _sendTrack(device, track);

  /// 投屏期间播放器切队列曲目时的回调；未连接设备时抛错交由播放器处理。
  @override
  Future<void> playTrack(Track track) async {
    final device = _repository.connected;
    if (device == null) throw const ServiceFailure('SELECT_DEVICE');
    await _sendTrack(device, track, propagate: true);
  }

  /// 发送远端暂停指令并同步播放器状态为暂停。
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

  /// 暂停电视播放（设置页入口，失败仅提示不回抛）。
  Future<void> pause() => _pause();
  /// 远端输出接口实现：暂停并把失败抛回播放器以便其回退。
  @override
  Future<void> pauseRemote() => _pause(propagate: true);

  /// 恢复电视播放；若本地当前曲目与设备在播曲目不一致（如断连后换曲），
  /// 优先重新解析并投放当前曲目，而不是直接 resume 旧资源。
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

  /// 继续电视播放（设置页入口，失败仅提示不回抛）。
  Future<void> resume() => _resume();
  /// 远端输出接口实现：恢复并把失败抛回播放器以便其回退。
  @override
  Future<void> resumeRemote() => _resume(propagate: true);

  /// 远端输出接口实现：让渲染器跳转到指定进度。
  @override
  Future<void> seekRemote(Duration position) => _run((call) async {
    await _repository.seek(position, call);
    return '已调整电视播放进度';
  }, propagate: true);

  /// 播放器请求停止远端输出：与暂停等价，手机保持控制、随时可恢复。
  @override
  Future<void> stopPlayback() => pauseRemote();

  /// 退出投屏：停止设备渲染、取消轮询定时器并摘除播放器远端输出。
  Future<void> stop() => _run((call) async {
    await _repository.stop(call);
    call.check();
    _attached = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    ref.read(playerProvider.notifier).detachRemoteOutput(this);
    return '已退出投屏，点击播放可在手机继续';
  }, replace: true);

  /// 周期拉取渲染器快照，同步播放状态与进度到播放器；操作忙或上一轮未返回时跳过，
  /// 并在结果返回时校验代号与挂接状态，丢弃已被新操作作废的过期快照。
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
      // 网络或状态查询失败绝不能把音频切回手机；下一轮轮询可自行恢复，
      // 退出投屏只由用户显式操作触发。
    } finally {
      call.cancel();
      if (identical(_pollCall, call)) _pollCall = null;
    }
  }
}
