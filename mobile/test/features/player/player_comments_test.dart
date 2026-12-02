import 'dart:async';

import 'package:flutter/cupertino.dart';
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
        final size = cachedEmpty ? const Size(812, 375) : const Size(375, 812);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        tester.view.padding = const FakeViewPadding(bottom: 21);
        tester.view.viewPadding = const FakeViewPadding(bottom: 21);
        addTearDown(tester.view.reset);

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
                platform: TargetPlatform.iOS,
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
            items: [
              CommentItem(
                id: '1',
                userName: '听众',
                text: '好听',
                time: '${DateTime.now().year}-10-28T01:27:44.000',
                likes: 29091,
                replies: const [
                  CommentReply(
                    id: '1',
                    userName: '路人',
                    text: '同感',
                    time: '2021-10-27T01:27:44.000',
                  ),
                  CommentReply(
                    id: '2',
                    userName: '听友',
                    text: '喜欢原版',
                    time: '0',
                    likes: 10000,
                  ),
                ],
              ),
            ],
            total: 711,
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
        expect(find.byType(EditableText), findsNothing);
        expect(
          tester.getRect(find.byType(CustomScrollView)).bottom,
          lessThanOrEqualTo(size.height - 21),
        );
        if (prefetch == _Prefetch.none) {
          expect(find.text('711'), findsOneWidget);
          expect(find.text('10-28'), findsOneWidget);
          expect(find.text('2.9万'), findsOneWidget);
          await tester.tap(find.text('查看回复（2）'));
          await tester.pump();
          final replyDate = find.text('2021-10-27');
          final collapse = find.text('收起回复（2）');
          expect(replyDate, findsOneWidget);
          expect(
            tester.getTopLeft(collapse).dy,
            greaterThan(tester.getBottomLeft(replyDate).dy),
          );
          expect(find.text('0'), findsNothing);
          expect(find.text('1.0万'), findsOneWidget);
          final likes = find.byIcon(CupertinoIcons.hand_thumbsup);
          expect(likes, findsNWidgets(2));
          expect(
            find.ancestor(of: likes, matching: find.byType(CupertinoButton)),
            findsNothing,
          );
          await tester.tap(collapse);
          await tester.pumpAndSettle();
          expect(replyDate, findsNothing);

          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, 320),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          await tester.pump(const Duration(milliseconds: 250));
          expect(requests, [true, true]);
          expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
          expect(find.text('好听'), findsOneWidget);
          expect(find.byType(SettingsListSkeleton), findsNothing);
          refreshed.complete(emptyDocument);
          await tester.pumpAndSettle();
          expect(find.text('暂无评论'), findsOneWidget);
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, 320),
          );
          await tester.pumpAndSettle();
          expect(requests, [true, true, true]);
        }
        expect(tester.takeException(), isNull);
        expect(container.read(playerProvider).isPlaying, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
