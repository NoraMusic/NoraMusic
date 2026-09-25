import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/playlist_card.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/search/presentation/search_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';

const _kSearchPageSize = 6;

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final source = ref.watch(searchSourceProvider);
    final pageState = ref.watch(searchPageStateProvider);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: ext.backgroundGradient,
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
            children: [
              _SearchBar(
                controller: _controller,
                focusNode: _focusNode,
                source: source,
                onSourceTap: () => _showSourcePicker(context),
                onChanged: _onInput,
                onSubmitted: _search,
                onClear: _clearInput,
              ),
              ...switch (pageState) {
                SearchPageState.initial => _defaultPane(),
                SearchPageState.suggest => _suggestPane(),
                SearchPageState.result => _resultPane(),
              },
            ],
          ),
        ),
      ),
    );
  }

  void _onInput(String value) {
    final q = value.trim();
    setState(() {});
    if (q.isEmpty) {
      ref.read(searchPageStateProvider.notifier).set(SearchPageState.initial);
      ref.read(searchQueryProvider.notifier).set('');
    } else {
      ref.read(searchPageStateProvider.notifier).set(SearchPageState.suggest);
      ref.read(searchQueryProvider.notifier).set(q);
    }
  }

  void _search(String raw) {
    final q = raw.trim();
    if (q.isEmpty) return;
    final kw = q.split(' - ').first.split('(').first;
    _controller.text = kw;
    _controller.selection = TextSelection.collapsed(offset: kw.length);
    addSearchHistory(ref, kw);
    _focusNode.unfocus();
    ref.read(searchPageStateProvider.notifier).set(SearchPageState.result);
    ref.read(searchQueryProvider.notifier).set(kw);
    ref.read(searchPageProvider.notifier).set(1);
    ref.read(searchSegmentProvider.notifier).set('song');
  }

  void _clearInput() {
    _controller.clear();
    ref.read(searchPageStateProvider.notifier).set(SearchPageState.initial);
    ref.read(searchQueryProvider.notifier).set('');
  }

  Future<void> _clearHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空搜索历史'),
        content: Text(
          '将删除全部 ${ref.read(searchHistoryProvider).length} 条搜索记录，该操作不可恢复。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok == true) {
      clearSearchHistory(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('搜索历史已清空')),
        );
      }
    }
  }

  List<Widget> _defaultPane() {
    final history = ref.watch(searchHistoryProvider);
    final ext = NoraThemeExtension.of(context);
    return [
      const SizedBox(height: 18),
      const SectionTitle('热门搜索'),
      const SizedBox(height: 12),
      Wrap(
        spacing: 9,
        runSpacing: 9,
        children: [
          for (final (word, hot) in MockDiscoverData.hotWords)
            _HotTag(word: word, hot: hot, onTap: () => _search(word)),
        ],
      ),
      const SizedBox(height: 14),
      SectionTitle(
        '搜索历史',
        trailing: GestureDetector(
          onTap: _clearHistory,
          child: Text(
            '清空',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: ext.textSecondary,
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      if (history.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Text(
            '暂无搜索历史',
            style: TextStyle(fontSize: 12, color: ext.textSecondary),
          ),
        )
      else
        for (final h in history) _HistoryRow(h, onTap: () => _search(h)),
    ];
  }

  List<Widget> _suggestPane() {
    final query = ref.watch(searchQueryProvider);
    final suggestions = MockDiscoverData.suggestions(query);
    return [
      const SizedBox(height: 8),
      _SuggestRow(
        label: '搜索 "$query"',
        onTap: () => _search(query),
      ),
      for (final s in suggestions)
        _SuggestRow(
          label: s,
          onTap: () => _search(s.split(' - ').first),
        ),
    ];
  }

  List<Widget> _resultPane() {
    final q = _controller.text.trim();
    final segment = ref.watch(searchSegmentProvider);
    final source = ref.watch(searchSourceProvider);
    final page = ref.watch(searchPageProvider);
    final out = <Widget>[
      const SizedBox(height: 8),
      _SegmentControl(
        index: const ['song', 'pl', 'artist'].indexOf(segment),
        onChanged: (i) {
          ref.read(searchSegmentProvider.notifier).set(
                ['song', 'pl', 'artist'][i],
              );
          ref.read(searchPageProvider.notifier).set(1);
        },
      ),
      const SizedBox(height: 6),
    ];

    if (segment == 'song') {
      final list = MockDiscoverData.searchTracks(q, source: source);
      final show = list.take(page * _kSearchPageSize).toList();
      if (show.isEmpty) {
        out.add(_EmptyResult(
          title: '未找到「$q」相关单曲',
          subtitle: '试试切换搜索框内的音源',
        ));
      } else {
        for (final track in show) {
          out.add(
            TrackRow(
              title: track.title,
              artist: track.artist,
              source: track.source,
              gradientColors: track.coverGradient,
              onTap: () => _playTrack(track),
            ),
          );
        }
      }
      if (list.length > show.length) {
        out.add(const SizedBox(height: 16));
        out.add(
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () =>
                  ref.read(searchPageProvider.notifier).increment(),
              child: const Text('加载更多'),
            ),
          ),
        );
      }
    } else if (segment == 'pl') {
      final pls = MockDiscoverData.searchPlaylists(q, source: source);
      if (pls.isEmpty) {
        out.add(_EmptyResult(
          title: '未找到「$q」相关歌单',
          subtitle: '试试切换搜索框内的音源',
        ));
      } else {
        out.add(const SizedBox(height: 10));
        out.add(
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.78,
            children: [
              for (final pl in pls)
                PlaylistCard(
                  title: pl.title,
                  playCount: pl.playCount,
                  source: pl.source,
                  gradient: pl.coverGradient,
                  onTap: () => context.push('/playlist/${pl.id}'),
                ),
            ],
          ),
        );
      }
    } else {
      final artists = MockDiscoverData.searchArtists(q, source: source);
      if (artists.isEmpty) {
        out.add(_EmptyResult(title: '未找到相关歌手'));
      } else {
        for (final artist in artists) {
          out.add(_ArtistResultRow(artist: artist));
        }
      }
    }
    return out;
  }

  void _playTrack(MockTrack track) {
    ref.read(playerProvider.notifier).playTrack(track);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('正在播放: ${track.title}')),
    );
  }

  void _showSourcePicker(BuildContext context) {
    final current = ref.read(searchSourceProvider);
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '选择音源',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: NoraThemeExtension.of(context).textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              for (final s in MockDiscoverData.sourceCodes)
                ListTile(
                  leading: SourceChip(value: s.$1, onTap: () {}),
                  title: Text(s.$2),
                  trailing: current == s.$1
                      ? Icon(
                          Icons.check,
                          color: NoraThemeExtension.of(context).accent,
                        )
                      : null,
                  onTap: () {
                    ref.read(searchSourceProvider.notifier).set(s.$1);
                    Navigator.of(context).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.focusNode,
    required this.source,
    required this.onSourceTap,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String source;
  final VoidCallback onSourceTap;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final hasText = controller.text.isNotEmpty;
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.full,
              border: Border.all(color: ext.accent),
              boxShadow: [
                BoxShadow(
                  color: ext.accent.withValues(alpha: 0.14),
                  blurRadius: 0,
                  spreadRadius: 3,
                ),
              ],
            ),
            child: Row(
              children: [
                SourceChip(value: source, onTap: onSourceTap),
                const SizedBox(width: 9),
                Icon(Icons.search, size: 16, color: ext.textSecondary),
                const SizedBox(width: 9),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    autofocus: true,
                    style: TextStyle(fontSize: 14, color: ext.textPrimary),
                    cursorColor: ext.accent,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration.collapsed(
                      hintText: '搜索歌曲、歌手、歌单…',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        color: ext.textSecondary,
                      ),
                    ),
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                  ),
                ),
                if (hasText) ...[
                  const SizedBox(width: 9),
                  GestureDetector(
                    onTap: onClear,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: ext.surfaceVariant,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.close,
                        size: 11,
                        color: ext.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: () => routeBack(context, '/discover'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Text(
              '取消',
              style: TextStyle(fontSize: 14, color: ext.textSecondary),
            ),
          ),
        ),
      ],
    );
  }
}

