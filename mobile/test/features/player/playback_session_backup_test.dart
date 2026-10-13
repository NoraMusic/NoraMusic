import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/application/playback_session_store.dart';
import 'package:noramusic/features/player/application/playback_session_backup.dart';

import 'playback_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // 每个模拟设备有独立的内存 executor，允许同一数据库类型的多个实例。
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  tearDownAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
  });

  Future<(FakeCloud, PlaybackSessionStore, PlaybackSessionBackup)> device(
    Map<String, Map<String, dynamic>> server,
  ) async {
    final cloud = FakeCloud(entities: server);
    await cloud.login();
    final persistence = LibraryPersistence();
    final store = PlaybackSessionStore(persistence);
    final backup = PlaybackSessionBackup(
      cloud: cloud,
      sessions: store,
      onError: (error) => fail('$error'),
    );
    addTearDown(() async {
      backup.dispose();
      store.dispose();
      persistence.dispose();
      cloud.dispose();
      await cloud.store.close();
    });
    return (cloud, store, backup);
  }

  test(
    'same account stores independent queues and restores only this device',
    () async {
      final server = <String, Map<String, dynamic>>{};
      final (_, a, backupA) = await device(server);
      final (_, b, backupB) = await device(server);
      await a.save(session([song('a1'), song('a2')]));
      await b.save(session([song('b1'), song('b2')]));
      await backupA.synchronize();
      await backupB.synchronize();
      expect(server.length, 2);
      expect(await backupA.deviceId(), isNot(await backupB.deviceId()));
      expect((await backupA.recover())!.current!.title, '歌曲a2');
      expect((await backupB.recover())!.current!.title, '歌曲b2');
      expect(a.session!.current!.title, '歌曲a2');
      expect(b.session!.current!.title, '歌曲b2');
      await backupA.synchronize();
      expect(server.length, 2);
    },
  );

  test('other device records never provide a fallback', () async {
    final server = <String, Map<String, dynamic>>{};
    final (_, a, backupA) = await device(server);
    final (_, _, backupB) = await device(server);
    await a.save(session([song('a')], current: 0));
    await backupA.synchronize();
    expect(await backupB.recover(), isNull);
  });

  test(
    'network retry reuses operation id and acknowledged snapshots are skipped',
    () async {
      final (cloud, store, backup) = await device({});
      await store.save(session([song('one')], current: 0));
      cloud.failNext = true;
      await expectLater(backup.synchronize(), throwsA(isA<Exception>()));
      await backup.synchronize();
      final first = (cloud.batches[0]['operations'] as List).single as Map;
      final retry = (cloud.batches[1]['operations'] as List).single as Map;
      expect(retry['operationId'], first['operationId']);
      await backup.synchronize();
      expect(cloud.batches.length, 2);
    },
  );

  test(
    'disabled sync still saves locally and uploads after being enabled',
    () async {
      final (cloud, store, backup) = await device({});
      await cloud.store.setSyncEnabled(false);
      await store.save(session([song('one')], current: 0));
      await backup.synchronize();
      expect(cloud.batches, isEmpty);
      expect(
        store.persistence.read(PlaybackSessionStore.documentId),
        isNotNull,
      );
      await cloud.store.setSyncEnabled(true);
      await backup.synchronize();
      expect(cloud.batches, hasLength(1));
    },
  );

  test('account partitions have independent acknowledgements', () async {
    final (cloud, store, backup) = await device({});
    await store.save(session([song('one')], current: 0));
    await backup.synchronize();
    await cloud.configure('https://music.example');
    await cloud.login('bob');
    await backup.synchronize();
    expect(cloud.batches, hasLength(2));
    expect(cloud.entities.length, 2);
    expect((await backup.recover())!.current!.title, '歌曲one');
  });

  test('public backup omits local songs and platform payload', () async {
    final (_, store, backup) = await device({});
    await store.save(
      session([song('one'), song('private-file', source: SourceCode.local)]),
    );
    final json = store.session!.toCloudJson(await backup.deviceId());
    expect(json['currentId'], isNull);
    final row = (json['queue'] as List).single as Map;
    expect(row['key'], 'kw:one');
    expect(row.containsKey('providerPayload'), isFalse);
    expect(row.containsKey('catalog'), isFalse);
  });

  test('changing accounts rejects old acknowledgements and retries in new partition', () async {
    final (cloud, store, backup) = await device({});
    await store.save(session([song('one')], current: 0));
    cloud.gate = Completer<void>();
    final uploading = backup.synchronize();
    final failure = expectLater(uploading, throwsA(isA<Exception>()));
    while (cloud.batches.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    await cloud.configure('https://music.example');
    await cloud.login('bob');
    cloud.gate!.complete();
    await failure;
    await backup.synchronize();
    expect(cloud.batches, hasLength(2));
    final first = (cloud.batches[0]['operations'] as List).single as Map;
    final second = (cloud.batches[1]['operations'] as List).single as Map;
    expect(second['operationId'], isNot(first['operationId']));
  });
}
