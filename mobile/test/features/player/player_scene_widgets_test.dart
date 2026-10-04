import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/features/player/presentation/player_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_cover_stage.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';

const _colors = [Color(0xFF6A3DE8), Color(0xFFE83D8F), Color(0xFF3DB8E8)];

// 只构建一次:每次 pumpWidget 都新建 ThemeData 会触发 AnimatedTheme 过渡,
// 留下与被测组件无关的 ticker。
final _theme = buildThemeData(noraLightTokens);

Widget _host(Widget child, {bool disableAnimations = false}) => MaterialApp(
  theme: _theme,
  home: MediaQuery(
    data: MediaQueryData(
      size: const Size(400, 800),
      disableAnimations: disableAnimations,
    ),
    child: Scaffold(body: child),
  ),
);

NoraPlayerTokens _tokens(Map<String, dynamic> scene) => NoraPlayerTokens.standard
    .copyWith(scene: NoraPlayerSceneTokens.fromPlayerJson(scene));

void main() {
  group('PlayerBackdrop', () {
    for (final mode in PlayerBackgroundMode.values) {
      testWidgets('renders ${mode.name}', (tester) async {
        await tester.pumpWidget(
          _host(
            PlayerBackdrop(
              spec: PlayerBackgroundSpec(
                mode: mode,
                flow: true,
                colors: const [0xFF101820, 0xFF203040],
                backgroundImage: 'missing/bg.png',
              ),
              colors: _colors,
              overlay: const LinearGradient(
                colors: [Color(0x22000000), Color(0x44000000)],
              ),
              blur: 40,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);
        expect(find.byType(PlayerBackdrop), findsOneWidget);
      });
    }

    testWidgets('flowing gradient stops when animations are disabled', (
      tester,
    ) async {
      const spec = PlayerBackgroundSpec(
        mode: PlayerBackgroundMode.coverGradient,
        flow: true,
      );
      Widget backdrop({required bool animate}) => PlayerBackdrop(
        spec: spec,
        colors: _colors,
        overlay: const LinearGradient(
          colors: [Colors.transparent, Colors.transparent],
        ),
        blur: 0,
        animate: animate,
      );

      await tester.pumpWidget(_host(backdrop(animate: true)));
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      await tester.pumpWidget(_host(backdrop(animate: false)));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    });
  });

  group('PlayerCoverStage', () {
    Widget stage(
      NoraPlayerTokens tokens, {
      bool playing = true,
      bool animate = true,
    }) => Center(
      child: PlayerCoverStage(
        tokens: tokens,
        colors: _colors,
        playing: playing,
        animate: animate,
        title: 'Song',
        placeholderColors: _colors.take(2).toList(),
      ),
    );

    for (final shape in PlayerCoverShape.values) {
      testWidgets('renders ${shape.name} cover', (tester) async {
        final tokens = _tokens({
          'cover': {'shape': shape.name, 'halo': 'glow'},
        });
        await tester.pumpWidget(_host(stage(tokens)));
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);
        expect(find.byKey(ValueKey('player-cover-${shape.name}')), findsOneWidget);
        expect(find.byType(CoverImage), findsOneWidget);
        expect(
          tester.widget<CoverImage>(find.byType(CoverImage)).semanticLabel,
          'Song 封面',
        );
      });
    }

    testWidgets('legacy haloEnabled=false hides the halo', (tester) async {
      final tokens = _tokens(const {}).copyWith(haloEnabled: false);
      await tester.pumpWidget(_host(stage(tokens)));
      expect(find.byType(ImageFiltered), findsNothing);
    });

    testWidgets('spinning vinyl pauses with playback and reduced motion', (
      tester,
    ) async {
      final tokens = _tokens(const {'preset': 'vinyl'});

      await tester.pumpWidget(_host(stage(tokens)));
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      await tester.pumpWidget(_host(stage(tokens, playing: false)));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(_host(stage(tokens, animate: false)));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    });
  });
}
