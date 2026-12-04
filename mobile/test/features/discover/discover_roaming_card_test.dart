import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/discover/application/discover_roaming.dart';
import 'package:noramusic/features/discover/presentation/discover_roaming_card.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

void main() {
  testWidgets(
    'renders roaming track info and switches tracks cleanly across themes and scales',
    (tester) async {
      final tracks = [
        _track('t1', '晴天', '周杰伦'),
        _track('t2', '七里香', '周杰伦'),
      ];
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final (size, dark, textScale) in [
        (const Size(375, 812), false, 1.0),
        (const Size(320, 720), false, 2.0),
        (const Size(375, 812), true, 1.4),
      ]) {
        await tester.binding.setSurfaceSize(size);
        final tokens = dark ? noraDarkTokens : noraLightTokens;
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey((size, dark, textScale)),
            overrides: [
              discoverRoamingProvider('kw').overrideWith(
                () => _FakeRoamingNotifier(tracks),
              ),
              playlistPlaybackLoaderProvider.overrideWithValue(
                (_, _) async => tracks,
              ),
            ],
            child: MaterialApp(
              theme: ThemeData(
                brightness: tokens.brightness,
                extensions: [tokens],
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                  disableAnimations: dark,
                ),
                child: child!,
              ),
              home: const Scaffold(
                body: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: DiscoverRoamingCard(source: 'kw'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('私人漫游'), findsOneWidget);
        expect(find.text('晴天'), findsOneWidget);
        expect(find.text('周杰伦'), findsOneWidget);
        expect(find.byTooltip('开启漫游 晴天'), findsOneWidget);

        await tester.tap(find.byTooltip('换一首'));
        await tester.pumpAndSettle();
        expect(find.text('七里香'), findsOneWidget);

        // 右滑返回上一首，左滑切回下一首。
        await tester.drag(
          find.byType(DiscoverRoamingCard),
          const Offset(80, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('晴天'), findsOneWidget);

        await tester.drag(
          find.byType(DiscoverRoamingCard),
          const Offset(-80, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('七里香'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _FakeRoamingNotifier extends DiscoverRoamingNotifier {
  _FakeRoamingNotifier(this._initial) : super('kw');

  final List<Track> _initial;

  @override
  DiscoverRoamingState build() => DiscoverRoamingState(tracks: _initial);

  @override
  Future<void> refillInBackground() async {}
}

Track _track(String id, String title, String artist) => Track(
  key: SongKey(sourceCode: SourceCode('kw'), remoteSongId: id),
  title: title,
  artists: [ArtistRef(name: artist)],
  sourceLabel: '酷我',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);
