import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/features/player/application/cover_palette.dart';
import 'package:noramusic/features/player/presentation/centered_lyrics.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';

Uint8List _pixels(List<(Color, int)> runs) {
  final bytes = <int>[];
  for (final (color, count) in runs) {
    for (var i = 0; i < count; i++) {
      bytes.addAll([
        (color.r * 255).round(),
        (color.g * 255).round(),
        (color.b * 255).round(),
        (color.a * 255).round(),
      ]);
    }
  }
  return Uint8List.fromList(bytes);
}

void main() {
  group('scene parsing', () {
    test('missing scene keys keep the legacy player', () {
      final tokens = NoraPlayerTokens.fromJson(const {'coverSize': 240});
      expect(tokens.scene, NoraPlayerSceneTokens.standard);
      expect(tokens.scene.background.mode, PlayerBackgroundMode.coverBlur);
      expect(tokens.scene.cover.shape, PlayerCoverShape.rounded);
      expect(tokens.scene.cover.halo, PlayerHaloStyle.sweep);
    });

    test('preset is the base and explicit fields win', () {
      final scene = NoraPlayerSceneTokens.fromPlayerJson(const {
        'preset': 'vinyl',
        'cover': {'spin': false},
        'lyrics': {'align': 'left'},
      });
      expect(scene.preset, PlayerPreset.vinyl);
      expect(scene.cover.shape, PlayerCoverShape.vinyl);
      expect(scene.cover.spin, isFalse);
      expect(scene.background.mode, PlayerBackgroundMode.coverGradient);
      expect(scene.lyrics.align, PlayerLyricsAlign.left);
    });

    test(
      'unknown enums, bad types and out-of-range values fall back or clamp',
      () {
        final scene = NoraPlayerSceneTokens.fromPlayerJson(const {
          'preset': 'neon',
          'background': {
            'mode': 'video',
            'flowDuration': 10,
            'colors': ['#112233', '#80FFFFFF', 'red', 12],
            'imageBlur': 999,
          },
          'cover': {'shape': 3, 'spinDuration': 1},
          'lyrics': {'activeScale': -4, 'fadeEdge': 2, 'inactiveOpacity': 'x'},
        });
        expect(scene.preset, PlayerPreset.standard);
        expect(scene.background.mode, PlayerBackgroundMode.coverBlur);
        expect(scene.background.flowDuration, 4000);
        expect(scene.background.colors, [0xFF112233, 0x80FFFFFF, 12]);
        expect(scene.background.imageBlur, 60);
        expect(scene.cover.shape, PlayerCoverShape.rounded);
        expect(scene.cover.spinDuration, greaterThanOrEqualTo(4000));
        expect(scene.lyrics.activeScale, 0);
        expect(scene.lyrics.fadeEdge, 0.4);
        expect(
          scene.lyrics.inactiveOpacity,
          const PlayerLyricsSpec().inactiveOpacity,
        );
      },
    );

    test('scene survives a player toJson round trip', () {
      final scene = NoraPlayerSceneTokens.fromPlayerJson(const {
        'preset': 'aurora',
        'background': {
          'colors': ['#FF0000'],
        },
      });
      final tokens = NoraPlayerTokens.standard.copyWith(scene: scene);
      final restored = NoraPlayerTokens.fromJson(tokens.toJson());
      expect(restored.scene, scene);
    });

    test('opacityAt reuses the last entry for far lines', () {
      const spec = PlayerLyricsSpec(inactiveOpacity: [0.5, 0.3]);
      expect(spec.opacityAt(0), 1);
      expect(spec.opacityAt(1), 0.5);
      expect(spec.opacityAt(2), 0.3);
      expect(spec.opacityAt(9), 0.3);
    });

    test(
      'immersive preset switches the page layout, standard stays legacy',
      () {
        expect(
          NoraPlayerSceneTokens.forPreset(PlayerPreset.immersive).layout,
          PlayerPageLayout.immersive,
        );
        expect(
          NoraPlayerSceneTokens.standard.layout,
          PlayerPageLayout.standard,
        );
        expect(
          NoraPlayerSceneTokens.standard.foreground,
          PlayerForeground.auto,
        );
        expect(NoraPlayerSceneTokens.standard.lyricsBackground, isNull);
      },
    );

    test('cover focus preset fades a clear cover into the backdrop', () {
      final scene = NoraPlayerSceneTokens.forPreset(PlayerPreset.coverFocus);
      expect(scene.preset, PlayerPreset.coverFocus);
      expect(scene.background.mode, PlayerBackgroundMode.coverFocus);
      expect(scene.layout, PlayerPageLayout.immersive);
      expect(scene.lyricsBackground?.mode, PlayerBackgroundMode.coverBlur);
    });

    test('cover only preset uses a clear cover on both pages', () {
      final scene = NoraPlayerSceneTokens.forPreset(PlayerPreset.coverOnly);
      expect(scene.preset, PlayerPreset.coverOnly);
      expect(scene.background.mode, PlayerBackgroundMode.coverOnly);
      expect(scene.lyricsBackground?.mode, PlayerBackgroundMode.coverOnly);
      expect(scene.layout, PlayerPageLayout.immersive);
    });

    test('layout, foreground and lyricsBackground parse with fallbacks', () {
      final scene = NoraPlayerSceneTokens.fromPlayerJson(const {
        'preset': 'immersive',
        'layout': 'standard',
        'foreground': 'light',
        'background': {'mode': 'coverBlur'},
        'lyricsBackground': {
          'mode': 'image',
          'backgroundImage': 'assets/bg.jpg',
        },
      });
      // 显式 layout 覆盖预设展开。
      expect(scene.layout, PlayerPageLayout.standard);
      expect(scene.foreground, PlayerForeground.light);
      expect(scene.lyricsBackground?.mode, PlayerBackgroundMode.image);
      expect(scene.lyricsBackground?.backgroundImage, 'assets/bg.jpg');

      final bad = NoraPlayerSceneTokens.fromPlayerJson(const {
        'layout': 'weird',
        'foreground': 3,
      });
      expect(bad.layout, PlayerPageLayout.standard);
      expect(bad.foreground, PlayerForeground.auto);
      expect(bad.lyricsBackground, isNull);
    });

    test('lyricsBackground survives a toJson round trip', () {
      final scene = NoraPlayerSceneTokens.fromPlayerJson(const {
        'foreground': 'dark',
        'lyricsBackground': {'mode': 'solid', 'colors': '#101820'},
      });
      final tokens = NoraPlayerTokens.standard.copyWith(scene: scene);
      final restored = NoraPlayerTokens.fromJson(tokens.toJson());
      expect(restored.scene, scene);
      expect(restored.scene.lyricsBackground?.mode, PlayerBackgroundMode.solid);
    });
  });

  group('paletteFromPixels', () {
    test('transparent or empty input yields null', () {
      expect(paletteFromPixels(Uint8List(0)), isNull);
      expect(
        paletteFromPixels(_pixels([(const Color(0x00FF0000), 20)])),
        isNull,
      );
    });

    test(
      'dominant saturated color becomes primary, distinct colors follow',
      () {
        final palette = paletteFromPixels(
          _pixels([
            (const Color(0xFFD02040), 900),
            (const Color(0xFF2050D0), 500),
            (const Color(0xFF20B060), 300),
          ]),
        )!;
        expect(palette.primary, const Color(0xFFD02040));
        expect(
          {palette.secondary, palette.tertiary},
          {const Color(0xFF2050D0), const Color(0xFF20B060)},
        );
      },
    );

    test('single color derives the other two by lightness', () {
      final palette = paletteFromPixels(
        _pixels([(const Color(0xFF3060C0), 400)]),
      )!;
      expect(palette.primary, const Color(0xFF3060C0));
      expect(palette.secondary, isNot(palette.primary));
      expect(palette.tertiary, isNot(palette.secondary));
    });
  });

  group('CoverPaletteService', () {
    const a = AssetImage('a.png');
    const b = AssetImage('b.png');
    const palette = CoverPalette(
      primary: Color(0xFF000001),
      secondary: Color(0xFF000002),
      tertiary: Color(0xFF000003),
    );

    test('caches successful results and retries failures', () async {
      var calls = 0;
      var fail = true;
      final service = CoverPaletteService(
        extractor: (_) async {
          calls++;
          if (fail) throw StateError('decode');
          return palette;
        },
      );
      expect(await service.paletteFor(a), isNull);
      await Future<void>.delayed(Duration.zero);
      fail = false;
      expect(await service.paletteFor(a), palette);
      expect(await service.paletteFor(a), palette);
      expect(calls, 2);
    });

    test('evicts least recently used entries over capacity', () async {
      var calls = 0;
      final service = CoverPaletteService(
        capacity: 1,
        extractor: (_) async {
          calls++;
          return palette;
        },
      );
      await service.paletteFor(a);
      await service.paletteFor(b);
      await service.paletteFor(a);
      expect(calls, 3);
    });
  });

  group('matchTranslations', () {
    LyricLine line(int ms, String text) => LyricLine(
      start: Duration(milliseconds: ms),
      text: text,
    );

    test('pairs lines within 500ms and skips blanks or far ones', () {
      final result = matchTranslations(
        [line(0, 'a'), line(3000, 'b'), line(6000, 'c'), line(9000, 'd')],
        [line(200, 'A'), line(3400, 'B'), line(6900, 'C'), line(9000, ' ')],
      );
      expect(result, ['A', 'B', null, null]);
    });

    test('no translations gives all null', () {
      expect(matchTranslations([line(0, 'a')], const []), [null]);
    });
  });
}
