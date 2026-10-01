import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

void main() {
  const custom = NoraPlayerTokens(
    haloDuration: 9000,
    coverSize: 300,
    lyricsFontSizeLarge: 24,
    lyricsDarkOverlayStart: 0x80000000,
  );
  final base = NoraThemeTokens.lightFallback.copyWith(player: custom);

  group('NoraThemeTokens player 字段', () {
    test('copyWith 不传 player 时保留原值', () {
      final next = base.copyWith(id: 'other');
      expect(next.player.haloDuration, 9000);
      expect(next.player.coverSize, 300);
    });

    test('withColors 保留 player', () {
      final next = base.withColors(base.colors);
      expect(next.player.haloDuration, 9000);
      expect(next.player.lyricsFontSizeLarge, 24);
    });

    test('fromJson 缺少 player 时回退到 fallback.player', () {
      final parsed = NoraThemeTokens.fromJson(const {
        'schemaVersion': 2,
        'id': 'x',
      }, fallback: base);
      expect(parsed.player.haloDuration, 9000);
    });

    test('fromJson 部分覆盖 player,其余字段取 fallback', () {
      final parsed = NoraThemeTokens.fromJson(const {
        'schemaVersion': 2,
        'player': {'haloBlur': 60, 'breathEnabled': false},
      }, fallback: base);
      expect(parsed.player.haloBlur, 60);
      expect(parsed.player.breathEnabled, isFalse);
      expect(parsed.player.haloDuration, 9000);
      expect(parsed.player.coverSize, 300);
    });

    test('player 字段类型不符时回退而不是抛异常', () {
      final parsed = NoraPlayerTokens.fromJson(const {
        'haloDuration': 'fast',
        'coverSize': 280,
        'haloEnabled': 1,
      });
      expect(parsed.haloDuration, NoraPlayerTokens.standard.haloDuration);
      expect(parsed.coverSize, 280);
      expect(parsed.haloEnabled, isTrue);
    });
  });

  group('NoraPlayerTokens.lerp', () {
    const a = NoraPlayerTokens.standard;

    test('端点值等于两端', () {
      final start = NoraPlayerTokens.lerp(a, custom, 0);
      final end = NoraPlayerTokens.lerp(a, custom, 1);
      expect(start.coverSize, a.coverSize);
      expect(end.coverSize, 300);
      expect(end.lyricsFontSizeLarge, 24);
      expect(end.lyricsDarkOverlayStart, 0x80000000);
      expect(end.haloDuration, 9000);
    });

    test('toJson/fromJson 往返不丢字段', () {
      final roundTrip = NoraPlayerTokens.fromJson(custom.toJson());
      expect(roundTrip.toJson(), custom.toJson());
    });
  });
}
