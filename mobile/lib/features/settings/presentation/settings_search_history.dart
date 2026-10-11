import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// 设置搜索历史:最多保留最近 [limit] 条关键词,用于设置搜索页快速搜索。
class SettingsSearchHistoryNotifier extends Notifier<List<String>> {
  static const _storageKey = 'settings-search-history';
  /// 最多保留的历史关键词条数。
  static const limit = 5;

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
      if (values.length == limit) break;
    }
    return values;
  }

  /// 记录一条搜索关键词:置顶去重,超出上限时丢弃最旧记录。
  void add(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    state = [
      trimmed,
      ...state.where((h) => h != trimmed),
    ].take(limit).toList();
    _persist();
  }

  /// 清空搜索历史并同步更新本地存储。
  void clear() {
    state = const [];
    _persist();
  }

  /// 异步写入本地存储;失败静默忽略,不阻塞交互。
  void _persist() {
    unawaited(
      ref
          .read(libraryPersistenceProvider)
          .write(_storageKey, {'version': 1, 'queries': state})
          .catchError((Object _) {}),
    );
  }
}

/// 设置搜索历史的全局 provider,内容为按最近使用排序的关键词列表。
final settingsSearchHistoryProvider =
    NotifierProvider<SettingsSearchHistoryNotifier, List<String>>(
      SettingsSearchHistoryNotifier.new,
    );
