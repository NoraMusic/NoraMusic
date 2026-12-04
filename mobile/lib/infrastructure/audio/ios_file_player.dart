import 'dart:async';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

/// State of the file currently loaded into the iOS audio engine.
typedef IosFileState = ({
  int operation,
  PlayerState player,
  Duration duration,
  Duration position,
  String? event,
});

/// Bridges local PCM playback to the shared audio handler and its media session.
final class IosFilePlayer {
  IosFilePlayer({bool secondary = false})
    : _methods = MethodChannel(
        secondary
            ? 'noramusic/ios_file_player_secondary'
            : 'noramusic/ios_file_player',
      ),
      _events = EventChannel(
        secondary
            ? 'noramusic/ios_file_player_secondary_events'
            : 'noramusic/ios_file_player_events',
      ) {
    _subscription = _events.receiveBroadcastStream().listen(
      _accept,
      onError: (Object _) {},
    );
  }

  final MethodChannel _methods;
  final EventChannel _events;
  final _changes = StreamController<IosFileState?>.broadcast(sync: true);
  late final StreamSubscription<Object?> _subscription;
  IosFileState? _state;
  int? _operation;
  int _revision = -1;

  IosFileState? get state => _state;
  bool get active => _operation != null;
  Stream<IosFileState?> get changes => _changes.stream;
  Stream<int?> get effectSessions => changes
      .map(
        (state) => state != null && state.duration > Duration.zero
            ? state.operation
            : null,
      )
      .distinct();

  Future<Duration?> load(Uri uri, int operation) async {
    _operation = operation;
    _state = null;
    _revision = -1;
    try {
      await _command('load', {'path': uri.toFilePath()});
      return _operation == operation ? _state?.duration : null;
    } catch (_) {
      if (_operation == operation) _clear();
      rethrow;
    }
  }

  Future<void> play() => _command('play');
  Future<void> pause() => _command('pause');
  Future<void> seek(Duration position) =>
      _command('seek', {'position': position.inMicroseconds});

  Future<void> stop(int operation) async {
    if (!active) return;
    _clear();
    await _methods.invokeMethod<void>('stop', {'operation': operation});
  }

  Future<void> setSpeed(double speed) async {
    _accept(await _methods.invokeMethod<Object?>('speed', {'value': speed}));
  }

  Future<void> setVolume(double volume) =>
      _methods.invokeMethod<void>('volume', {'value': volume});

  /// 读取实时位置供曲尾淡出使用，包括后台未推送进度的场景。
  Future<Duration?> currentPosition() async {
    final operation = _operation;
    if (operation == null) return null;
    final position = await _methods.invokeMethod<int>('position', {
      'operation': operation,
    });
    return position == null || operation != _operation
        ? null
        : Duration(microseconds: position);
  }

  Future<void> _command(String method, [Map<String, Object?>? args]) async {
    if (_operation case final operation?) {
      _accept(
        await _methods.invokeMethod<Object?>(method, {
          'operation': operation,
          ...?args,
        }),
      );
    }
  }

  void _accept(Object? event) {
    if (event is! Map ||
        _operation == null ||
        event['operation'] != _operation) {
      return;
    }
    final revision = event['revision'] as int;
    if (revision <= _revision) return;
    _revision = revision;
    _state = (
      operation: _operation!,
      player: PlayerState(event['playing'] == true, switch (event['state']) {
        'ready' => ProcessingState.ready,
        'completed' => ProcessingState.completed,
        _ => ProcessingState.idle,
      }),
      duration: Duration(microseconds: event['duration'] as int),
      position: Duration(microseconds: event['position'] as int),
      event: event['event'] as String?,
    );
    _changes.add(_state);
  }

  void _clear() {
    _operation = null;
    _state = null;
    _changes.add(null);
  }

  Future<void> dispose(int operation) async {
    await stop(operation);
    await _subscription.cancel();
    await _changes.close();
  }
}
