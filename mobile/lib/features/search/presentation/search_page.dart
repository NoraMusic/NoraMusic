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

/// 搜索页：初始态展示热搜与历史，输入时联想，提交后展示分页结果，可切换来源平台与搜索类型。
class SearchPage extends ConsumerStatefulWidget {
  /// 构造搜索页；initialQuery/initialSource 用于外部入口带入查询词和指定平台。
  const SearchPage({super.key, this.initialQuery, this.initialSource});

  /// 进入页面时已提交的查询词，非空则直接展示结果态。
  final String? initialQuery;
  /// 进入页面时指定的搜索来源平台，优先于全局 searchSourceProvider。
  final String? initialSource;

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

/// 搜索页状态：管理输入文本、初始/联想/结果三态切换与搜索提交。
class _SearchPageState extends ConsumerState<SearchPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  String _submitted = '';
  SearchType _type = SearchType.track;
  SearchPageState _pageState = SearchPageState.initial;
  String? _initialSource;
  // 程序化改写输入框文本期间的抑制标记，避免监听器把回填误判为用户输入。
  bool _settingController = false;

  /// 带入的初始查询按已搜索处理直接进结果态，并在首帧后补写搜索历史。
  @override
  void initState() {
    super.initState();
    final initialQuery = widget.initialQuery?.trim() ?? '';
    _controller.text = initialQuery;
    _submitted = initialQuery;
    _pageState = initialQuery.isEmpty
        ? SearchPageState.initial
        : SearchPageState.result;
    _initialSource = widget.initialSource;
    _controller.addListener(_inputChanged);

    if (initialQuery.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(searchHistoryProvider.notifier).add(initialQuery);
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_inputChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// 提交搜索：trim 后回填输入框（光标移到末尾）、收起键盘、写入历史并切到结果态。
  void _submit(String value) {
    final query = value.trim();
    if (query.isEmpty) return;

    _settingController = true;
    _controller.text = query;
    _controller.selection = TextSelection.collapsed(offset: query.length);
    _settingController = false;
    _focusNode.unfocus();
    ref.read(searchHistoryProvider.notifier).add(query);
    setState(() {
      _submitted = query;
      _pageState = SearchPageState.result;
    });
  }

  /// 响应输入变化：程序回填、输入法组合中或文本与已提交查询相同时跳过，
  /// 避免打断输入；否则按是否为空切换到联想态或初始态。
  void _inputChanged() {
    if (_settingController) return;
    final value = _controller.value;
    if (value.composing.isValid && !value.composing.isCollapsed) return;

    final query = value.text.trim();
    if (query == _submitted && _pageState == SearchPageState.result) return;
    setState(() {
      _submitted = '';
      _pageState = query.isEmpty
          ? SearchPageState.initial
          : SearchPageState.suggest;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final source = _initialSource ?? ref.watch<String>(searchSourceProvider);
    final history = ref.watch(searchHistoryProvider);
    final query = searchQuery(source, _submitted, _type);
    final input = _controller.text.trim();

    return Scaffold(
      body: NoraPageBackdrop(
        child: SafeArea(
          bottom: false,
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
                          borderRadius: tokens.shape.rPill,
                          border: Border.all(color: tokens.colors.hairline),
                        ),
                        child: Row(
                          children: [
                            InlineSourceSelector(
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
                            const SourceSelectorDivider(),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                controller: _controller,
                                focusNode: _focusNode,
                                autofocus: _pageState != SearchPageState.result,
                                textInputAction: TextInputAction.search,
                                decoration: const InputDecoration(
                                  hintText: '搜索歌曲、歌手、歌单…',
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 8,
                                  ),
                                ),
                                onSubmitted: _submit,
                              ),
                            ),
                            IconButton(
                              tooltip: '搜索',
                              icon: const Icon(Icons.search, size: 22),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 36,
                              ),
                              onPressed: () => _submit(_controller.text),
                            ),
                          ],
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => routeBack(context, '/discover'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('取消'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                if (_pageState == SearchPageState.initial)
                  _buildInitialPane(tokens, history)
                else if (_pageState == SearchPageState.suggest)
                  _buildSuggestionPane(input, history)
                else
                  _buildResultPane(query),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 初始态面板：热门搜索词 chips + 搜索历史列表（含清空入口）。
  Widget _buildInitialPane(NoraThemeTokens tokens, List<String> history) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('热门搜索'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            for (final word in hotSearchWords) _hotSearchChip(tokens, word),
          ],
        ),
        const SizedBox(height: 22),
        SectionTitle(
          '搜索历史',
          trailing: IconButton(
            tooltip: '清空搜索历史',
            icon: const Icon(Icons.delete_outline, size: 20),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: history.isEmpty ? null : _clearHistory,
          ),
        ),
        if (history.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Text(
              '暂无搜索历史，试试上面的热门搜索',
              style: TextStyle(color: tokens.colors.textSecondary),
            ),
          )
        else
          for (final entry in history) _historyRow(entry),
      ],
    );
  }

  /// 热门搜索词条 chip；高热词条带「热」角标，点击直接提交搜索。
  Widget _hotSearchChip(NoraThemeTokens tokens, HotSearchWord word) {
    return ActionChip(
      key: ValueKey('hot-search-${word.query}'),
      onPressed: () => _submit(word.query),
      avatar: word.hot
          ? Container(
              width: 16,
              height: 16,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tokens.colors.accent,
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Text(
                '热',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          : null,
      label: Text(word.query),
    );
  }

  /// 历史记录行：点击重新搜索，尾部按钮单条删除。
  Widget _historyRow(String entry) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: const Icon(Icons.history),
      title: Text(entry, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: () => _submit(entry),
      trailing: IconButton(
        tooltip: '删除记录',
        icon: const Icon(Icons.close),
        onPressed: () => ref.read(searchHistoryProvider.notifier).remove(entry),
      ),
    );
  }

  /// 联想态面板：按当前输入生成建议列表，点击即提交。
  Widget _buildSuggestionPane(String input, List<String> history) {
    final suggestions = searchSuggestions(input, history);
    return Column(
      children: [
        for (final suggestion in suggestions)
          ListTile(
            key: ValueKey('search-suggestion-${suggestion.query}'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(_suggestionIcon(suggestion.kind)),
            title: Text(
              suggestion.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => _submit(suggestion.query),
          ),
      ],
    );
  }

  /// 按联想条目类型映射展示图标。
  IconData _suggestionIcon(SearchSuggestionKind kind) => switch (kind) {
    SearchSuggestionKind.submit => Icons.search,
    SearchSuggestionKind.hot => Icons.local_fire_department_outlined,
    SearchSuggestionKind.history => Icons.history,
  };

  /// 结果态面板：单曲/歌手/歌单分段切换 + 目录 feed 结果列表。
  Widget _buildResultPane(CatalogFeedQuery query) {
    return Column(
      children: [
        SegmentedButton<SearchType>(
          segments: const [
            ButtonSegment(value: SearchType.track, label: Text('单曲')),
            ButtonSegment(value: SearchType.artist, label: Text('歌手')),
            ButtonSegment(value: SearchType.playlist, label: Text('歌单')),
          ],
          selected: {_type},
          onSelectionChanged: (value) => setState(() => _type = value.single),
        ),
        const SizedBox(height: 16),
        CatalogFeedBody(query: query),
      ],
    );
  }

  /// 弹确认对话框后清空搜索历史，防误删；对话框返回时页面可能已销毁，需检查 mounted。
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
