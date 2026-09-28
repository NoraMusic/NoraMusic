import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/cast_repository.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

final playbackOptionsProvider =
    NotifierProvider<PlaybackOptionsNotifier, PlaybackOptionsState>(
      PlaybackOptionsNotifier.new,
    );
final playbackOptionsClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

class PlaybackOptionsState {
  const PlaybackOptionsState({
    this.minutes,
    this.remaining = Duration.zero,
    this.changingSpeed = false,
    this.error,
  });
  final int? minutes;
  final Duration remaining;
  final bool changingSpeed;
  final String? error;
}

class PlaybackOptionsNotifier extends Notifier<PlaybackOptionsState> {
  Timer? _timer;
  DateTime? _end;
  int _generation = 0;

  @override
  PlaybackOptionsState build() {
    ref.onDispose(() => _timer?.cancel());
    return const PlaybackOptionsState();
  }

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

  Future<void> retryPause() => _expire(_generation);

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
