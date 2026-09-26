import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/designsystem/ambient_blobs.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/routing/route_pages.dart';

class PlaylistDetailPage extends ConsumerWidget {
  const PlaylistDetailPage({super.key, required this.playlistId});
  final String playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    CatalogFeedQuery? query;
    try {
      query = playlistQuery(playlistId);
    } on FormatException {
      // Local playlist IDs belong to the library, not a platform.
    }
    final selected = query;
    final ext = NoraThemeExtension.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: ext.backgroundGradient,
          ),
        ),
        child: Stack(
          children: [
            const AmbientBlobs(),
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
        'NoraMusic 歌单\n$playlistId',
        call,
      );
    } catch (_) {
      call.cancel();
    }
  }
}
