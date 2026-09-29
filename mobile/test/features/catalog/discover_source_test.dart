import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/search/presentation/search_notifier.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

void main() {
  test('aggregate search keeps discovery feeds on the configured source', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(discoverSourceProvider), 'all');
    expect(container.read(searchSourceProvider), 'all');
    expect(discoveryCatalogSource('all', 'agg'), 'kw');
    expect(discoveryCatalogSource('all', 'kg'), 'kg');
    expect(discoveryCatalogSource('wy', 'kg'), 'wy');

    container.read(settingsProvider.notifier).setDefaultPlatform('tx');
    expect(container.read(discoverSourceProvider), 'tx');
    container.read(discoverSourceProvider.notifier).set('all');
    expect(
      discoveryCatalogSource(
        container.read(discoverSourceProvider),
        container.read(settingsProvider).defaultPlatform,
      ),
      'tx',
    );
  });
}
