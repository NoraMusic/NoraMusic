import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

import '../../support/catalog_test_doubles.dart';

class _Player extends PlayerNotifier {
  @override
  PlayerState build() => PlayerState(catalogTrack: fakeTrack());
}

void main() {
  testWidgets('player action bar fits narrow phone widths', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(
      overrides: [
        playerProvider.overrideWith(_Player.new),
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
          home: const PlayerPage(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    // The compact action bar keeps favorite as an icon. Comments and effects
    // are available from the overflow sheet and are not part of this layout.
    for (final icon in [Icons.favorite_border_rounded, Icons.more_vert]) {
      final rect = tester.getRect(find.byIcon(icon));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
    }
  });
}
