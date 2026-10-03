import 'package:flutter/services.dart';

enum AudioOutputKind {
  builtinSpeaker,
  bluetooth,
  wiredHeadphone,
  car,
  usb,
  remote,
  unknown,
}

class AudioRouteSnapshot {
  const AudioRouteSnapshot({
    required this.kind,
    required this.key,
    required this.name,
    this.isRemote = false,
  });

  final AudioOutputKind kind;
  final String key;
  final String name;
  final bool isRemote;

  bool get isUnknownBluetooth => kind == AudioOutputKind.bluetooth;

  factory AudioRouteSnapshot.fromMap(Map<Object?, Object?> map) {
    final rawKind = map['kind'] as String? ?? 'unknown';
    final kind = AudioOutputKind.values.firstWhere(
      (value) => value.name == rawKind,
      orElse: () => AudioOutputKind.unknown,
    );
    final name = (map['name'] as String?)?.trim();
    final key = (map['key'] as String?)?.trim();
    return AudioRouteSnapshot(
      kind: kind,
      key: key == null || key.isEmpty ? '${kind.name}:${name ?? ''}' : key,
      name: name == null || name.isEmpty ? _defaultName(kind) : name,
      isRemote: map['remote'] == true || kind == AudioOutputKind.remote,
    );
  }

  static String _defaultName(AudioOutputKind kind) => switch (kind) {
    AudioOutputKind.builtinSpeaker => '手机扬声器',
    AudioOutputKind.bluetooth => '蓝牙设备',
    AudioOutputKind.wiredHeadphone => '有线耳机',
    AudioOutputKind.car => '车机',
    AudioOutputKind.usb => 'USB 音频设备',
    AudioOutputKind.remote => '远程输出',
    AudioOutputKind.unknown => '未知输出',
  };
}

abstract interface class AudioRouteGateway {
  Stream<AudioRouteSnapshot> get routes;

  Future<AudioRouteSnapshot?> current();
}

class AndroidAudioRouteGateway implements AudioRouteGateway {
  static const _eventChannel = EventChannel('noramusic/audio_route_events');
  static const _methodChannel = MethodChannel('noramusic/audio_routes');

  @override
  Stream<AudioRouteSnapshot> get routes => _eventChannel
      .receiveBroadcastStream()
      .where((event) => event is Map)
      .map(
        (event) => AudioRouteSnapshot.fromMap(
          Map<Object?, Object?>.from(event as Map),
        ),
      )
      .distinct((a, b) => a.key == b.key && a.kind == b.kind);

  @override
  Future<AudioRouteSnapshot?> current() async {
    final value = await _methodChannel.invokeMethod<Object?>('current');
    if (value is! Map) return null;
    return AudioRouteSnapshot.fromMap(Map<Object?, Object?>.from(value));
  }
}
