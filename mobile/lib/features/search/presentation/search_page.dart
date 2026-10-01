import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/source_picker_sheet.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/search/presentation/search_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key, this.initialQuery, this.initialSource});
  final String? initialQuery;
  final String? initialSource;
  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  String _submitted = '';
  SearchType _type = SearchType.track;
  String? _initialSource;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.initialQuery?.trim() ?? '';
    _submitted = _controller.text;
    _initialSource = widget.initialSource;
    _controller.addListener(_inputChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.removeListener(_inputChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) return;
    _controller.text = query;
    _debounce?.cancel();
    _focusNode.unfocus();
    setState(() => _submitted = query);
  }

  void _inputChanged() {
    _debounce?.cancel();
    final value = _controller.value;
    final query = value.text.trim();
    if (query == _submitted) return;
    // Removing the previous feed releases its request subscription immediately.
    setState(() => _submitted = '');
    if (query.isEmpty ||
        (value.composing.isValid && !value.composing.isCollapsed)) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _submitted = query);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final source = _initialSource ?? ref.watch<String>(searchSourceProvider);
    final history = ref.watch(searchHistoryProvider);
    final query = searchQuery(source, _submitted, _type);
    if (_submitted.isNotEmpty) {
      ref.listen(catalogFeedProvider(query), (previous, next) {
        if (!next.loading && next.error == null && !next.stale) {
          ref.read(searchHistoryProvider.notifier).add(query.value);
        }
      });
    }
    return Scaffold(
      body: NoraPageBackdrop(
        child: SafeArea(
          child: Material(
            type: MaterialType.transparency,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.colors.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: tokens.colors.hairline),
                        ),
                        child: Row(
                          children: [
                            SourceChip(
                              value: source,
                              onTap: () => showSourcePickerSheet(
                                context,
                                sources: catalogSources,
                                current: source,
                                onSelect: (code) {
                                  setState(() => _initialSource = null);
                                  ref
                                      .read(searchSourceProvider.notifier)
                                      .set(code);
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _controller,
                                focusNode: _focusNode,
                                autofocus: _submitted.isEmpty,
                                textInputAction: TextInputAction.search,
                                decoration: const InputDecoration(
                                  hintText: '搜索音乐',
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                                onSubmitted: _submit,
                              ),
                            ),
                            IconButton(
                              tooltip: '搜索',
                              icon: const Icon(Icons.search),
                              onPressed: () => _submit(_controller.text),
                            ),
                          ],
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => routeBack(context, '/discover'),
                      child: const Text('取消'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                if (_submitted.isEmpty) ...[
                  if (_controller.text.trim().isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.search),
                      title: Text('搜索「${_controller.text.trim()}」'),
                      onTap: () => _submit(_controller.text),
                    ),
                  SectionTitle(
                    '搜索历史',
                    trailing: IconButton(
                      tooltip: '清空搜索历史',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: history.isEmpty ? null : _clearHistory,
                    ),
                  ),
                  if (history.isEmpty) const Text('暂无搜索历史'),
                  for (final entry in history)
                    ListTile(
                      leading: const Icon(Icons.history),
                      title: Text(entry),
                      onTap: () => _submit(entry),
                      trailing: IconButton(
                        tooltip: '删除记录',
                        icon: const Icon(Icons.close),
                        onPressed: () => ref
                            .read(searchHistoryProvider.notifier)
                            .remove(entry),
                      ),
                    ),
                ] else ...[
                  SegmentedButton<SearchType>(
                    segments: const [
                      ButtonSegment(value: SearchType.track, label: Text('单曲')),
                      ButtonSegment(
                        value: SearchType.artist,
                        label: Text('歌手'),
                      ),
                      ButtonSegment(
                        value: SearchType.playlist,
                        label: Text('歌单'),
                      ),
                    ],
                    selected: {_type},
                    onSelectionChanged: (value) =>
                        setState(() => _type = value.single),
                  ),
                  const SizedBox(height: 16),
                  CatalogFeedBody(query: query),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空搜索历史？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      ref.read(searchHistoryProvider.notifier).clear();
    }
  }
}
