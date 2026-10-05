import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/player/presentation/player_lyrics_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

import '../../support/catalog_test_doubles.dart';

final class _LyricsPlayer extends PlayerNotifier {
  _LyricsPlayer(this.track, this.document, this.trackDuration);

  final Track track;
  final LyricsDocument document;
  final Duration trackDuration;
  double? soughtFraction;

  @override
  PlayerState build() => PlayerState(
    catalogTrack: track,
    lyrics: document,
    playbackPosition: const Duration(milliseconds: 1432),
    playbackDuration: trackDuration,
  );

  @override
  void seekTo(double fraction) => soughtFraction = fraction;
}

void main() {
  testWidgets('clicking a lyric line seeks the player timeline', (
    tester,
  ) async {
    final trackDuration = const Duration(seconds: 30);
    final track = Track(
      key: fakeTrack().key,
      title: '歌词跳转测试',
      artists: const [ArtistRef(name: '测试作者')],
      duration: trackDuration,
      sourceLabel: 'kw',
      createdAt: testNow,
      updatedAt: testNow,
    );
    final document = LyricsDocument(
      trackKey: track.key,
      lines: [
        LyricLine(start: Duration.zero, text: '第一句'),
        LyricLine(start: const Duration(milliseconds: 1432), text: '第二句'),
      ],
      fetchedAt: testNow,
    );
    final container = ProviderContainer(
      overrides: [
        playerProvider.overrideWith(
          () => _LyricsPlayer(track, document, trackDuration),
        ),
        catalogArtworkProvider.overrideWith((ref, request) => null),
        catalogTrackCoverProvider.overrideWith((ref, track) async => null),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const PlayerLyricsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final secondLine = find.text('第二句');
    expect(tester.widget<Text>(secondLine).style?.color, Colors.white);
    await tester.ensureVisible(secondLine);
    await tester.tap(secondLine);
    await tester.pump();

    final player = container.read(playerProvider.notifier) as _LyricsPlayer;
    expect(player.soughtFraction, closeTo(1.432 / 30, 0.000001));
  });
}
