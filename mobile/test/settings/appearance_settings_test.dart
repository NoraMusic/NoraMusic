import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/theme/tokens/player_scene_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

void main() {
  test('appearance settings default to following the theme', () {
    const settings = AppearanceSettings();
    expect(settings.fontMode, AppearanceFontMode.theme);
    expect(settings.playbackMode, AppearancePlaybackMode.theme);
    expect(settings.backgroundMode, AppearanceBackgroundMode.theme);
  });

  test('appearance settings round trip custom selections', () {
    const settings = AppearanceSettings(
      fontMode: AppearanceFontMode.custom,
      font: AppearanceFontSelection(
        source: AppearanceFontSource.local,
        id: 'local_hash',
        name: '霞鹜文楷',
        family: 'NoraLocal_hash',
        path: '/tmp/font.ttf',
        sha256: 'hash',
      ),
      localFonts: const [
        AppearanceFontSelection(
          source: AppearanceFontSource.local,
          id: 'local_hash',
          name: '霞鹜文楷',
          family: 'NoraLocal_hash',
          path: '/tmp/font.ttf',
          sha256: 'hash',
        ),
      ],
      playbackMode: AppearancePlaybackMode.vinyl,
      backgroundMode: AppearanceBackgroundMode.custom,
      backgroundPath: '/tmp/background.webp',
    );
    final restored = AppearanceSettings.fromJson(settings.toJson());
    expect(restored.font?.family, 'NoraLocal_hash');
    expect(restored.localFonts, hasLength(1));
    expect(restored.localFonts.single.id, 'local_hash');
    expect(restored.playbackMode, AppearancePlaybackMode.vinyl);
    expect(restored.backgroundPath, '/tmp/background.webp');

    final coverFocus = AppearanceSettings.fromJson(const {
      'playbackMode': 'coverFocus',
    });
    expect(coverFocus.playbackMode, AppearancePlaybackMode.coverFocus);

    final coverOnly = AppearanceSettings.fromJson(const {
      'playbackMode': 'coverOnly',
    });
    expect(coverOnly.playbackMode, AppearancePlaybackMode.coverOnly);
  });

  test('player override uses the existing vinyl preset', () {
    final tokens = applyAppearanceOverrides(
      NoraThemeTokens.lightFallback,
      const AppearanceSettings(playbackMode: AppearancePlaybackMode.vinyl),
    );
    expect(tokens.player.scene.preset, PlayerPreset.vinyl);
    expect(tokens.player.scene.cover.shape, PlayerCoverShape.vinyl);
  });

  test('player override uses the cover focus preset', () {
    final tokens = applyAppearanceOverrides(
      NoraThemeTokens.lightFallback,
      const AppearanceSettings(playbackMode: AppearancePlaybackMode.coverFocus),
    );
    expect(tokens.player.scene.preset, PlayerPreset.coverFocus);
    expect(
      tokens.player.scene.background.mode,
      PlayerBackgroundMode.coverFocus,
    );
    expect(tokens.player.scene.layout, PlayerPageLayout.immersive);
  });

  test('player override uses the clear cover preset', () {
    final tokens = applyAppearanceOverrides(
      NoraThemeTokens.lightFallback,
      const AppearanceSettings(playbackMode: AppearancePlaybackMode.coverOnly),
    );
    expect(tokens.player.scene.preset, PlayerPreset.coverOnly);
    expect(tokens.player.scene.background.mode, PlayerBackgroundMode.coverOnly);
    expect(
      tokens.player.scene.lyricsBackground?.mode,
      PlayerBackgroundMode.coverOnly,
    );
  });

  test('clear cover falls back to the theme scene without artwork', () {
    final resolved = resolveAppearancePlayerScene(
      appearanceScene: NoraPlayerSceneTokens.forPreset(PlayerPreset.coverOnly),
      themeScene: NoraPlayerSceneTokens.forPreset(PlayerPreset.vinyl),
      hasArtwork: false,
    );
    expect(resolved.preset, PlayerPreset.vinyl);
  });

  test('personalized background becomes a clear player background spec', () {
    final spec = appearancePersonalizedBackground(
      NoraThemeTokens.lightFallback.copyWith(
        backgroundImage: 'file:///tmp/background.webp',
        backgroundImageBlur: 4,
      ),
    );
    expect(spec?.mode, PlayerBackgroundMode.image);
    expect(spec?.backgroundImage, 'file:///tmp/background.webp');
    expect(spec?.imageBlur, 4);
  });
}
