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

final castRepositoryProvider = Provider<CastRepository>((ref) {
  final repository = CastRepository();
  ref.onDispose(repository.dispose);
  return repository;
});

class CastPlaybackSnapshot {
  const CastPlaybackSnapshot(this.transport, {this.position, this.duration});
  final String transport;
  final Duration? position;
  final Duration? duration;
  bool get playing => transport == 'PLAYING';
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

class CastDevice {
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

  /// Sink MIME types advertised by ConnectionManager, normalized to lower case.
  /// An empty set means the renderer did not advertise capabilities.
  final Set<String> supportedMimeTypes;
  final bool capabilitiesKnown;

  bool supportsMime(String mime) =>
      supportedMimeTypes.isEmpty ||
      supportedMimeTypes.contains('*') ||
      supportedMimeTypes.any(
        (value) =>
            CastRepository.canonicalMime(value) ==
            CastRepository.canonicalMime(mime),
      );

  /// Keep the highest source quality that this renderer can actually decode.
  /// FLAC/Hi-Res stays enabled for capable renderers; common TV renderers use
  /// the best broadly supported lossy tier instead of receiving an unusable
  /// lossless stream.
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

/// DLNA discovery and transport with cancellable I/O and playback confirmation.
class CastRepository {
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

  /// Picks the protocolInfo advertised in DIDL metadata from the media URL.
  ///
  /// `audio/mp3` is not the usual DLNA MIME type for an MP3 stream (the
  /// interoperable value is `audio/mpeg`).  More importantly, source URLs may
  /// point to lossless or container formats, so always sending
  /// [AudioMime.mp3] can make a renderer reject `SetAVTransportURI` before it
  /// ever attempts to fetch the URL.  Use a specific type when the URL gives
  /// us a reliable extension and leave the type open for signed URLs without
  /// one.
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

  static String canonicalMime(String value) => switch (value.toLowerCase()) {
    'audio/mp3' || 'audio/mpeg3' => 'audio/mpeg',
    'audio/flac' => 'audio/x-flac',
    'audio/x-wav' => 'audio/wav',
    _ => value.toLowerCase(),
  };

  static String? _normalizeMime(String? value) {
    final mime = value?.split(';').first.trim().toLowerCase();
    return mime == null || mime.isEmpty ? null : mime;
  }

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

  static String? _field(XmlDocument xml, String name) => xml.descendants
      .whereType<XmlElement>()
      .where((e) => e.name.local == name)
      .firstOrNull
      ?.innerText;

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
    // CurrentURIMetaData is a string containing DIDL, not nested SOAP elements.
    return _soap('SetAVTransportURI', {
      'InstanceID': '0',
      'CurrentURI': uri.toString(),
      'CurrentURIMetaData': builder.buildDocument().toXmlString(),
    });
  }

  Future<CastPlaybackSnapshot> snapshot(ServiceCall call) async {
    final device = connected;
    if (device == null) throw const ServiceFailure('SELECT_DEVICE');
    return _snapshot(device, call);
  }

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
      // A few renderers reject a specific protocolInfo even though they can
      // play the stream. Retry once with the DLNA wildcard before surfacing
      // the device failure. Do not retry network errors or an already
      // wildcard declaration.
      if (error.code != 'CAST_REJECTED' || mime == AudioMime.any) rethrow;
      await _command(
        device,
        'SetAVTransportURI',
        _setUriXml(media, AudioMime.any),
        call,
      );
    }
  }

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

  void dispose() {
    for (final call in _calls) {
      call.cancel();
    }
    http.close(force: true);
  }
}
