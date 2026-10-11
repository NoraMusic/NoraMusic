import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dlna_dart/xmlParser.dart' show AudioMime;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xml/xml.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/track.dart';

/// 投屏功能的全局仓库入口，随 provider 销毁而释放。
final castRepositoryProvider = Provider<CastRepository>((ref) {
  final repository = CastRepository();
  ref.onDispose(repository.dispose);
  return repository;
});

/// 一次投屏播放状态快照（传输状态 + 进度/时长）。
class CastPlaybackSnapshot {
  /// 以传输状态与可选的进度、时长构造。
  const CastPlaybackSnapshot(this.transport, {this.position, this.duration});
  final String transport;
  final Duration? position;
  final Duration? duration;
  /// 是否处于 PLAYING 状态。
  bool get playing => transport == 'PLAYING';
  /// 解析 DLNA 的 H:MM:SS(.sss) 时间串；非法或负值返回 null。
  static Duration? parseTime(String? value) {
    if (value == null) return null;
    final parts = value.split(':');
    if (parts.length != 3) return null;
    final hours = int.tryParse(parts[0]);
    final minutes = int.tryParse(parts[1]);
    final seconds = double.tryParse(parts[2]);
    if (hours == null ||
        minutes == null ||
        seconds == null ||
        !seconds.isFinite ||
        hours < 0 ||
        minutes < 0 ||
        seconds < 0) {
      return null;
    }
    return Duration(
      milliseconds: ((hours * 3600 + minutes * 60 + seconds) * 1000).round(),
    );
  }
}

/// 一台被发现的 DLNA MediaRenderer 投屏设备。
class CastDevice {
  /// 以设备 ID、显示名与控制地址构造，可附带能力信息。
  const CastDevice(
    this.id,
    this.name,
    this.control, {
    this.supportedMimeTypes = const <String>{},
    this.capabilitiesKnown = false,
  });
  final String id;
  final String name;
  final Uri control;

  /// ConnectionManager 通告的接收端 MIME 类型，统一为小写。
  /// 空集合表示渲染器没有通告能力。
  final Set<String> supportedMimeTypes;
  final bool capabilitiesKnown;

  /// 判断设备能否解码某 MIME；未通告能力或通告 `*` 时按放行处理。
  bool supportsMime(String mime) =>
      supportedMimeTypes.isEmpty ||
      supportedMimeTypes.contains('*') ||
      supportedMimeTypes.any(
        (value) =>
            CastRepository.canonicalMime(value) ==
            CastRepository.canonicalMime(mime),
      );

  /// 选择该渲染器真正能解码的最高源音质：支持 FLAC 或未知能力时
  /// 返回 null（保持源音质），普通电视渲染器则降档到普遍支持的
  /// 有损层级，避免推送无法播放的无损流。
  AudioQuality? get preferredQuality {
    if (supportedMimeTypes.isEmpty ||
        supportedMimeTypes.contains('*') ||
        supportedMimeTypes.any(
          (mime) => mime == 'audio/x-flac' || mime == 'audio/flac',
        )) {
      return null;
    }
    if (supportedMimeTypes.any(
      (mime) =>
          mime == 'audio/mpeg' ||
          mime == 'audio/mp3' ||
          mime == 'audio/mp4' ||
          mime == 'audio/wav',
    )) {
      return AudioQuality.high;
    }
    return AudioQuality.standard;
  }
}

/// DLNA 设备发现与投屏传输：I/O 可取消，并在开播后轮询确认播放状态。
class CastRepository {
  /// 可注入独立 [http] 客户端与确认超时、轮询间隔（测试用短间隔）。
  CastRepository({
    Dio? http,
    this.confirmationTimeout = const Duration(seconds: 20),
    this.pollInterval = const Duration(milliseconds: 500),
  }) : http = http ?? isolatedDio();
  final Duration confirmationTimeout;
  final Duration pollInterval;
  final Dio http;
  static const _native = MethodChannel('noramusic/system');
  final _calls = <ServiceCall>{};
  CastDevice? connected;
  String? trackKey;
  String state = 'stopped';
  String? mediaMime;

