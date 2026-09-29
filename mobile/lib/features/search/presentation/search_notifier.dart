import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

enum SearchPageState { initial, suggest, result }

class SearchPageStateNotifier extends Notifier<SearchPageState> {
  @override
  SearchPageState build() => SearchPageState.initial;

  void set(SearchPageState value) => state = value;
}

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value;
}

class SearchSegmentNotifier extends Notifier<String> {
  @override
  String build() => 'song';

  void set(String value) => state = value;
}

class SearchSourceNotifier extends Notifier<String> {
  @override
  String build() {
    final platform = ref.watch(
      settingsProvider.select((settings) => settings.defaultPlatform),
    );
    return platform == 'agg' ? 'all' : platform;
  }

  void set(String value) => state = value;
}

class SearchHistoryNotifier extends Notifier<List<String>> {
  @override
  List<String> build() => [];

  void add(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    state = [trimmed, ...state.where((h) => h != trimmed)].take(10).toList();
  }

  void remove(String query) {
    state = state.where((h) => h != query).toList();
  }

  void clear() => state = [];
}

class SearchPageNotifier extends Notifier<int> {
  @override
  int build() => 1;

  void set(int value) => state = value;

  void increment() => state = state + 1;
}

final searchPageStateProvider =
    NotifierProvider<SearchPageStateNotifier, SearchPageState>(
      SearchPageStateNotifier.new,
    );

final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(
  SearchQueryNotifier.new,
);

final searchSegmentProvider = NotifierProvider<SearchSegmentNotifier, String>(
  SearchSegmentNotifier.new,
);

final searchSourceProvider = NotifierProvider<SearchSourceNotifier, String>(
  SearchSourceNotifier.new,
);

final searchHistoryProvider =
    NotifierProvider<SearchHistoryNotifier, List<String>>(
      SearchHistoryNotifier.new,
    );

final searchPageProvider = NotifierProvider<SearchPageNotifier, int>(
  SearchPageNotifier.new,
);

void addSearchHistory(WidgetRef ref, String query) {
  ref.read(searchHistoryProvider.notifier).add(query);
}

void removeSearchHistory(WidgetRef ref, String query) {
  ref.read(searchHistoryProvider.notifier).remove(query);
}

void clearSearchHistory(WidgetRef ref) {
  ref.read(searchHistoryProvider.notifier).clear();
}
