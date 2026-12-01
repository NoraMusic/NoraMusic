import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/sync_entities.dart';
import 'package:noramusic/data/cloud/sync_queue.dart';
import 'package:noramusic/data/cloud/sync_service.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/player/application/playback_session_backup.dart';
import 'package:noramusic/features/player/application/playback_session_store.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_hub_providers.dart';

import '../../features/player/playback_test_support.dart';

class _SyncCloud extends FakeCloud {
  int snapshotCalls = 0;
  int legacySyncCalls = 0;
  final tombstones = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> syncSnapshotV2(
    ServiceCall call, {
    String? expectedPartition,
  }) async {
    snapshotCalls++;
    return {
      ...await super.syncSnapshotV2(call, expectedPartition: expectedPartition),
      'tombstones': tombstones,
    };
  }

  @override
  Future<void> synchronize(ServiceCall call) async {
    legacySyncCalls++;
  }
}

class _RoomStore implements RoomHubStore {
  @override
  Future<List<RecentRoomRef>> loadRecents() async => [];
  @override
  Future<void> saveRecents(List<RecentRoomRef> refs) async {}
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);

  test('sync merges remote library and history while backing up only the local queue', () async {
    final cloud = _SyncCloud();
    await cloud.ready;
    final persistence = LibraryPersistence();
    final songs = [song('one'), song('two')];
    final saved = session(songs);
    final removed = song('removed');
    final local = song('file', source: SourceCode.local);
    final remote = song('remote');
    await persistence.write(PlaybackSessionStore.documentId, saved.toJson());
    await persistence.write('player-library', {
      'favorites': [removed.key.toString(), local.key.toString()],
      'tracks': [storeLibraryTrack(removed), storeLibraryTrack(local)],
    });
    final listening = {
      'entries': [
        {
          'track': storeLibraryTrack(songs.first),
          'day': '2026-10-13',
          'milliseconds': 60000,
          'plays': 1,
          'lastPlayed': '2026-10-13T08:00:00.000Z',
        },
      ],
    };
    await persistence.write('listening-history', listening);
    final container = ProviderContainer(
      overrides: [
        cloudRepositoryProvider.overrideWithValue(cloud),
        libraryPersistenceProvider.overrideWithValue(persistence),
        roomHubStoreProvider.overrideWithValue(_RoomStore()),
      ],
    );
    addTearDown(() async {
      container.dispose();
      persistence.dispose();
      cloud.dispose();
      await cloud.store.close();
    });
    final loaded = Completer<void>();
    final subscription = container.listen(syncNotifierProvider, (_, next) {
      if (next.status == SyncStatus.disconnected && !loaded.isCompleted) {
        loaded.complete();
      }
    });
    await loaded.future.timeout(const Duration(seconds: 5));
    subscription.close();
    await cloud.login();
    final device = await container.read(cloudSyncQueueProvider).deviceId();
    final localListening = projectSyncEntities(
      'listening-history',
      listening,
      deviceId: device,
    ).values.single;
    final remoteListening = SyncEntity('listening', 'other-listening', {
      ...localListening.payload,
      'deviceId': 'other-device',
      'milliseconds': 30000,
    });
    final foreignSession = SyncEntity(
      PlaybackSessionBackup.entityType,
      'other-device',
      session(
        [remote],
        current: 0,
        mode: PlaybackMode.singleLoop,
      ).toCloudJson('other-device'),
    );
    for (final entity in [
      SyncEntity('favorite', remote.key.toString(), {
        'track': storeLibraryTrack(remote),
      }),
      SyncEntity(localListening.type, localListening.id, {
        ...localListening.payload,
        'milliseconds': 120000,
      }),
      remoteListening,
      foreignSession,
    ]) {
      cloud.entities['alice:${entity.id}'] = entity.toJson();
    }
    cloud.tombstones.add({
      'entityType': 'favorite',
      'entityId': removed.key.toString(),
    });
    final before = container.read(playerProvider);
    final sync = container.read(syncNotifierProvider.notifier);

    await sync.synchronize();

    expect(container.read(syncNotifierProvider).status, SyncStatus.synced);
    expect(cloud.snapshotCalls, 1);
    expect(cloud.legacySyncCalls, 1);
    final after = container.read(playerProvider);
    expect(after.favorites, {remote.key.toString(), local.key.toString()});
    expect(after.queue, same(before.queue));
    expect(after.currentTrack, same(before.currentTrack));
    expect(after.mode, PlaybackMode.shuffle);
    expect(after.isPlaying, isFalse);
    expect(container.read(settingsProvider).autoPlayOnStartup, isFalse);
    final history = container.read(listeningHistoryProvider).single;
    expect(history.milliseconds, 90000);
    expect(history.plays, 2);
    expect(persistence.read('listening-history'), listening);
    final backup = container.read(playbackSessionBackupProvider);
    final backupDevice = await backup.deviceId();
    final payload = cloud.entities['alice:$backupDevice']!['payload'] as Map;
    expect(payload['currentId'], saved.currentId);
    expect(payload['mode'], saved.mode.name);
    expect(payload['queue'], saved.toCloudJson(backupDevice)['queue']);
    final uploaded = cloud.batches.length;

    await sync.synchronize();
    await container.read(cloudSyncQueueProvider).flush();

    expect(container.read(listeningHistoryProvider).single.milliseconds, 90000);
    expect(cloud.batches, hasLength(uploaded));
    expect(cloud.snapshotCalls, 2);
    expect(cloud.legacySyncCalls, 2);
    expect(
      await cloud.store.pendingOperationCount(partition: cloud.partition!),
      0,
    );
    expect(
      container.read(playbackSessionStoreProvider).session!.currentId,
      saved.currentId,
    );

    final queue = container.read(cloudSyncQueueProvider);
    var immediateSyncs = 0;
    queue.addListener(() => immediateSyncs++);
    await persistence.write('listening-history', {
      'entries': [
        {...listening['entries']!.single, 'milliseconds': 61000},
      ],
    });
    await queue.flush();
    expect(immediateSyncs, 0);
    expect(cloud.snapshotCalls, 2);
    expect(
      await cloud.store.hasPendingSync(partition: cloud.partition!),
      isTrue,
    );
  });

  test('buffering keeps statistics in memory and pause flushes once', () async {
    final persistence = LibraryPersistence();
    var elapsed = Duration.zero;
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        listeningElapsedProvider.overrideWithValue(() => elapsed),
      ],
    );
    final writes = <Map<String, dynamic>>[];
    final subscription = persistence.changes.stream.listen((change) {
      if (change.key == 'listening-history') writes.add(change.value);
    });
    try {
      final history = container.read(listeningHistoryProvider.notifier);
      final track = song('batched');
      history.update(track: track, session: 1, audible: true);
      elapsed = const Duration(seconds: 5);
      history.update(track: track, session: 1, audible: false);
      await Future<void>.delayed(const Duration(milliseconds: 2100));
      expect(writes, isEmpty);

      elapsed = const Duration(seconds: 10);
      history.update(track: track, session: 1, audible: true);
      elapsed = const Duration(seconds: 30);
      final flushed = persistence.changes.stream.firstWhere(
        (change) => change.key == 'listening-history',
      );
      history.update(session: 1, audible: false);
      await flushed.timeout(const Duration(seconds: 5));
      await history.flush();
      expect(writes, hasLength(1));
      final entries = container.read(listeningHistoryProvider);
      expect(entries.fold(0, (sum, entry) => sum + entry.milliseconds), 25000);
      expect(entries.fold(0, (sum, entry) => sum + entry.plays), 1);
    } finally {
      container.dispose();
      await subscription.cancel();
      persistence.dispose();
    }
  });
}