  /// 判断主机名是否为局域网私有 IPv4（含 169.254 链路本地段），
  /// 投屏描述与控制地址只允许来自内网设备。
  static bool privateAddress(String host) {
    final address = InternetAddress.tryParse(host);
    if (address == null || address.type != InternetAddressType.IPv4) {
      return false;
    }
    final b = address.rawAddress;
    return b[0] == 10 ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
        (b[0] == 192 && b[1] == 168) ||
        (b[0] == 169 && b[1] == 254);
  }

  /// 根据媒体 URL 选择写入 DIDL 元数据的 protocolInfo 类型。
  ///
  /// `audio/mp3` 并非 MP3 流的通行 DLNA MIME（可互操作值是
  /// `audio/mpeg`）。更重要的是，源地址可能指向无损或容器格式，
  /// 一律发 [AudioMime.mp3] 会让渲染器在取流之前就拒绝
  /// `SetAVTransportURI`。因此 URL 有可靠扩展名时给具体类型，
  /// 签名 URL 等无扩展名的情形则保持开放类型。
  static AudioMime _audioMime(Uri media) {
    final path = media.path.toLowerCase();
    final extension = path.lastIndexOf('.') == -1
        ? ''
        : path.substring(path.lastIndexOf('.') + 1);
    return switch (extension) {
      'mp3' || 'mp2' || 'mpa' || 'mpga' || 'mpeg' => AudioMime.mpeg,
      'm4a' || 'mp4' => AudioMime.mp4,
      'flac' => AudioMime.xFlac,
      'wav' => AudioMime.wav,
      'wma' => AudioMime.wma,
      'ape' => AudioMime.xApe,
      'm3u' || 'm3u8' => AudioMime.mpegurl,
      'mka' => AudioMime.xMatroska,
      _ => AudioMime.any,
    };
  }

  /// 归一化常见 MIME 别名（mp3→mpeg、flac→x-flac 等），供能力比对。
  static String canonicalMime(String value) => switch (value.toLowerCase()) {
    'audio/mp3' || 'audio/mpeg3' => 'audio/mpeg',
    'audio/flac' => 'audio/x-flac',
    'audio/x-wav' => 'audio/wav',
    _ => value.toLowerCase(),
  };

  /// 取 Content-Type 的主类型部分（去参数、转小写），空值归 null。
  static String? _normalizeMime(String? value) {
    final mime = value?.split(';').first.trim().toLowerCase();
    return mime == null || mime.isEmpty ? null : mime;
  }

  /// 把 HTTP Content-Type 映射为 DLNA protocolInfo 类型；未知返回 null。
  static AudioMime? _audioMimeFromContentType(String? value) {
    return switch (_normalizeMime(value)) {
      'audio/mp3' => AudioMime.mp3,
      'audio/mpeg' || 'audio/mpeg3' => AudioMime.mpeg,
      'audio/mp4' => AudioMime.mp4,
      'audio/x-flac' || 'audio/flac' => AudioMime.xFlac,
      'audio/wav' || 'audio/x-wav' => AudioMime.wav,
      'audio/wma' || 'audio/x-ms-wma' => AudioMime.wma,
      'audio/x-matroska' => AudioMime.xMatroska,
      'audio/x-ape' => AudioMime.xApe,
      'audio/mpegurl' || 'application/vnd.apple.mpegurl' => AudioMime.mpegurl,
      _ => null,
    };
  }

  /// 解析 GetProtocolInfo 返回的 Sink 串（`protocol:network:contentFormat:
  /// additional` 逗号分隔），只保留 http-get 的音频类型与通配。
  static Set<String> _parseSinkMimeTypes(String value) {
    final result = <String>{};
    for (final entry in value.split(',')) {
      final parts = entry.trim().split(':');
      if (parts.length >= 4 &&
          parts[0].toLowerCase() == 'http-get' &&
          parts[2].trim().isNotEmpty) {
        final mime = _normalizeMime(parts[2]);
        if (mime == '*' || (mime != null && mime.startsWith('audio/'))) {
          result.add(mime!);
        }
      }
    }
    return result;
  }

