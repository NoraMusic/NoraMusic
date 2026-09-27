import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/routing/route_pages.dart';

class PlaylistDetailPage extends ConsumerStatefulWidget {
  const PlaylistDetailPage({super.key, required this.playlistId});
  final String playlistId;

  @override
  ConsumerState<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage> {
  final _scrollController = ScrollController();
  bool _checkScheduled = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_scheduleLoadMore);
  }

  @override
  void didUpdateWidget(covariant PlaylistDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlistId != widget.playlistId &&
        _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _scheduleLoadMore() {
    if (_checkScheduled) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      if (!mounted || !_scrollController.hasClients) return;
      if (_scrollController.position.extentAfter > 320) return;
      CatalogFeedQuery query;
      try {
        query = playlistQuery(widget.playlistId);
      } on FormatException {
        return;
      }
      ref.read(catalogFeedProvider(query).notifier).loadMore();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    CatalogFeedQuery? query;
    try {
      query = playlistQuery(widget.playlistId);
    } on FormatException {
      // Local playlist IDs belong to the library, not a platform.
    }
    final selected = query;
    if (selected != null) {
      ref.watch(catalogFeedProvider(selected));
      _scheduleLoadMore();
    }
    final ext = NoraThemeExtension.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: NoraPageBackdrop(
        child: Stack(
          children: [
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: ext.surface,
                        borderRadius: NoraRadii.large,
                        border: Border.all(color: ext.border),
                        boxShadow: NoraColors.cardShadow,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: '返回',
                            icon: Icon(
                              Icons.arrow_back_ios_new,
                              size: 18,
                              color: ext.textPrimary,
                            ),
                            onPressed: () => routeBack(context, '/discover'),
                          ),
                          Expanded(
                            child: Text(
                              '歌单',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: ext.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: '分享',
                            icon: Icon(
                              Icons.share,
                              size: 18,
                              color: ext.textPrimary,
                            ),
                            onPressed: () => _share(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () async {
                        if (selected != null) {
                          await ref
                              .read(catalogFeedProvider(selected).notifier)
                              .refresh();
                        }
                      },
                      child: ListView(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
                        children: [
                          if (selected == null)
                            const EmptyState(
                              title: '歌单不可用',
                              description: '请从音乐库打开本地歌单',
                            )
                          else
                            CatalogFeedBody(query: selected),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _share(BuildContext context) async {
    final call = ServiceCall();
    try {
      await const SystemRepository().shareText(
        'NoraMusic 歌单\n${widget.playlistId}',
        call,
      );
    } catch (_) {
      call.cancel();
    }
  }
}
