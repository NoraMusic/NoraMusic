import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/source_picker_sheet.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';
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
    final source = _initialSource ?? ref.watch<String>(searchSourceProvider);
    final onlyTracks = source == SourceCode.qs.value;
    final history = ref.watch(searchHistoryProvider);
    final input = _controller.text.trim();
    final microDuration = MotionDurations.resolve(context, tokens.motion.fast);
    final paneDuration = MotionDurations.resolve(context, tokens.motion.normal);

    final bodyStyle = tokens.typo.body;
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(bodyStyle.fontSize!) *
        (bodyStyle.height ?? 1.4);
    final inputHeight = math.max(kToolbarHeight, lineHeight + tokens.space.xxl);
    final segmentHeight = math.max(
      _SearchTypeSegmentedBar.compactHeight,
      lineHeight + tokens.space.sm + tokens.space.xs * 2,
    );
    final segmentTapHeight = math.max(
      segmentHeight,
      math.max(kMinInteractiveDimension, tokens.heights.touchTarget),
    );
    final segmentSpacing = EdgeInsets.symmetric(vertical: tokens.space.xs);
    final segmentExtent = segmentTapHeight + segmentSpacing.vertical;
    final showsSegments = _pageState == SearchPageState.result && !onlyTracks;
    final searchBar = SizedBox(
      height: inputHeight,
      child: _buildSearchBar(tokens, source, microDuration),
    );
    final segments = _interactiveWhen(
      showsSegments,
      Padding(
        padding: segmentSpacing,
        child: _SearchTypeSegmentedBar(
          visualHeight: segmentHeight,
          tapHeight: segmentTapHeight,
          selected: _type,
          onChanged: (next) {
            if (next != _type) setState(() => _type = next);
          },
        ),
      ),
    );
    final pane = switch (_pageState) {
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
        child: CatalogFeedBody(
          query: searchQuery(
            source,
            _submitted,
            onlyTracks ? SearchType.track : _type,
          ),
        ),
      ),
    };

    return Scaffold(
      body: NoraPageBackdrop(
        child: Material(
          type: MaterialType.transparency,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: showsSegments ? 1.0 : 0.0),
            duration: paneDuration,
            curve: MotionCurves.contentFade,
            child: paneDuration == Duration.zero
                ? pane
                : AnimatedSwitcher(
                    duration: paneDuration,
                    reverseDuration: microDuration,
                    switchInCurve: MotionCurves.fadeThrough,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: _transitionPane,
                    layoutBuilder: _layoutPanes,
                    child: pane,
                  ),
            builder: (context, reveal, content) => ImmersiveGlassAppBar(
              // 用同一进度更新顶栏和列表顶部间距，避免两者在过渡中错位。
              toolbarHeight: inputHeight + segmentExtent * reveal,
              header: Column(
                children: [
                  searchBar,
                  if (reveal > 0)
                    ClipRect(
                      clipBehavior: reveal < 1 ? Clip.hardEdge : Clip.none,
                      child: Align(
                        alignment: Alignment.topCenter,
                        heightFactor: reveal,
                        child: Opacity(opacity: reveal, child: segments),
                      ),
                    ),
                ],
              ),
              bodyBuilder: (topPadding) => ListView(
                padding: EdgeInsets.fromLTRB(18, topPadding, 18, 148),
                children: [content!],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar(
    NoraThemeTokens tokens,
    String source,
    Duration duration,
  ) {
    final hasText = _controller.text.isNotEmpty;
    final focusAlpha = tokens.brightness == Brightness.dark ? 0.55 : 0.45;
    final hasQuery = _controller.text.trim().isNotEmpty;
    return Row(
      children: [
        Expanded(
          // 焦点描边单独绘制，保留同一个玻璃镜头和输入框。
          child: AnimatedContainer(
            duration: duration,
            curve: MotionCurves.micro,
            foregroundDecoration: BoxDecoration(
              borderRadius: tokens.shape.rPill,
              border: Border.all(
                color: tokens.colors.accent.withValues(
                  alpha: _focusNode.hasFocus ? focusAlpha : 0,
                ),
                width: 1.15,
              ),
            ),
            child: NoraLiquidGlassSurface(
              intensity: GlassIntensity.medium,
              isPill: true,
              interactiveTouch: duration != Duration.zero,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                children: [
                  Builder(
                    builder: (sourceContext) => InlineSourceSelector(
                      value: source,
                      onTap: () => showSourcePickerSheet(
                        context,
                        anchorContext: sourceContext,
                        sources: catalogSearchSources,
                        current: source,
                        onSelect: (code) {
                          setState(() => _initialSource = null);
                          ref.read(searchSourceProvider.notifier).set(code);
                        },
                      ),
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
                      style: tokens.typo.body,
                      decoration: InputDecoration(
                        hintText: source == SourceCode.qs.value
                            ? '搜索歌曲…'
                            : '搜索歌曲、歌手、歌单…',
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
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: hasText ? 1.0 : 0.0),
                    duration: duration,
                    curve: MotionCurves.micro,
                    child: _interactiveWhen(
                      hasText,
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
                    ),
                    builder: (context, reveal, child) => reveal == 0
                        ? const SizedBox.shrink()
                        : ClipRect(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              widthFactor: reveal,
                              child: Opacity(opacity: reveal, child: child),
                            ),
                          ),
                  ),
                  IconButton(
                    tooltip: '搜索',
                    icon: TweenAnimationBuilder<Color?>(
                      tween: ColorTween(
                        end: hasQuery
                            ? tokens.colors.accent
                            : tokens.colors.textSecondary,
                      ),
                      duration: duration,
                      curve: MotionCurves.micro,
                      builder: (context, color, _) =>
                          Icon(Icons.search_rounded, size: 20, color: color),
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
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () => routeBack(context, '/discover'),
          style: TextButton.styleFrom(
            foregroundColor: tokens.colors.textSecondary,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            minimumSize: const Size(0, kMinInteractiveDimension),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: tokens.typo.body,
          ),
          child: const Text('取消'),
        ),
      ],
    );
  }

  static Widget _transitionPane(Widget child, Animation<double> animation) {
    return FadeTransition(
      opacity: animation,
      child: AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) => Transform.translate(
          offset: Offset(
            0,
            NoraTokens.of(context).motion.enterOffset * (1 - animation.value),
          ),
          child: child,
        ),
      ),
    );
  }

  static Widget _layoutPanes(Widget? current, List<Widget> outgoing) {
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        for (final pane in [...outgoing, ?current])
          _interactiveWhen(
            identical(pane, current),
            HeroMode(enabled: identical(pane, current), child: pane),
            key: pane.key,
          ),
      ],
    );
  }

  static Widget _interactiveWhen(bool active, Widget child, {Key? key}) {
    return IgnorePointer(
      key: key,
      ignoring: !active,
      child: ExcludeFocus(
        excluding: !active,
        child: ExcludeSemantics(excluding: !active, child: child),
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
        // 使用共享轻量玻璃，避免卡片淡入淡出时折射背景闪黑。
        GlassCard(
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
    return GlassCard(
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

/// 搜索结果的分段切换器（单曲 / 歌手 / 歌单）。
class _SearchTypeSegmentedBar extends StatelessWidget {
  const _SearchTypeSegmentedBar({
    required this.visualHeight,
    required this.tapHeight,
    required this.selected,
    required this.onChanged,
  });

  static const double compactHeight = 40;

  final double visualHeight;
  final double tapHeight;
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
    final inset = tokens.space.xs;
    final verticalInset = (tapHeight - visualHeight) / 2;
    final radius = tokens.shape.rPill;
    final selectedSurface = isDark
        ? tokens.colors.surface
        : tokens.colors.canvasElevated;
    final selectedText = isDark
        ? tokens.colors.accent
        : tokens.colors.accentPress;

    return SizedBox(
      height: tapHeight,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: verticalInset),
            child: DecoratedBox(
              key: const ValueKey('search-segment-track'),
              decoration: BoxDecoration(
                borderRadius: radius,
                color: isDark
                    ? tokens.colors.surfaceSunken.withValues(alpha: 0.8)
                    : tokens.colors.shadow.withValues(alpha: 0.05),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: inset,
              vertical: verticalInset + inset,
            ),
            child: AnimatedAlign(
              duration: MotionDurations.resolve(context, tokens.motion.normal),
              curve: MotionCurves.contentFade,
              alignment: AlignmentDirectional(
                2 * selectedIndex / (_items.length - 1) - 1,
                0,
              ),
              child: FractionallySizedBox(
                widthFactor: 1 / _items.length,
                heightFactor: 1,
                child: DecoratedBox(
                  key: const ValueKey('search-segment-thumb'),
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    color: selectedSurface.withValues(alpha: 1),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.colors.shadow.withValues(alpha: 0.06),
                        offset: Offset(0, tokens.space.xxs),
                        blurRadius: tokens.space.xs + tokens.space.xxs,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: inset),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                  ? selectedText
                                  : tokens.colors.textSecondary,
                              fontWeight: type == selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
