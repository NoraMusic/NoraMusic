import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/application/playback_session_store.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/player/presentation/vinyl_record.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';

import 'playback_test_support.dart';

enum _Entry { direct, tap, swipe }

void main() {
  for (final entry in _Entry.values) {
    testWidgets('loads restored QQ lyrics when opened by ${entry.name}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = switch (entry) {
        _Entry.direct => const Size(375, 812),
        _Entry.tap => const Size(390, 844),
        _Entry.swipe => const Size(430, 932),
      };
      addTearDown(tester.view.reset);
      final track = song('001ExampleMid', source: SourceCode('tx'));
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      await persistence.write('audio-cache-settings', {'enabled': false});
      await persistence.write(
        PlaybackSessionStore.documentId,
        session([track], current: 0).toJson(),
      );

      final theme = entry == _Entry.direct
          ? const NoraDarkTheme()
          : const NoraLightTheme();
      final response = Completer<LyricsDocument>();
      var requests = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryPersistenceProvider.overrideWithValue(persistence),
            audioFileCacheProvider.overrideWithValue(FakeLyricsCache()),
            catalogArtworkProvider.overrideWith((ref, request) => null),
            activeThemeProvider.overrideWithValue(theme),
            appearanceEffectiveThemeProvider.overrideWithValue(theme),
            playerLyricsLoaderProvider.overrideWithValue((song, scope) {
              requests++;
              expect(song.key, track.key);
              expect(scope.forceRefresh, isTrue);
              return response.future;
            }),
          ],
          child: MaterialApp(
            theme: theme.build().copyWith(platform: TargetPlatform.iOS),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: TextScaler.linear(entry == _Entry.direct ? 1.4 : 1),
              ),
              child: child!,
            ),
            home: PlayerPage(initiallyShowsLyrics: entry == _Entry.direct),
          ),
        ),
      );
      final pager = find.byType(PageView);
      switch (entry) {
        case _Entry.direct:
          break;
        case _Entry.tap:
          expect(requests, 0);
          await tester.tap(find.byType(VinylRecord).hitTestable());
        case _Entry.swipe:
          expect(requests, 0);
          await tester.drag(pager, const Offset(-600, 0));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(requests, 1);
      expect(
        find.descendant(of: pager, matching: find.byType(NoraSkeletonLine)),
        findsOneWidget,
      );

      const line = '首次打开就能看到这行歌词';
      response.complete(
        LyricsDocument(
          trackKey: track.key,
          lines: [LyricLine(start: Duration.zero, text: line)],
          fetchedAt: DateTime.utc(2026),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: pager, matching: find.text(line)),
        findsOneWidget,
      );
      expect(find.text('重试').hitTestable(), findsNothing);

      final controller = tester.widget<PageView>(pager).controller!;
      controller.jumpToPage(0);
      await tester.pumpAndSettle();
      controller.jumpToPage(1);
      await tester.pumpAndSettle();
      expect(requests, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
