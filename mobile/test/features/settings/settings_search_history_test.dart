import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/settings_search_history.dart';

void main() {
  late LibraryPersistence persistence;

  setUp(() {
    persistence = LibraryPersistence();
  });

  tearDown(() {
    persistence.dispose();
  });

  test('loads, validates, and persists settings search history', () async {
    await persistence.write('settings-search-history', {
      'version': 1,
      'queries': [' 歌词 ', '', 42, '缓存', '歌词', '主题'],
    });
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    addTearDown(container.dispose);

    expect(container.read(settingsSearchHistoryProvider), ['歌词', '缓存', '主题']);

    container.read(settingsSearchHistoryProvider.notifier).add('缓存');
    expect(container.read(settingsSearchHistoryProvider), ['缓存', '歌词', '主题']);
    await persistence.flush();
    expect(persistence.read('settings-search-history'), {
      'version': 1,
      'queries': ['缓存', '歌词', '主题'],
    });

    container.read(settingsSearchHistoryProvider.notifier).clear();
    await persistence.flush();
    expect(container.read(settingsSearchHistoryProvider), isEmpty);
    expect(persistence.read('settings-search-history')?['queries'], isEmpty);
  });

  test('history keeps only the newest five entries', () {
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(settingsSearchHistoryProvider.notifier);

    for (var i = 0; i < 6; i++) {
      notifier.add('keyword-$i');
    }

    expect(container.read(settingsSearchHistoryProvider), [
      'keyword-5',
      'keyword-4',
      'keyword-3',
      'keyword-2',
      'keyword-1',
    ]);
  });

  test('ignores unsupported history document versions', () async {
    await persistence.write('settings-search-history', {
      'version': 2,
      'queries': ['should-not-load'],
    });
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    addTearDown(container.dispose);

    expect(container.read(settingsSearchHistoryProvider), isEmpty);
  });
}
