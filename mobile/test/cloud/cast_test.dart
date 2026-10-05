import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/cast_repository.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:dio/dio.dart';

import 'test_support.dart';

void main() {
  test('renderer capabilities keep the highest compatible quality', () {
    final tv = CastDevice(
      'tv',
      'TV',
      Uri.parse('http://192.168.1.8/control'),
      supportedMimeTypes: {'audio/mpeg', 'audio/mp4'},
    );
    expect(tv.preferredQuality, AudioQuality.high);
    expect(tv.supportsMime('audio/mpeg'), isTrue);
    expect(tv.supportsMime('audio/x-flac'), isFalse);

    final lossless = CastDevice(
      'lossless',
      'Lossless',
      Uri.parse('http://192.168.1.9/control'),
      supportedMimeTypes: {'audio/x-flac', 'audio/mpeg'},
    );
    expect(lossless.preferredQuality, isNull);
  });

  test('casting uses isolated LAN transport, rejects local resources, confirms SOAP success', () async {
    final http = isolatedDio();
    final adapter = FakeAdapter((r) {
      expect(r.headers.containsKey('Authorization'), isFalse);
      return ResponseBody.fromString(
        '<Envelope><Body><Response/></Body></Envelope>',
        200,
      );
    });
    http.httpClientAdapter = adapter;
    final repository = CastRepository(http: http);
    addTearDown(repository.dispose);
    final device = CastDevice(
      'device',
      'Living room',
      Uri.parse('http://192.168.1.8/control'),
    );
    final call = ServiceCall();
    addTearDown(call.finish);
    for (final value in [
      'content://media/1',
      'file:///audio.mp3',
      'http://127.0.0.1/music',
    ]) {
      await expectLater(
        repository.play(device, Uri.parse(value), call),
        throwsA(isA<ServiceFailure>()),
      );
    }
    expect(adapter.requests, isEmpty);
    await repository.play(
      device,
      Uri.parse('https://audio.example.invalid/music.mp3'),
      call,
      key: 'kw:1',
    );
    expect(
      adapter.requests.first.data.toString(),
      contains('protocolInfo="http-get:*:audio/mpeg:*"'),
    );
    expect(repository.trackKey, 'kw:1');
    expect(repository.state, 'playing');
    await repository.pause(call);
    expect(repository.state, 'paused');
    await repository.stop(call);
    expect(repository.connected, isNull);
    expect(adapter.requests, hasLength(4));
  });

  test(
    'casting leaves MIME open for signed URLs without an extension',
    () async {
      final http = isolatedDio();
      final adapter = FakeAdapter(
        (_) => ResponseBody.fromString(
          '<Envelope><Body><Response/></Body></Envelope>',
          200,
        ),
      );
      http.httpClientAdapter = adapter;
      final repository = CastRepository(http: http);
      addTearDown(repository.dispose);
      final call = ServiceCall();
      addTearDown(call.finish);

      await repository.play(
        CastDevice(
          'device',
          'Living room',
          Uri.parse('http://192.168.1.8/control'),
        ),
        Uri.parse('https://audio.example.invalid/stream?token=abc'),
        call,
      );

      expect(
        adapter.requests.first.data.toString(),
        contains('protocolInfo="http-get:*:*:*"'),
      );
    },
  );

  test(
    'casting retries with wildcard MIME when a renderer rejects metadata',
    () async {
      final http = isolatedDio();
      var first = true;
      final adapter = FakeAdapter((_) {
        if (first) {
          first = false;
          return ResponseBody.fromString(
            '<Envelope><Body><Fault/></Body></Envelope>',
            200,
          );
        }
        return ResponseBody.fromString(
          '<Envelope><Body><Response/></Body></Envelope>',
          200,
        );
      });
      http.httpClientAdapter = adapter;
      final repository = CastRepository(http: http);
      addTearDown(repository.dispose);
      final call = ServiceCall();
      addTearDown(call.finish);

      await repository.play(
        CastDevice(
          'device',
          'Living room',
          Uri.parse('http://192.168.1.8/control'),
        ),
        Uri.parse('https://audio.example.invalid/music.mp3'),
        call,
      );

      expect(adapter.requests, hasLength(3));
      expect(
        adapter.requests[0].data.toString(),
        contains('protocolInfo="http-get:*:audio/mpeg:*"'),
      );
      expect(
        adapter.requests[1].data.toString(),
        contains('protocolInfo="http-get:*:*:*"'),
      );
    },
  );

  test('SSDP rejects public and loopback addresses', () {
    for (final ip in [
      '127.0.0.1',
      '8.8.8.8',
      'example.invalid',
      '172.32.0.1',
    ]) {
      expect(CastRepository.privateAddress(ip), isFalse);
    }
    expect(CastRepository.privateAddress('192.168.1.8'), isTrue);
  });
}
