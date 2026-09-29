import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

String discoveryCatalogSource(String selected, String defaultPlatform) =>
    selected == 'all'
    ? (defaultPlatform == 'agg' ? 'kw' : defaultPlatform)
    : selected;

class DiscoverCategoryNotifier extends Notifier<String> {
  @override
  String build() => '热门';

  void set(String value) => state = value;
}

class DiscoverExpandedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

class DiscoverSourceNotifier extends Notifier<String> {
  @override
  String build() {
    final platform = ref.watch(
      settingsProvider.select((settings) => settings.defaultPlatform),
    );
    return platform == 'agg' ? 'all' : platform;
  }

  void set(String value) => state = value;
}

final discoverCategoryProvider =
    NotifierProvider<DiscoverCategoryNotifier, String>(
      DiscoverCategoryNotifier.new,
    );

final discoverExpandedProvider =
    NotifierProvider<DiscoverExpandedNotifier, bool>(
      DiscoverExpandedNotifier.new,
    );

final discoverSourceProvider = NotifierProvider<DiscoverSourceNotifier, String>(
  DiscoverSourceNotifier.new,
);
