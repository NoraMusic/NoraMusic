import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

class _FailingStore extends CloudStore {
  _FailingStore() : super(NativeDatabase.memory());
  bool fail = true;
  @override
  Future<void> put(String bucket, String id, Map<String, dynamic> value) async {
    if (fail) throw StateError('Disk unavailable');
    await super.put(bucket, id, value);
  }
}

void main() {
  test('auto cache defaults enabled and survives database reopen', () async {
    final root = await Directory.systemTemp.createTemp('nora-cache-settings');
    final file = File('${root.path}/settings.sqlite');
    var store = CloudStore(NativeDatabase(file));
    var persistence = LibraryPersistence(store);
    await persistence.initialize();
    var container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    expect(container.read(settingsProvider).autoCache, isTrue);
    await container.read(settingsProvider.notifier).setAutoCache(false);
    expect(container.read(settingsProvider).autoCache, isFalse);
    container.dispose();
    persistence.dispose();
    await store.close();
    store = CloudStore(NativeDatabase(file));
    persistence = LibraryPersistence(store);
    await persistence.initialize();
    container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    try {
      expect(container.read(settingsProvider).autoCache, isFalse);
    } finally {
      container.dispose();
      persistence.dispose();
      await store.close();
      await root.delete(recursive: true);
    }
  });
  test('failed save is visible and retry persists the setting', () async {
    final store = _FailingStore();
    final persistence = LibraryPersistence(store);
    await persistence.initialize();
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    try {
      final settings = container.read(settingsProvider.notifier);
      await settings.setAutoCache(false);
      expect(container.read(settingsProvider).cacheSettingsError, isNotNull);
      expect(container.read(settingsProvider).autoCache, isTrue);
      store.fail = false;
      await settings.setAutoCache(false);
      expect(container.read(settingsProvider).cacheSettingsError, isNull);
      expect(container.read(settingsProvider).autoCache, isFalse);
      expect(
        (await store.list(LibraryPersistence.bucket))
            .single['value']['enabled'],
        isFalse,
      );
    } finally {
      container.dispose();
      persistence.dispose();
      await store.close();
    }
  });
}
