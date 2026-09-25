import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/backup_repository.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';

import 'test_support.dart';

void main() {
  test(
    'share retry restores immutable request and isolates accounts',
    () async {
      final secrets = MemorySecrets();
      final base = serviceBase('https://cloud.example.invalid/music');
      secrets.values['cloud-config'] = base.toString();
      secrets.values['session:${stableId(base.toString())}'] = jsonEncode(
        loginData(),
      );
      final http = isolatedDio();
      final sent = <String>[];
      http.httpClientAdapter = FakeAdapter((request) {
        sent.add(jsonEncode(request.data));
        expect(request.data.containsKey('partition'), isFalse);
        expect(request.data.containsKey('result'), isFalse);
        if (sent.length == 1) {
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.connectionError,
          );
        }
        return success({
          'shareId': 'share-1',
          'publicUrl': '${base}share/share-1',
        });
      });
      final cloud = CloudRepository(
        CloudStore(NativeDatabase.memory()),
        secrets,
        http: http,
      );
      await cloud.ready;
      addTearDown(cloud.dispose);
      final first = ServiceCall();
      final retry = ServiceCall();
      addTearDown(first.finish);
      addTearDown(retry.finish);
      await expectLater(
        BackupRepository(cloud).sharePlaylist(
          playlist(),
          first,
          operationId: 'fixture-operation',
          expiresAt: DateTime.utc(2027),
        ),
        throwsA(isA<ServiceFailure>()),
      );
      final resumed = BackupRepository(cloud);
      expect(await resumed.shareRequests(), hasLength(1));
      expect(
        (await resumed.retryShare('fixture-operation', retry))['shareId'],
        'share-1',
      );
      expect(sent[0], sent[1]);
      expect((await resumed.shareRequests()).single['result'], isNotNull);
      await cloud.configure('https://other.example.invalid');
      expect(cloud.loggedIn, isFalse);
      await expectLater(
        resumed.shareRequests(),
        throwsA(isA<ServiceFailure>()),
      );
    },
  );
  test('backup checksum, version and private fields are validated', () {
    final doc = BackupDocument([playlist()], '2026-09-26T00:00:00Z');
    expect(BackupDocument.decode(doc.encode()).playlists, hasLength(1));
    final body = jsonDecode(utf8.decode(doc.encode())) as Map<String, dynamic>;
    body['playlists'][0]['title'] = 'Tampered';
    expect(
      () => BackupDocument.decode(utf8.encode(jsonEncode(body))),
      throwsA(isA<ServiceFailure>()),
    );
    final private = BackupDocument([
      {...playlist(), 'accessToken': 'fixture'},
    ], doc.generatedAt);
    expect(
      () => BackupDocument.decode(private.encode()),
      throwsA(isA<ServiceFailure>()),
    );
  });
  test(
    'restore previews conflicts and rolls back cancelled transaction',
    () async {
      final cloud = CloudRepository(
        CloudStore(NativeDatabase.memory()),
        MemorySecrets(),
      );
      await cloud.ready;
      addTearDown(cloud.dispose);
      await cloud.saveLocalPlaylist(playlist());
      final repo = BackupRepository(cloud);
      final doc = BackupDocument([
        {...playlist(), 'title': 'New'},
        playlist(id: 'local-2'),
      ], '2026-09-26T00:00:00Z');
      expect(await repo.preview(doc), {'added': 1, 'conflicts': 1});
      final cancelled = ServiceCall()..cancel();
      await expectLater(
        repo.restore(doc, cancelled, replace: true),
        throwsA(isA<ServiceFailure>()),
      );
      expect((await cloud.localPlaylists()).single['title'], 'Test playlist');
      final call = ServiceCall();
      addTearDown(call.finish);
      await repo.restore(doc, call, replace: false);
      expect(await cloud.localPlaylists(), hasLength(2));
      expect(
        (await cloud.store.get('local-playlists', 'local-1'))!['title'],
        'Test playlist',
      );
      expect(cloud.base, isNull);
    },
  );
}
