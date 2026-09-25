import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/cast_repository.dart';
import 'package:dio/dio.dart';

import 'test_support.dart';

void main() {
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
    expect(repository.trackKey, 'kw:1');
    expect(repository.state, 'playing');
    await repository.pause(call);
    expect(repository.state, 'paused');
    await repository.stop(call);
    expect(repository.connected, isNull);
    expect(adapter.requests, hasLength(4));
  });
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
