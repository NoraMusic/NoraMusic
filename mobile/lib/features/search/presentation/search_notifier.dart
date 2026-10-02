import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

enum SearchPageState { initial, suggest, result }

enum SearchSuggestionKind { submit, hot, history }

final class SearchSuggestion {
  const SearchSuggestion({
    required this.label,
    required this.query,
    required this.kind,
  });

  final String label;
  final String query;
  final SearchSuggestionKind kind;
}

final class HotSearchWord {
  const HotSearchWord(this.query, {this.hot = false});

  final String query;
  final bool hot;
}

const hotSearchWords = <HotSearchWord>[
  HotSearchWord('周杰伦', hot: true),
  HotSearchWord('晴天'),
  HotSearchWord('起风了', hot: true),
  HotSearchWord('陈奕迅'),
  HotSearchWord('孤勇者', hot: true),
  HotSearchWord('王菲'),
  HotSearchWord('林俊杰'),
  HotSearchWord('海阔天空'),
  HotSearchWord('新歌榜', hot: true),
  HotSearchWord('邓紫棋'),
];

List<SearchSuggestion> searchSuggestions(
  String query,
  Iterable<String> history,
) {
  final trimmed = query.trim();
  if (trimmed.isEmpty) return const [];

  final lowerQuery = trimmed.toLowerCase();
  final suggestions = <SearchSuggestion>[
    SearchSuggestion(
      label: '搜索「$trimmed」',
      query: trimmed,
      kind: SearchSuggestionKind.submit,
    ),
  ];
  final seen = <String>{lowerQuery};

  void add(String value, SearchSuggestionKind kind) {
    final candidate = value.trim();
    if (candidate.isEmpty ||
        !candidate.toLowerCase().startsWith(lowerQuery) ||
        !seen.add(candidate.toLowerCase())) {
      return;
    }
    suggestions.add(
      SearchSuggestion(label: candidate, query: candidate, kind: kind),
    );
  }

  for (final word in hotSearchWords) {
    add(word.query, SearchSuggestionKind.hot);
  }
  for (final entry in history) {
    add(entry, SearchSuggestionKind.history);
  }
  return suggestions.take(8).toList(growable: false);
}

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
  static const _storageKey = 'search-history';

  @override
  List<String> build() {
    final document = ref.read(libraryPersistenceProvider).read(_storageKey);
    final version = document?['version'];
    if (version != null && version != 1) {
      return const [];
    }
    final raw = document?['queries'];
    if (raw is! List) return const [];

    final values = <String>[];
    final seen = <String>{};
    for (final value in raw) {
      if (value is! String) continue;
      final query = value.trim();
      if (query.isEmpty || !seen.add(query)) continue;
      values.add(query);
      if (values.length == 10) break;
    }
    return values;
  }

  void add(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    state = [trimmed, ...state.where((h) => h != trimmed)].take(10).toList();
    _persist();
  }

  void remove(String query) {
    state = state.where((h) => h != query).toList();
    _persist();
  }

  void clear() {
    state = [];
    _persist();
  }

  void _persist() {
    unawaited(
      ref
          .read(libraryPersistenceProvider)
          .write(_storageKey, {'version': 1, 'queries': state})
          .catchError((Object _) {}),
    );
  }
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
