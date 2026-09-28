import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/data/together/room_cloud_session.dart';

import '../../cloud/test_support.dart';
import 'room_test_doubles.dart';

void main() {
  test('rooms share secure login, root/subpath endpoints and logout', () async {
    final adapter = FakeAdapter((request) {
      if (request.path.endsWith('/auth/login')) return success(loginData());
      return success({'ok': true});
    });
    final cloud = CloudRepository(
      CloudStore(NativeDatabase.memory()),
      MemorySecrets(),
      http: Dio()..httpClientAdapter = adapter,
    );
    final session = RoomCloudSession(cloud, FakeCloudHttpTransport());
    addTearDown(() {
      session.dispose();
      cloud.dispose();
    });
    await session.ready;
    await cloud.configure('http://localhost:8090/nora/');
    final call = ServiceCall();
    try {
      await cloud.authenticate(
        'test@example.invalid',
        'fixture-password',
        call,
      );
    } finally {
      call.finish();
    }
    expect(session.loggedIn, isTrue);
    expect(session.data.account!.id, 'user-1');
    expect(
      session.endpoint([
        'api',
        'v1',
        'rooms',
        'room_test',
        'ws',
      ], websocket: true).toString(),
      'ws://localhost:8090/nora/api/v1/rooms/room_test/ws',
    );
    await session.sendAuthed('GET', ['api', 'v1', 'rooms', 'room_test']);
    expect(adapter.requests.last.uri.path, '/nora/api/v1/rooms/room_test');
    expect(
      adapter.requests.last.headers['Authorization'],
      'Bearer fixture-access',
    );
    var changes = 0;
    session.addListener(() => changes++);
    await cloud.logout();
    expect(session.loggedIn, isFalse);
    expect(changes, greaterThan(0));
    await cloud.configure('https://example.invalid/');
    expect(
      session.endpoint([
        'api',
        'v1',
        'rooms',
        'room_test',
        'ws',
      ], websocket: true).scheme,
      'wss',
    );
  });
}
