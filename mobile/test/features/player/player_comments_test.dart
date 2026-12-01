import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/application/playback_session_store.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

import 'playback_test_support.dart';

enum _Prefetch { none, empty, loading }

void main() {
  for (final prefetch in _Prefetch.values) {
    testWidgets(
      switch (prefetch) {
        _Prefetch.none =>
          'opening comments loads them for a paused restored song',
        _Prefetch.empty => 'opening comments revalidates a cached empty list',
        _Prefetch.loading =>
          'opening comments refreshes while prefetch is pending',
      },
      (tester) async {
        final cachedEmpty = prefetch == _Prefetch.empty;
        final prefetchLoading = prefetch == _Prefetch.loading;
        await tester.binding.setSurfaceSize(
          cachedEmpty ? const Size(812, 375) : const Size(375, 812),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final track = song('with-comments');
        final persistence = LibraryPersistence();
        addTearDown(persistence.dispose);
        await persistence.write(
          PlaybackSessionStore.documentId,
          session([track], current: 0).toJson(),
        );
        final requests = <bool>[];
        final response = Completer<CommentsDocument>();
        final refreshed = Completer<CommentsDocument>();
        final cachedResponse = Completer<CommentsDocument>();
        final emptyDocument = CommentsDocument(
          trackKey: track.key,
          items: const [],
          total: 0,
          sort: CommentSort.hot,
          fetchedAt: DateTime.utc(2026),
        );
        if (cachedEmpty) cachedResponse.complete(emptyDocument);

        final tokens = cachedEmpty ? noraDarkTokens : noraLightTokens;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              libraryPersistenceProvider.overrideWithValue(persistence),
              playerCommentsLoaderProvider.overrideWithValue((
                song,
                scope,
                sort,
              ) {
                requests.add(scope.forceRefresh);
                expect(song.key, track.key);
                expect(sort, CommentSort.hot);
                return scope.forceRefresh
                    ? (response.isCompleted
                          ? refreshed.future
                          : response.future)
                    : cachedResponse.future;
              }),
            ],
            child: MaterialApp(
              theme: ThemeData(
                brightness: tokens.brightness,
                extensions: [tokens],
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(cachedEmpty ? 1.35 : 1),
                ),
                child: child!,
              ),
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) => TextButton(
                    onPressed: () => showCommentsSheet(
                      context,
                      ref.read(playerProvider).currentTrack!,
                    ),
                    child: const Text('打开评论'),
                  ),
                ),
              ),
            ),
          ),
        );

        final openButton = find.text('打开评论');
        final container = ProviderScope.containerOf(
          tester.element(openButton),
          listen: false,
        );
        final restored = container.read(playerProvider);
        expect(restored.isPlaying, isFalse);
        expect(restored.catalogTrack?.key, track.key);
        final hasPrefetch = prefetch != _Prefetch.none;
        final initialLoad = hasPrefetch
            ? container.read(playerProvider.notifier).loadComments()
            : null;
        if (cachedEmpty) {
          await initialLoad;
          expect(container.read(playerProvider).comments?.items, isEmpty);
        }
        await tester.tap(openButton);
        await tester.pump();
        expect(requests, [if (hasPrefetch) false, true]);
        expect(find.byType(SettingsListSkeleton), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('暂无评论'), findsNothing);

        response.complete(
          CommentsDocument(
            trackKey: track.key,
            items: const [
              CommentItem(id: '1', userName: '听众', text: '好听', time: '刚刚'),
            ],
            total: 1,
            sort: CommentSort.hot,
            fetchedAt: DateTime.utc(2026),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        if (prefetchLoading) {
          cachedResponse.complete(emptyDocument);
          await initialLoad;
          await tester.pump();
        }
        expect(find.text('好听'), findsOneWidget);
        if (prefetch == _Prefetch.none) {
          await tester.tap(find.byTooltip('刷新评论'));
          await tester.pump(const Duration(milliseconds: 16));
          expect(find.text('好听'), findsOneWidget);
          expect(find.byType(SettingsListSkeleton), findsNothing);
          refreshed.complete(emptyDocument);
          await tester.pump(const Duration(milliseconds: 16));
          expect(find.text('暂无评论'), findsOneWidget);
        }
        expect(container.read(playerProvider).isPlaying, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
