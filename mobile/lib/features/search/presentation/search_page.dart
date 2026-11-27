import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/source_picker_sheet.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/search/presentation/search_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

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
    _focusNode.addListener(_onFocusChanged);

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
    _focusNode.removeListener(_onFocusChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  void _clearInput() {
    _settingController = true;
    _controller.clear();
    _settingController = false;
    setState(() {
      _submitted = '';
      _pageState = SearchPageState.initial;
    });
    _focusNode.requestFocus();
  }

  void _fillInput(String text) {
    _settingController = true;
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
    _settingController = false;
    setState(() {
      _submitted = '';
      _pageState = SearchPageState.suggest;
    });
    _focusNode.requestFocus();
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
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final source = _initialSource ?? ref.watch<String>(searchSourceProvider);
    final history = ref.watch(searchHistoryProvider);
    final query = searchQuery(source, _submitted, _type);
    final input = _controller.text.trim();

    final bodyStyle = tokens.typo.body;
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(bodyStyle.fontSize!) *
        (bodyStyle.height ?? 1.4);
    final inputHeight = math.max(kToolbarHeight, lineHeight + tokens.space.xxl);
    final segmentHeight = math.max(kMinInteractiveDimension, lineHeight);
    final showsSegments = _pageState == SearchPageState.result;

    return Scaffold(
      body: NoraPageBackdrop(
        child: Material(
          type: MaterialType.transparency,
          child: ImmersiveGlassAppBar(
            toolbarHeight:
                inputHeight +
                (showsSegments
                    ? segmentHeight + tokens.space.sm + tokens.space.xs * 2
                    : 0),
            header: Column(
              children: [
                SizedBox(
                  height: inputHeight,
                  child: Row(
                    children: [
                      Expanded(
                        child: NoraLiquidGlassSurface(
                          intensity: GlassIntensity.medium,
                          isPill: true,
                          interactiveTouch: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          border: _focusNode.hasFocus
                              ? Border.all(
                                  color: tokens.colors.accent.withValues(
                                    alpha: isDark ? 0.55 : 0.45,
                                  ),
                                  width: 1.15,
                                )
                              : null,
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
                                  autofocus:
                                      _pageState != SearchPageState.result,
                                  textInputAction: TextInputAction.search,
                                  style: tokens.typo.body,
                                  decoration: InputDecoration(
                                    hintText: '搜索歌曲、歌手、歌单…',
                                    hintStyle: tokens.typo.body.copyWith(
                                      color: tokens.colors.textTertiary,
                                    ),
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 8,
                                    ),
                                  ),
                                  onSubmitted: _submit,
                                ),
                              ),
                              if (_controller.text.isNotEmpty)
                                IconButton(
                                  tooltip: '清空输入',
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: tokens.colors.textTertiary,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  onPressed: _clearInput,
                                ),
                              IconButton(
                                tooltip: '搜索',
                                icon: Icon(
                                  Icons.search_rounded,
                                  size: 20,
                                  color: input.isNotEmpty
                                      ? tokens.colors.accent
                                      : tokens.colors.textSecondary,
                                ),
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
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => routeBack(context, '/discover'),
                        style: TextButton.styleFrom(
                          foregroundColor: tokens.colors.textSecondary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          minimumSize: const Size(0, kMinInteractiveDimension),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: tokens.typo.body,
                        ),
                        child: const Text('取消'),
                      ),
                    ],
                  ),
                ),
                if (showsSegments)
                  Padding(
                    padding: EdgeInsets.only(top: tokens.space.sm),
                    child: _SearchTypeSegmentedBar(
                      height: segmentHeight,
                      selected: _type,
                      onChanged: (next) {
                        if (next != _type) {
                          setState(() => _type = next);
                        }
                      },
                    ),
                  ),
              ],
            ),
            bodyBuilder: (topPadding) => ListView(
              padding: EdgeInsets.fromLTRB(18, topPadding, 18, 148),
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: switch (_pageState) {
                    SearchPageState.initial => KeyedSubtree(
                      key: const ValueKey('search-pane-initial'),
                      child: _buildInitialPane(tokens, history),
                    ),
                    SearchPageState.suggest => KeyedSubtree(
                      key: const ValueKey('search-pane-suggest'),
                      child: _buildSuggestionPane(tokens, input, history),
                    ),
                    SearchPageState.result => KeyedSubtree(
                      key: const ValueKey('search-pane-result'),
                      child: _buildResultPane(query),
                    ),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 初始态面板：紧凑历史胶囊 + 液态玻璃 Bento 热门搜索榜。
  Widget _buildInitialPane(NoraThemeTokens tokens, List<String> history) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (history.isNotEmpty) ...[
          Row(
            children: [
              Text('搜索历史', style: tokens.typo.heading),
              const Spacer(),
              Tooltip(
                message: '清空搜索历史',
                child: Semantics(
                  label: '清空搜索历史',
                  child: NoraGlassPillButton(
                    label: '清空',
                    icon: Icons.delete_outline_rounded,
                    iconSize: 15,
                    height: 30,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    lite: true,
                    enableBlur: false,
                    onTap: _clearHistory,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in history)
                _HistoryGlassTag(
                  label: entry,
                  onTap: () => _submit(entry),
                  onRemove: () =>
                      ref.read(searchHistoryProvider.notifier).remove(entry),
                ),
            ],
          ),
          const SizedBox(height: 22),
        ],
        NoraLiquidGlassSurface(
          intensity: GlassIntensity.medium,
          borderRadius: tokens.shape.rLg,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.local_fire_department_rounded,
                    size: 18,
                    color: tokens.colors.accent,
                  ),
                  const SizedBox(width: 6),
                  Text('热门搜索', style: tokens.typo.heading),
                  const Spacer(),
                  Text(
                    '实时热榜',
                    style: tokens.typo.label.copyWith(
                      color: tokens.colors.textTertiary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final singleColumn =
                      constraints.maxWidth < 290 || textScale >= 1.45;
                  if (singleColumn) {
                    return Column(
                      children: [
                        for (var i = 0; i < hotSearchWords.length; i++) ...[
                          if (i > 0) const SizedBox(height: 4),
                          _HotSearchRankTile(
                            rank: i + 1,
                            word: hotSearchWords[i],
                            onTap: () => _submit(hotSearchWords[i].query),
                          ),
                        ],
                      ],
                    );
                  }
                  final half = (hotSearchWords.length + 1) ~/ 2;
                  return Column(
                    children: [
                      for (var row = 0; row < half; row++) ...[
                        if (row > 0) const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: _HotSearchRankTile(
                                rank: row + 1,
                                word: hotSearchWords[row],
                                onTap: () => _submit(hotSearchWords[row].query),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: row + half < hotSearchWords.length
                                  ? _HotSearchRankTile(
                                      rank: row + half + 1,
                                      word: hotSearchWords[row + half],
                                      onTap: () => _submit(
                                        hotSearchWords[row + half].query,
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 联想态面板：液态玻璃建议列表卡片，支持高亮前缀与一键填入搜索框。
  Widget _buildSuggestionPane(
    NoraThemeTokens tokens,
    String input,
    List<String> history,
  ) {
    final suggestions = searchSuggestions(input, history);
    return NoraLiquidGlassSurface(
      intensity: GlassIntensity.medium,
      borderRadius: tokens.shape.rLg,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < suggestions.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 46,
                endIndent: 16,
                color: tokens.colors.hairline,
              ),
            _buildSuggestionRow(tokens, suggestions[i], input),
          ],
        ],
      ),
    );
  }

  Widget _buildSuggestionRow(
    NoraThemeTokens tokens,
    SearchSuggestion suggestion,
    String input,
  ) {
    final isSubmit = suggestion.kind == SearchSuggestionKind.submit;
    return InkWell(
      key: ValueKey('search-suggestion-${suggestion.query}'),
      onTap: () => _submit(suggestion.query),
      borderRadius: tokens.shape.rMd,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(
              _suggestionIcon(suggestion.kind),
              size: 18,
              color: suggestion.kind == SearchSuggestionKind.history
                  ? tokens.colors.textTertiary
                  : tokens.colors.accent,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _HighlightedSuggestionText(
                label: suggestion.label,
                query: input,
                isSubmit: isSubmit,
              ),
            ),
            if (!isSubmit)
              IconButton(
                tooltip: '填入搜索框',
                icon: Icon(
                  Icons.north_west_rounded,
                  size: 18,
                  color: tokens.colors.textTertiary,
                ),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () => _fillInput(suggestion.query),
              ),
          ],
        ),
      ),
    );
  }

  /// 按联想条目类型映射展示图标。
  IconData _suggestionIcon(SearchSuggestionKind kind) => switch (kind) {
    SearchSuggestionKind.submit => Icons.search_rounded,
    SearchSuggestionKind.hot => Icons.local_fire_department_rounded,
    SearchSuggestionKind.history => Icons.history_rounded,
  };

  /// 结果态面板：目录 feed 结果列表（分段切换已置顶于玻璃顶栏）。
  Widget _buildResultPane(CatalogFeedQuery query) {
    return CatalogFeedBody(query: query);
  }

  /// 弹确认对话框后清空搜索历史，防误删；对话框返回时页面可能已销毁，需检查 mounted。
  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => NoraGlassDialog(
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


/// 紧凑液态玻璃搜索历史胶囊，支持点击搜索与单条删除。
class _HistoryGlassTag extends StatelessWidget {
  const _HistoryGlassTag({
    required this.label,
    required this.onTap,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final maxTagWidth = MediaQuery.sizeOf(context).width - 48;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxTagWidth > 120 ? maxTagWidth : 120),
      child: NoraLiquidGlassSurface(
        intensity: GlassIntensity.light,
        isPill: true,
        lite: true,
        enableBlur: false,
        padding: const EdgeInsets.only(left: 12, right: 4, top: 4, bottom: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typo.caption.copyWith(
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Semantics(
              button: true,
              label: '删除记录',
              child: Tooltip(
                message: '删除记录',
                child: InkResponse(
                  onTap: onRemove,
                  radius: 14,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: tokens.colors.textTertiary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 热门搜索榜行项：前三名使用名次强调色，高热词条附带轻量「热」标。
class _HotSearchRankTile extends StatelessWidget {
  const _HotSearchRankTile({
    required this.rank,
    required this.word,
    required this.onTap,
  });

  final int rank;
  final HotSearchWord word;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final rankColor = switch (rank) {
      1 => tokens.colors.rankFirst,
      2 => tokens.colors.rankSecond,
      3 => tokens.colors.rankThird,
      _ => tokens.colors.textTertiary,
    };

    return InkWell(
      key: ValueKey('hot-search-${word.query}'),
      onTap: onTap,
      borderRadius: tokens.shape.rSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: tokens.typo.numeric.copyWith(
                  fontWeight: rank <= 3 ? FontWeight.w800 : FontWeight.w600,
                  color: rankColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                word.query,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typo.body.copyWith(
                  fontWeight: rank <= 3 ? FontWeight.w600 : FontWeight.w500,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ),
            if (word.hot) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: tokens.colors.accentSubtle,
                  borderRadius: tokens.shape.rXs,
                ),
                child: Text(
                  '热',
                  style: tokens.typo.label.copyWith(
                    color: tokens.colors.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 联想词高亮文本：对当前输入命中的前缀或片段应用主题强调色。
class _HighlightedSuggestionText extends StatelessWidget {
  const _HighlightedSuggestionText({
    required this.label,
    required this.query,
    required this.isSubmit,
  });

  final String label;
  final String query;
  final bool isSubmit;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final baseStyle = tokens.typo.body.copyWith(
      color: isSubmit ? tokens.colors.accent : tokens.colors.textPrimary,
      fontWeight: isSubmit ? FontWeight.w600 : FontWeight.w400,
    );

    if (isSubmit || query.isEmpty) {
      return Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }

    final lowerLabel = label.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final matchIndex = lowerLabel.indexOf(lowerQuery);
    if (matchIndex < 0) {
      return Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }

    final matchEnd = matchIndex + query.length;
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          if (matchIndex > 0) TextSpan(text: label.substring(0, matchIndex)),
          TextSpan(
            text: label.substring(matchIndex, matchEnd),
            style: baseStyle.copyWith(
              color: tokens.colors.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (matchEnd < label.length) TextSpan(text: label.substring(matchEnd)),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// 结果态置顶液态玻璃分段切换器（单曲 / 歌手 / 歌单）。
class _SearchTypeSegmentedBar extends StatelessWidget {
  const _SearchTypeSegmentedBar({
    required this.height,
    required this.selected,
    required this.onChanged,
  });

  final double height;
  final SearchType selected;
  final ValueChanged<SearchType> onChanged;

  static const _items = [
    (SearchType.track, '单曲'),
    (SearchType.artist, '歌手'),
    (SearchType.playlist, '歌单'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final selectedIndex = _items.indexWhere((item) => item.$1 == selected);

    return NoraLiquidGlassSurface(
      intensity: GlassIntensity.light,
      isPill: true,
      lite: true,
      enableBlur: false,
      padding: EdgeInsets.all(tokens.space.xs),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / _items.length;
          return SizedBox(
            height: height,
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: selectedIndex * segmentWidth,
                  top: 0,
                  bottom: 0,
                  width: segmentWidth,
                  child: NoraLiquidGlassSurface(
                    intensity: GlassIntensity.light,
                    isPill: true,
                    lite: true,
                    enableBlur: false,
                    tint: tokens.colors.canvasElevated.withValues(
                      alpha: isDark ? 0.85 : 0.94,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
                Row(
                  children: [
                    for (final (type, label) in _items)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: type == selected,
                          label: label,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onChanged(type),
                            child: Center(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typo.body.copyWith(
                                  color: type == selected
                                      ? tokens.colors.accent
                                      : tokens.colors.textSecondary,
                                  fontWeight: type == selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
