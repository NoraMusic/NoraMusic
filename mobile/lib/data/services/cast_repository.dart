import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dlna_dart/dlna.dart';
import 'package:dlna_dart/xmlParser.dart' show AudioMime;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xml/xml.dart' hide XmlText;
import 'package:noramusic/core/services/service_support.dart';

final castRepositoryProvider = Provider<CastRepository>((ref) {
  final repository = CastRepository();
  ref.onDispose(repository.dispose);
  return repository;
});

class CastDevice {
  const CastDevice(this.id, this.name, this.control);
  final String id;
  final String name;
  final Uri control;
}

/// Uses dlna_dart's SOAP messages with scoped, cancellable I/O.
class CastRepository {
  CastRepository({Dio? http}) : http = http ?? isolatedDio();
  final Dio http;
  static const _native = MethodChannel('noramusic/system');
  final _calls = <ServiceCall>{};
  CastDevice? connected;
  String? trackKey;
  String state = 'stopped';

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
          final control = uri.resolve(
            service.getElement('controlURL')!.innerText,
          );
          if (control.host != uri.host ||
              control.userInfo.isNotEmpty ||
              !{'http', 'https'}.contains(control.scheme)) {
            continue;
          }
          devices.add(
            CastDevice(
              xml.findAllElements('UDN').first.innerText,
              xml.findAllElements('friendlyName').first.innerText,
              control,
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

  Future<void> _command(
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
      if (response.statusCode != 200 ||
          XmlDocument.parse(response.data!).descendants
              .whereType<XmlElement>()
              .any((e) => e.name.local == 'Fault')) {
        throw const ServiceFailure('CAST_REJECTED');
      }
    } on DioException catch (e) {
      transportFailure(e, call);
    } finally {
      _calls.remove(call);
    }
  }

  Future<void> _setMediaUri(
    CastDevice device,
    Uri media,
    ServiceCall call,
  ) async {
    final mime = _audioMime(media);
    try {
      await _command(
        device,
        'SetAVTransportURI',
        XmlText.setPlayURLXml(
          media.toString(),
          title: 'NoraMusic',
          type: mime,
        ),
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
        XmlText.setPlayURLXml(
          media.toString(),
          title: 'NoraMusic',
          type: AudioMime.any,
        ),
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
    await _command(device, 'Play', XmlText.playActionXml(), call);
    connected = device;
    trackKey = key;
    state = 'playing';
  }

  Future<void> pause(ServiceCall call) async {
    if (connected == null) return;
    await _command(connected!, 'Pause', XmlText.pauseActionXml(), call);
    state = 'paused';
  }

  Future<void> resume(ServiceCall call) async {
    if (connected == null) return;
    await _command(connected!, 'Play', XmlText.playActionXml(), call);
    state = 'playing';
  }

  Future<void> stop(ServiceCall call) async {
    if (connected == null) return;
    await _command(connected!, 'Stop', XmlText.stopActionXml(), call);
    connected = null;
    trackKey = null;
    state = 'stopped';
  }

  void dispose() {
    for (final call in _calls) {
      call.cancel();
    }
    http.close(force: true);
  }
}
