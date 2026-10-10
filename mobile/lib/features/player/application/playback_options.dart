import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/cast_repository.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

/// 播放选项(定时暂停、倍速)的状态入口。
final playbackOptionsProvider =
    NotifierProvider<PlaybackOptionsNotifier, PlaybackOptionsState>(
      PlaybackOptionsNotifier.new,
    );
/// 时间源 provider,测试中可替换为固定时钟。
final playbackOptionsClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 播放选项页展示所需的状态快照。
class PlaybackOptionsState {
  /// 构造播放选项状态;各字段互不依赖,由 notifier 整体替换。
  const PlaybackOptionsState({
    this.minutes,
    this.remaining = Duration.zero,
    this.changingSpeed = false,
    this.error,
  });
  /// 已设置的定时暂停分钟数,null 表示未开启。
  final int? minutes;
  /// 定时暂停剩余时间。
  final Duration remaining;
  /// 是否正在应用倍速设置。
  final bool changingSpeed;
  /// 最近一次操作的错误提示,成功时应为 null。
  final String? error;
}

/// 管理定时暂停倒计时与倍速设置,并在倒计时结束时暂停播放器与投播。
class PlaybackOptionsNotifier extends Notifier<PlaybackOptionsState> {
  Timer? _timer;
  DateTime? _end;
  // 每次设置定时都自增;倒计时结束异步执行时用它判断是否仍是最新一次设置。
  int _generation = 0;

  /// 初始化空状态,并在 provider 销毁时取消倒计时。
  @override
  PlaybackOptionsState build() {
    ref.onDispose(() => _timer?.cancel());
    return const PlaybackOptionsState();
  }

  /// 设置或取消定时暂停([minutes] 为 null 时取消)。
  ///
  /// 超出 1~1440 分钟的范围直接忽略;开启后用秒级 tick 刷新剩余时间,
  /// 归零时停止计时并触发 [_expire]。
  void setSleep(int? minutes) {
    if (minutes != null && (minutes < 1 || minutes > 1440)) return;
    _timer?.cancel();
    final generation = ++_generation;
    final now = ref.read(playbackOptionsClockProvider);
    _end = minutes == null ? null : now().add(Duration(minutes: minutes));
    state = PlaybackOptionsState(
      minutes: minutes,
      remaining: Duration(minutes: minutes ?? 0),
      changingSpeed: state.changingSpeed,
    );
    if (_end == null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final remaining = _end!.difference(now());
      if (remaining <= Duration.zero) {
        _timer?.cancel();
        state = PlaybackOptionsState(changingSpeed: state.changingSpeed);
        unawaited(_expire(generation));
      } else {
        state = PlaybackOptionsState(
          minutes: state.minutes,
          remaining: remaining,
          changingSpeed: state.changingSpeed,
          error: state.error,
        );
      }
    });
  }

  /// 倒计时到期:让播放器进入定时暂停收尾,并同步暂停正在播放的投播设备。
  ///
  /// 用 [generation] 校验仍是最新一次设置,避免用户中途改设后误暂停;
  /// 失败时写入可重试的错误提示。
  Future<void> _expire(int generation) async {
    try {
      await ref.read(playerProvider.notifier).expireSleepTimer();
      if (!ref.mounted || generation != _generation) return;
      final cast = ref.read(castRepositoryProvider);
      if (cast.connected != null && cast.state == 'playing') {
        final call = ServiceCall(timeout: const Duration(seconds: 5));
        try {
          await call.wait(cast.pause(call));
        } finally {
          call.cancel();
        }
      }
    } catch (_) {
      if (ref.mounted && generation == _generation) {
        state = PlaybackOptionsState(
          changingSpeed: state.changingSpeed,
          error: '定时暂停失败，请重试',
        );
      }
    }
  }

  /// 以当前代次重试到期暂停,供错误提示旁的重试入口调用。
  Future<void> retryPause() => _expire(_generation);

  /// 应用倍速设置。
  ///
  /// 期间置 changingSpeed 防重复触发;失败时记录错误并恢复原定时字段。
  Future<void> setSpeed(double rate) async {
    if (state.changingSpeed) return;
    state = PlaybackOptionsState(
      minutes: state.minutes,
      remaining: state.remaining,
      changingSpeed: true,
    );
    String? error;
    try {
      await ref.read(playerProvider.notifier).setRate(rate);
    } catch (_) {
      error = '倍速设置失败，请重新选择';
    }
    if (ref.mounted) {
      state = PlaybackOptionsState(
        minutes: state.minutes,
        remaining: state.remaining,
        error: error,
      );
    }
  }
}
