import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 日落橙主题：温暖活力的橙色系，充满能量与热情。
///
/// 设计特点：暖橙底色 + 深橙强调 + 充满活力的视觉感受。
class SunsetOrangeTheme implements AppTheme {
  const SunsetOrangeTheme();

  @override
  String get id => 'sunset-orange';

  @override
  String get name => 'Sunset Orange';

  @override
  String get description => '日落暖橙，充满活力与热情的音乐体验';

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
  'id': 'sunset-orange',
  'name': 'Sunset Orange',
  'brightness': 'light',
  'colors': {
    'canvas': '#FFF7ED',
    'canvasElevated': '#FFFFFF',
    'surface': '#FFFFFF',
    'surfaceVariant': '#FFF3E5',
    'surfaceSunken': '#FFEDD5',
    'hairline': '#12000000',
    'hairlineStrong': '#1F000000',
    'textPrimary': '#1F1410',
    'textSecondary': '#78523C',
    'textTertiary': '#A17A5F',
    'textOnAccent': '#FFFFFF',
    'accent': '#F97316',
    'accentPress': '#EA580C',
    'accentSubtle': '#1AF97316',
    'success': '#10B981',
    'successSubtle': '#1A10B981',
    'warning': '#F59E0B',
    'warningSubtle': '#1AF59E0B',
    'danger': '#DC2626',
    'dangerSubtle': '#1ADC2626',
    'scrim': '#73000000',
    'shadow': '#0F000000',
    'currentPlaying': '#F97316',
    'rankFirst': '#FBBF24',
    'rankSecond': '#9CA3AF',
    'rankThird': '#92400E',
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
