import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 搜索页的三种视图状态：初始（热搜+历史）、输入联想、搜索结果。
enum SearchPageState { initial, suggest, result }

/// 联想条目类型：直接提交项、热词匹配、历史匹配。
enum SearchSuggestionKind { submit, hot, history }

/// 搜索联想列表中的单条建议。
final class SearchSuggestion {
  /// 构造联想条目；label 为展示文案，query 为点击后实际提交的查询。
  const SearchSuggestion({
    required this.label,
    required this.query,
    required this.kind,
  });

  /// 展示在联想列表中的文案。
  final String label;
  /// 点击后提交搜索的查询词。
  final String query;
  /// 联想条目的来源类型。
  final SearchSuggestionKind kind;
}

/// 内置热门搜索词；hot 标记是否展示「热」角标。
final class HotSearchWord {
  /// 构造热搜词条；query 既是展示文案也是提交内容。
  const HotSearchWord(this.query, {this.hot = false});

  /// 搜索词文本。
  final String query;
  /// 是否为高热词条。
  final bool hot;
}

/// 内置热门搜索词列表，供初始页展示与联想匹配共用。
const _platformHotSearchWords = <HotSearchWord>[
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

List<HotSearchWord> get hotSearchWords => isIOS
    ? const [HotSearchWord('晨光'), HotSearchWord('雨后'), HotSearchWord('暮色')]
    : _platformHotSearchWords;

/// 生成搜索联想：首条为「搜索「词」」直接提交项，其后按前缀匹配热搜词与历史记录，
/// 大小写不敏感去重，最多返回 8 条，避免联想列表过长。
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

  // 加入一条候选：仅保留非空、前缀匹配当前输入（忽略大小写）且未出现过的词。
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

/// 维护搜索页当前视图状态（初始/联想/结果）。
class SearchPageStateNotifier extends Notifier<SearchPageState> {
  @override
  SearchPageState build() => SearchPageState.initial;

  /// 切换搜索页视图状态。
  void set(SearchPageState value) => state = value;
}

/// 维护搜索输入框的查询文本。
class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  /// 更新当前查询文本。
  void set(String value) => state = value;
}

/// 维护当前选中的搜索分段（单曲/歌手/歌单）。
class SearchSegmentNotifier extends Notifier<String> {
  @override
  String build() => 'song';

  /// 更新当前分段标识，默认单曲。
  void set(String value) => state = value;
}

/// 维护搜索来源平台。
class SearchSourceNotifier extends Notifier<String> {
  @override
  String build() {
    if (isIOS) return 'demo';
    // 跟随设置里的默认平台；聚合平台（agg）在搜索场景映射为全平台（all）。
    final platform = ref.watch(
      settingsProvider.select((settings) => settings.defaultPlatform),
    );
    return platform == 'agg' ? 'all' : platform;
  }

  /// 切换搜索来源平台编码。
  void set(String value) => state = value;
}

/// 维护搜索历史：去重、最多保留 10 条，并持久化到库存储。
class SearchHistoryNotifier extends Notifier<List<String>> {
  /// 库存储中的键名。
  static const _storageKey = 'search-history';

  @override
  List<String> build() {
    // 从持久化文档恢复历史：版本号不匹配或格式异常时视为空，
    // 逐项 trim、去重并截断到最近 10 条。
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

  /// 记录一次搜索：trim 后置顶插入、去重并截断到 10 条，随后持久化。
  void add(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    state = [trimmed, ...state.where((h) => h != trimmed)].take(10).toList();
    _persist();
  }

  /// 删除指定的一条搜索历史。
  void remove(String query) {
    state = state.where((h) => h != query).toList();
    _persist();
  }

  /// 清空全部搜索历史。
  void clear() {
    state = [];
    _persist();
  }

  /// 异步写回库存储；失败静默忽略，不阻塞搜索交互。
  void _persist() {
    unawaited(
      ref
          .read(libraryPersistenceProvider)
          .write(_storageKey, {'version': 1, 'queries': state})
          .catchError((Object _) {}),
    );
  }
}

/// 维护搜索结果的分页页码（从 1 开始）。
class SearchPageNotifier extends Notifier<int> {
  @override
  int build() => 1;

  /// 跳转到指定页码（如切换搜索类型时重置）。
  void set(int value) => state = value;

  /// 翻到下一页。
  void increment() => state = state + 1;
}

/// 搜索页视图状态 provider。
final searchPageStateProvider =
    NotifierProvider<SearchPageStateNotifier, SearchPageState>(
      SearchPageStateNotifier.new,
    );

/// 当前查询文本 provider。
final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(
  SearchQueryNotifier.new,
);

/// 当前搜索分段（单曲/歌手/歌单）provider。
final searchSegmentProvider = NotifierProvider<SearchSegmentNotifier, String>(
  SearchSegmentNotifier.new,
);

/// 当前搜索来源平台 provider。
final searchSourceProvider = NotifierProvider<SearchSourceNotifier, String>(
  SearchSourceNotifier.new,
);

/// 搜索历史列表 provider。
final searchHistoryProvider =
    NotifierProvider<SearchHistoryNotifier, List<String>>(
      SearchHistoryNotifier.new,
    );

/// 搜索结果分页页码 provider。
final searchPageProvider = NotifierProvider<SearchPageNotifier, int>(
  SearchPageNotifier.new,
);

/// 便捷方法：向搜索历史追加一条查询。
void addSearchHistory(WidgetRef ref, String query) {
  ref.read(searchHistoryProvider.notifier).add(query);
}

/// 便捷方法：删除指定的一条搜索历史。
void removeSearchHistory(WidgetRef ref, String query) {
  ref.read(searchHistoryProvider.notifier).remove(query);
}

/// 便捷方法：清空搜索历史。
void clearSearchHistory(WidgetRef ref) {
  ref.read(searchHistoryProvider.notifier).clear();
}
