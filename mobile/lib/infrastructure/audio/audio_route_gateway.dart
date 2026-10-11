import 'package:flutter/services.dart';

/// 当前音频输出设备类型；枚举名与原生上报的 kind 字符串一一对应。
enum AudioOutputKind {
  builtinSpeaker,
  bluetooth,
  wiredHeadphone,
  car,
  usb,
  remote,
  unknown,
}

/// 一次音频输出路由的不可变快照。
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

  /// 是否为蓝牙输出；上层据此对“设备名未知”的蓝牙场景做统一提示。
  bool get isUnknownBluetooth => kind == AudioOutputKind.bluetooth;

  /// 解析原生回传映射；缺失或空白的 key/name 用 kind 派生的默认值兜底，
  /// 保证下游去重与展示始终有稳定标识。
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

/// 音频输出路由网关：向上层暴露设备路由的变化流与当前值。
abstract interface class AudioRouteGateway {
  /// 音频输出路由的变化事件流。
  Stream<AudioRouteSnapshot> get routes;

  /// 主动读取一次当前路由；平台不支持时返回 null。
  Future<AudioRouteSnapshot?> current();
}

/// Android 实现：经 MethodChannel/EventChannel 桥接系统音频设备信息。
class AndroidAudioRouteGateway implements AudioRouteGateway {
  static const _eventChannel = EventChannel('noramusic/audio_route_events');
  static const _methodChannel = MethodChannel('noramusic/audio_routes');

  /// 原生会重复推送同一路由，这里过滤非映射事件并按 key+kind 去重。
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
