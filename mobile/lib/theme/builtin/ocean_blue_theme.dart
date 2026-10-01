import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 海洋蓝主题：深邃而沉静的蓝色调，适合专注聆听。
///
/// 设计特点：深蓝底色 + 青色强调 + 低对比度营造沉浸氛围。
class OceanBlueTheme implements AppTheme {
  const OceanBlueTheme();

  @override
  String get id => 'ocean-blue';

  @override
  String get name => 'Ocean Blue';

  @override
  String get description => '深邃蓝调，沉浸式聆听体验';

  @override
  AppThemeSource get source => AppThemeSource.builtin;

  @override
  NoraThemeTokens get tokens => _tokens;

  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

final NoraThemeTokens _tokens = NoraThemeTokens.fromJson(_spec);

const Map<String, dynamic> _spec = {
  'schemaVersion': NoraThemeTokens.schemaVersion,
  'id': 'ocean-blue',
  'name': 'Ocean Blue',
  'brightness': 'light',
  'colors': {
    'canvas': '#E8F1F5',
    'canvasElevated': '#FFFFFF',
    'surface': '#FFFFFF',
    'surfaceVariant': '#E0ECF2',
    'surfaceSunken': '#D4E6ED',
    'hairline': '#12000000',
    'hairlineStrong': '#1F000000',
    'textPrimary': '#0F1419',
    'textSecondary': '#536471',
    'textTertiary': '#8B98A5',
    'textOnAccent': '#FFFFFF',
    'accent': '#1D9BF0',
    'accentPress': '#1A8CD8',
    'accentSubtle': '#1A1D9BF0',
    'success': '#00BA7C',
    'successSubtle': '#1A00BA7C',
    'warning': '#FFB020',
    'warningSubtle': '#1AFFB020',
    'danger': '#F4212E',
    'dangerSubtle': '#1AF4212E',
    'scrim': '#73000000',
    'shadow': '#0F000000',
    'currentPlaying': '#1D9BF0',
    'rankFirst': '#FFD700',
    'rankSecond': '#C0C0C0',
    'rankThird': '#CD7F32',
  },
  // §6.5 —— 动效配置
  'motion': {
    'fast': 150,
    'normal': 200,
    'slow': 280,
    'pageTransition': 260,
    'stagger': 30,
    'enter': 'easeOut',
    'exit': 'easeIn',
    'emphasis': 'easeOutCubic',
    'pressScale': 0.98,
    'enterOffset': 4,
  },
  // §6.6 —— 组件配置
  'components': {
    'button': {
      'height': 48,
      'paddingH': 24,
      'iconSize': 20,
      'iconSpacing': 8,
      'borderWidth': 1,
    },
    'chip': {
      'height': 32,
      'paddingH': 12,
      'iconSize': 16,
      'iconSpacing': 6,
    },
    'input': {
      'height': 48,
      'paddingH': 16,
      'iconSize': 20,
      'iconSpacing': 8,
      'borderWidth': 1,
    },
    'list': {
      'dividerHeight': 0.5,
      'coverSize': 56,
      'coverRadius': 10,
      'itemSpacing': 0,
      'indicatorWidth': 3,
    },
    'nav': {
      'iconSize': 24,
      'iconSizeActive': 26,
      'labelSpacing': 4,
      'indicatorHeight': 3,
    },
    'miniPlayer': {
      'coverSize': 48,
      'coverRadius': 10,
      'titleSpacing': 12,
      'controlSpacing': 16,
      'bottomSafeArea': 12,
    },
    'sheet': {
      'handleWidth': 36,
      'handleHeight': 4,
      'handleSpacing': 12,
      'maxHeightRatio': 0.9,
    },
    'dialog': {
      'minWidth': 280,
      'maxWidth': 420,
      'paddingH': 24,
      'paddingV': 24,
      'actionSpacing': 8,
    },
    'cover': {
      'radiusSmall': 10,
      'radiusMedium': 14,
      'radiusLarge': 20,
      'playingBorderWidth': 2,
      'shadowBlur': 12,
      'shadowOffset': 4,
      'placeholderStyle': 'gradient',
    },
    'player': {
      'backgroundBlurIntensity': 70,
      'haloEnabled': true,
      'haloOpacity': 0.35,
      'haloBlur': 80,
      'haloScale': 1.2,
      'overlayOpacity': 0.75,
      'topBarHeight': 40,
      'playButtonSize': 70,
      'controlButtonSize': 46,
      'smallButtonSize': 38,
      'coverSize': 262,
      'progressBarHeight': 4,
      'topBarPaddingLeft': 22,
      'topBarPaddingTop': 10,
      'topBarPaddingRight': 22,
      'topBarPaddingBottom': 20,
      'contentPaddingH': 28,
      'contentPaddingV': 22,
      'controlsSpacing': 40,
      'darkBackgroundBase': 0xFF06090E,
      'lightBackgroundBase': 0xFFF7F6F3,
      'progressBarBackground': 0x1F1A2230,
      'coverShadowBlur': 26,
      'coverShadowOffsetX': 0,
      'coverShadowOffsetY': 10,
      'coverShadowOpacity': 0.45,
      'lyricsBackgroundBlur': 70,
      'lyricsDarkOverlayStart': 0xBD06090E,
      'lyricsDarkOverlayEnd': 0xEB06090E,
      'lyricsLightOverlayStart': 0x8CF7F6F3,
      'lyricsLightOverlayEnd': 0xDBF7F6F3,
      'lyricsTopBarHeight': 40,
      'lyricsTopButtonSize': 38,
      'lyricsTopButtonMargin': 12,
      'lyricsTopButtonIconSize': 20,
      'lyricsTitleFontSize': 14,
      'lyricsFontSizeSmall': 12,
      'lyricsFontSizeMedium': 15,
      'lyricsFontSizeLarge': 19,
    },
  },
  // §6.7 —— 玻璃态配置
  'glass': {
    'lightBlur': 10,
    'mediumBlur': 20,
    'heavyBlur': 30,
    'lightOpacityDark': 0.65,
    'lightOpacityLight': 0.7,
    'mediumOpacityDark': 0.75,
    'mediumOpacityLight': 0.85,
    'heavyOpacityDark': 0.8,
    'heavyOpacityLight': 0.9,
    'borderOpacityDark': 0.1,
    'borderOpacityLight': 0.5,
    'borderWidth': 0.5,
    'shadowBlur': 24,
    'shadowOffsetX': 0,
    'shadowOffsetY': 8,
    'shadowOpacityDark': 0.3,
    'shadowOpacityLight': 0.08,
    'pressScale': 0.96,
  },
};