class _HotTag extends StatelessWidget {
  const _HotTag({
    required this.word,
    required this.hot,
    required this.onTap,
  });

  final String word;
  final bool hot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: NoraRadii.full,
          border: Border.all(color: ext.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hot) ...[
              Container(
                width: 15,
                height: 15,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [ext.accent, ext.accentSecondary],
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                alignment: Alignment.center,
                child: const Text(
                  '热',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            Text(
              word,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: ext.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow(this.history, {required this.onTap});

  final String history;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
        child: Row(
          children: [
            Icon(Icons.history, size: 15, color: ext.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                history,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: ext.textPrimary),
              ),
            ),
            Consumer(
              builder: (context, ref, _) => GestureDetector(
                onTap: () {
                  removeSearchHistory(ref, history);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('已删除该条记录')),
                  );
                },
                child: Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.close,
                    size: 13,
                    color: ext.textSecondary,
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

class _SuggestRow extends StatelessWidget {
  const _SuggestRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
        child: Row(
          children: [
            Icon(Icons.search, size: 15, color: ext.textSecondary),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14.5, color: ext.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentControl extends StatelessWidget {
  const _SegmentControl({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    const labels = ['单曲', '歌单', '歌手'];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.full,
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    gradient: i == index
                        ? LinearGradient(
                            colors: [ext.accent, ext.accentSecondary],
                          )
                        : null,
                    borderRadius: NoraRadii.full,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: i == index ? Colors.white : ext.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ArtistResultRow extends ConsumerWidget {
  const _ArtistResultRow({required this.artist});

  final MockArtist artist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final firstTrack = MockDiscoverData.tracksByArtist(artist.name).firstOrNull;
    return GestureDetector(
      onTap: () => context.push('/artist/${Uri.encodeComponent(artist.id)}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: firstTrack?.coverGradient ??
                      [ext.accent, ext.accentSecondary],
                ),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                artist.firstChar,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    artist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ext.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '歌手 · 近似匹配',
                    style: TextStyle(fontSize: 12, color: ext.textSecondary),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 17,
              color: ext.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyResult extends StatelessWidget {
  const _EmptyResult({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 44),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: ext.textSecondary),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: ext.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