  /// 向 ConnectionManager 控制地址发 GetProtocolInfo，取回设备支持的
  /// 接收端 MIME 集合；失败按「能力未知」返回空集。
  Future<Set<String>> _protocolInfo(Uri control, ServiceCall call) async {
    const body = '''<?xml version="1.0" encoding="utf-8"?>
<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body><u:GetProtocolInfo xmlns:u="urn:schemas-upnp-org:service:ConnectionManager:1"/></s:Body></s:Envelope>''';
    try {
      final response = await http.postUri<String>(
        control,
        data: body,
        cancelToken: call.token,
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            'Content-Type': 'text/xml; charset="utf-8"',
            'SOAPAction': '"urn:schemas-upnp-org:service:ConnectionManager:1#GetProtocolInfo"',
          },
        ),
      );
      if (response.statusCode != 200 || response.data == null) return const {};
      final xml = XmlDocument.parse(response.data!);
      final sink = xml.findAllElements('Sink').firstOrNull?.innerText;
      return sink == null ? const {} : _parseSinkMimeTypes(sink);
    } on DioException catch (error) {
      if (call.cancelled) transportFailure(error, call);
      return const {};
    } on FormatException {
      return const {};
    }
  }

  /// HEAD 探测媒体 URL 的实际 Content-Type，用于投屏前的格式核对。
  Future<String?> _probeContentType(Uri media, ServiceCall call) async {
    try {
      final response = await http.headUri<String>(
        media,
        cancelToken: call.token,
        options: Options(
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
        ),
      );
      call.check();
      if ((response.statusCode ?? 0) < 200 ||
          (response.statusCode ?? 0) >= 300) {
        return null;
      }
      return _normalizeMime(response.headers.value(Headers.contentTypeHeader));
    } on DioException catch (error) {
      if (call.cancelled) transportFailure(error, call);
      return null;
    }
  }

  /// SSDP 组播搜索 MediaRenderer：先经原生通道开启组播，收 Location
  /// 响应（仅信私有 IPv4、限量），再拉描述 XML 校验 AVTransport 服务、
  /// 核对 controlURL 同源无凭据，最后查询设备音频能力。
  Future<List<CastDevice>> discover(ServiceCall call) async {
    _calls.add(call);
    RawDatagramSocket? socket;
    StreamSubscription<RawSocketEvent>? listener;
    final locations = <String>{};
    try {
      await _native.invokeMethod<void>('multicast', {'enabled': true});
      call.check();
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      final udp = socket;
      listener = udp.listen((event) {
        if (event != RawSocketEvent.read || call.cancelled) return;
        final packet = udp.receive();
        if (packet == null ||
            packet.data.length > 8192 ||
            !privateAddress(packet.address.address)) {
          return;
        }
        final lines = const LineSplitter().convert(
          utf8.decode(packet.data, allowMalformed: true),
        );
        for (final line in lines) {
          if (line.toLowerCase().startsWith('location:')) {
            final uri = Uri.tryParse(line.substring(9).trim());
            if (uri != null &&
                {'http', 'https'}.contains(uri.scheme) &&
                uri.host == packet.address.address &&
                uri.userInfo.isEmpty &&
                locations.length < 50) {
              locations.add(uri.toString());
            }
          }
        }
      });
      udp.send(
        utf8.encode(
          'M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\n'
          'MAN: "ssdp:discover"\r\nMX: 2\r\n'
          'ST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n\r\n',
        ),
        InternetAddress('239.255.255.250'),
        1900,
      );
      await Future.any([
        Future<void>.delayed(const Duration(seconds: 3)),
        call.token.whenCancel,
      ]);
      call.check();
      final devices = <CastDevice>[];
      for (final location in locations) {
        call.check();
        try {
          final uri = Uri.parse(location);
          final response = await http.getUri<String>(
            uri,
            cancelToken: call.token,
            options: Options(responseType: ResponseType.plain),
          );
          if (response.statusCode != 200 ||
              (response.data?.length ?? 0) > 128 * 1024) {
            continue;
          }
          final xml = XmlDocument.parse(response.data!);
          final service = xml
              .findAllElements('service')
              .where(
                (s) =>
                    s.getElement('serviceType')?.innerText ==
                    'urn:schemas-upnp-org:service:AVTransport:1',
              )
              .firstOrNull;
          if (service == null) continue;
          final connectionManager = xml
              .findAllElements('service')
              .where(
                (s) =>
                    s.getElement('serviceType')?.innerText ==
                    'urn:schemas-upnp-org:service:ConnectionManager:1',
              )
              .firstOrNull;
          final control = uri.resolve(
            service.getElement('controlURL')!.innerText,
          );
          if (control.host != uri.host ||
              control.userInfo.isNotEmpty ||
              !{'http', 'https'}.contains(control.scheme)) {
            continue;
          }
          final protocolControl = connectionManager == null
              ? null
              : uri.resolve(
                  connectionManager.getElement('controlURL')?.innerText ?? '',
                );
          final safeProtocolControl =
              protocolControl != null &&
              protocolControl.host == uri.host &&
              protocolControl.userInfo.isEmpty &&
              {'http', 'https'}.contains(protocolControl.scheme);
          devices.add(
            CastDevice(
              xml.findAllElements('UDN').first.innerText,
              xml.findAllElements('friendlyName').first.innerText,
              control,
              supportedMimeTypes: !safeProtocolControl
                  ? const {}
                  : await _protocolInfo(protocolControl, call),
              capabilitiesKnown: safeProtocolControl,
            ),
          );
        } on DioException catch (e) {
          if (call.cancelled) transportFailure(e, call);
        } on FormatException {
          continue;
        }
      }
      call.check();
      return devices;
    } finally {
      await listener?.cancel();
      socket?.close();
      _calls.remove(call);
      await _native.invokeMethod<void>('multicast', {'enabled': false});
    }
  }

  /// 向设备发送 SOAP 请求并返回响应文本；非 200、SOAP Fault
  /// 统一转为 CAST_REJECTED，传输失败转为可诊断的服务异常。
  Future<String> _commandResponse(
    CastDevice device,
    String action,
    String xml,
    ServiceCall call,
  ) async {
    _calls.add(call);
    try {
      call.check();
      final response = await http.postUri<String>(
        device.control,
        data: xml,
        cancelToken: call.token,
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            'Content-Type': 'text/xml; charset="utf-8"',
            'SOAPAction':
                '"urn:schemas-upnp-org:service:AVTransport:1#$action"',
          },
        ),
      );
      call.check();
      if (response.statusCode != 200 || response.data == null) {
        throw const ServiceFailure('CAST_REJECTED');
      }
      final parsed = XmlDocument.parse(response.data!);
      if (parsed.descendants.whereType<XmlElement>().any(
        (e) => e.name.local == 'Fault',
      )) {
        throw const ServiceFailure('CAST_REJECTED');
      }
      return response.data!;
    } on DioException catch (e) {
      transportFailure(e, call);
    } finally {
      _calls.remove(call);
    }
  }

  /// 发送 SOAP 指令并只关心成败（响应体无需回读）。
  Future<void> _command(
    CastDevice device,
    String action,
    String xml,
    ServiceCall call,
  ) async {
    final response = await _commandResponse(device, action, xml, call);
    if (XmlDocument.parse(response).descendants
        .whereType<XmlElement>()
        .any((e) => e.name.local == 'Fault')) {
      throw const ServiceFailure('CAST_REJECTED');
    }
  }

  /// 在响应 XML 中按本地标签名取第一个元素文本。
  static String? _field(XmlDocument xml, String name) => xml.descendants
      .whereType<XmlElement>()
      .where((e) => e.name.local == name)
      .firstOrNull
      ?.innerText;

  /// 构造 AVTransport 服务的 SOAP Envelope 文本。
  static String _soap(String action, Map<String, String> arguments) {
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="utf-8"');
    builder.element(
      's:Envelope',
      attributes: {
        'xmlns:s': 'http://schemas.xmlsoap.org/soap/envelope/',
        's:encodingStyle': 'http://schemas.xmlsoap.org/soap/encoding/',
      },
      nest: () {
        builder.element(
          's:Body',
          nest: () {
            builder.element(
              'u:$action',
              attributes: {
                'xmlns:u': 'urn:schemas-upnp-org:service:AVTransport:1',
              },
              nest: () {
                for (final entry in arguments.entries) {
                  builder.element(
                    entry.key,
                    nest: () => builder.text(entry.value),
                  );
                }
              },
            );
          },
        );
      },
    );
    return builder.buildDocument().toXmlString();
  }

  /// 生成 SetAVTransportURI 请求：媒体 URL 包成最小 DIDL-Lite item。
  static String _setUriXml(Uri uri, AudioMime mime) {
    final builder = XmlBuilder();
    builder.element(
      'DIDL-Lite',
      attributes: {
        'xmlns': 'urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/',
        'xmlns:dc': 'http://purl.org/dc/elements/1.1/',
        'xmlns:upnp': 'urn:schemas-upnp-org:metadata-1-0/upnp/',
      },
      nest: () {
        builder.element(
          'item',
          attributes: {'id': '1', 'parentID': '0', 'restricted': '1'},
          nest: () {
            builder.element('dc:title', nest: () => builder.text('NoraMusic'));
            builder.element(
              'upnp:class',
              nest: () => builder.text('object.item.audioItem.musicTrack'),
            );
            builder.element(
              'res',
              attributes: {'protocolInfo': mime.protocolInfo},
              nest: () => builder.text(uri.toString()),
            );
          },
        );
      },
    );
    // CurrentURIMetaData 是「内含 DIDL 的字符串」，不能直接嵌 SOAP 子元素。
    return _soap('SetAVTransportURI', {
      'InstanceID': '0',
      'CurrentURI': uri.toString(),
      'CurrentURIMetaData': builder.buildDocument().toXmlString(),
    });
  }

  /// 查询当前连接设备的播放快照；未连接时报 SELECT_DEVICE。
  Future<CastPlaybackSnapshot> snapshot(ServiceCall call) async {
    final device = connected;
    if (device == null) throw const ServiceFailure('SELECT_DEVICE');
    return _snapshot(device, call);
  }

  /// 组合 GetTransportInfo 与 GetPositionInfo；进度查询被设备拒绝时
  /// 容忍缺失，只返回传输状态。
  Future<CastPlaybackSnapshot> _snapshot(
    CastDevice device,
    ServiceCall call,
  ) async {
    final transport = XmlDocument.parse(
      await _commandResponse(
        device,
        'GetTransportInfo',
        _soap('GetTransportInfo', {'InstanceID': '0'}),
        call,
      ),
    );
    final transportState = _field(transport, 'CurrentTransportState');
    if (transportState == null) {
      throw const ServiceFailure('CAST_STATUS_UNAVAILABLE');
    }
    Duration? position;
    Duration? duration;
    try {
      final timeline = XmlDocument.parse(
        await _commandResponse(
          device,
          'GetPositionInfo',
          _soap('GetPositionInfo', {'InstanceID': '0'}),
          call,
        ),
      );
      position = CastPlaybackSnapshot.parseTime(_field(timeline, 'RelTime'));
      duration = CastPlaybackSnapshot.parseTime(
        _field(timeline, 'TrackDuration'),
      );
    } on ServiceFailure catch (error) {
      if (error.code != 'CAST_REJECTED') rethrow;
    }
    return CastPlaybackSnapshot(
      transportState,
      position: position,
      duration: duration,
    );
  }

  /// 轮询确认设备真正进入 PLAYING：部分设备接受 Play 但取流失败；
  /// 能力未知的设备不阻塞（无法可靠确认），超时/报错即失败。
  Future<void> _waitForPlayback(CastDevice device, ServiceCall call) async {
    if (!device.capabilitiesKnown) return;
    final elapsed = Stopwatch()..start();
    while (elapsed.elapsed < confirmationTimeout) {
      call.check();
      final xml = XmlDocument.parse(
        await _commandResponse(
          device,
          'GetTransportInfo',
          _soap('GetTransportInfo', {'InstanceID': '0'}),
          call,
        ),
      );
      final transport = _field(xml, 'CurrentTransportState');
      if (transport == 'PLAYING') return;
      if (transport == null) {
        throw const ServiceFailure('CAST_STATUS_UNAVAILABLE');
      }
      if (_field(xml, 'CurrentTransportStatus') == 'ERROR_OCCURRED') {
        throw const ServiceFailure('CAST_REJECTED');
      }
      await Future.any([
        Future<void>.delayed(pollInterval),
        call.token.whenCancel,
      ]);
    }
    throw const ServiceFailure('CAST_PLAYBACK_TIMEOUT');
  }

  /// 下发媒体 URL：能力已知时先 HEAD 探测并核对格式，选出具体
  /// protocolInfo；记录实际 MIME 供 UI 展示。
  Future<void> _setMediaUri(
    CastDevice device,
    Uri media,
    ServiceCall call,
  ) async {
    final advertisedMime = device.capabilitiesKnown
        ? await _probeContentType(media, call)
        : null;
    if (device.capabilitiesKnown &&
        advertisedMime != null &&
        !device.supportsMime(advertisedMime)) {
      throw const ServiceFailure('CAST_UNSUPPORTED_FORMAT');
    }
    final mime = _audioMimeFromContentType(advertisedMime) ?? _audioMime(media);
    if (device.capabilitiesKnown &&
        mime != AudioMime.any &&
        !device.supportsMime(mime.protocolInfo.split(':')[2])) {
      throw const ServiceFailure('CAST_UNSUPPORTED_FORMAT');
    }
    mediaMime =
        advertisedMime ??
        (mime == AudioMime.any ? null : mime.protocolInfo.split(':')[2]);
    try {
      await _command(
        device,
        'SetAVTransportURI',
        _setUriXml(media, mime),
        call,
      );
    } on ServiceFailure catch (error) {
      // 少数渲染器明明能放流却拒绝具体的 protocolInfo；用 DLNA
      // 通配类型重试一次再上报设备失败。网络错误与已是通配的
      // 声明不重试。
      if (error.code != 'CAST_REJECTED' || mime == AudioMime.any) rethrow;
      await _command(
        device,
        'SetAVTransportURI',
        _setUriXml(media, AudioMime.any),
        call,
      );
    }
  }

  /// 完整开播流程：URL 必须是设备可达的非回环 http(s)，
  /// 依次 SetURI → Play → 轮询确认，成功后才更新连接状态。
  Future<void> play(
    CastDevice device,
    Uri media,
    ServiceCall call, {
    String? key,
  }) async {
    if (!{'http', 'https'}.contains(media.scheme) ||
        media.host.isEmpty ||
        media.userInfo.isNotEmpty ||
        media.host == 'localhost' ||
        InternetAddress.tryParse(media.host)?.isLoopback == true) {
      throw const ServiceFailure('CAST_RESOURCE_UNAVAILABLE');
    }
    await _setMediaUri(device, media, call);
    await _command(
      device,
      'Play',
      _soap('Play', {'InstanceID': '0', 'Speed': '1'}),
      call,
    );
    await _waitForPlayback(device, call);
    call.check();
    connected = device;
    trackKey = key;
    state = 'playing';
  }

  /// 暂停投屏播放。
  Future<void> pause(ServiceCall call) async {
    if (connected == null) return;
    await _command(
      connected!,
      'Pause',
      _soap('Pause', {'InstanceID': '0'}),
      call,
    );
    state = 'paused';
  }

  /// 恢复投屏播放并等待设备确认 PLAYING。
  Future<void> resume(ServiceCall call) async {
    if (connected == null) return;
    await _command(
      connected!,
      'Play',
      _soap('Play', {'InstanceID': '0', 'Speed': '1'}),
      call,
    );
    await _waitForPlayback(connected!, call);
    state = 'playing';
  }

  /// 跳转到指定进度（DLNA REL_TIME 格式 HH:MM:SS）。
  Future<void> seek(Duration position, ServiceCall call) async {
    if (connected == null) return;
    final seconds = position.inSeconds;
    final target =
        '${(seconds ~/ 3600).toString().padLeft(2, '0')}:${(seconds ~/ 60 % 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    await _command(
      connected!,
      'Seek',
      _soap('Seek', {'InstanceID': '0', 'Unit': 'REL_TIME', 'Target': target}),
      call,
    );
  }

  /// 停止投屏并清空连接状态。
  Future<void> stop(ServiceCall call) async {
    if (connected == null) return;
    await _command(
      connected!,
      'Stop',
      _soap('Stop', {'InstanceID': '0'}),
      call,
    );
    connected = null;
    trackKey = null;
    mediaMime = null;
    state = 'stopped';
  }

  /// 释放仓库：取消所有在途投屏请求并关闭 HTTP 客户端。
  void dispose() {
    for (final call in _calls) {
      call.cancel();
    }
    http.close(force: true);
  }
}
