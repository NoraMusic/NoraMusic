import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// 设置搜索历史:最多保留最近 [limit] 条关键词,用于设置搜索页快速搜索。
class SettingsSearchHistoryNotifier extends Notifier<List<String>> {
  static const _storageKey = 'settings-search-history';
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

  void add(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    state = [
      trimmed,
      ...state.where((h) => h != trimmed),
    ].take(limit).toList();
    _persist();
  }

  void clear() {
    state = const [];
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

final settingsSearchHistoryProvider =
    NotifierProvider<SettingsSearchHistoryNotifier, List<String>>(
      SettingsSearchHistoryNotifier.new,
    );
