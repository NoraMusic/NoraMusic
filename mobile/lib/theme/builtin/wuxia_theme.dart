import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 武侠主题:暗金山水意境。
///
/// 设计签名:「深色背景 + 暖金色强调 + 侠客意境背景图」。
class WuxiaTheme implements AppTheme {
  const WuxiaTheme();

  @override
  String get id => 'wuxia-dark';

  @override
  String get name => '武侠意境';

  @override
  String get description => '侠客山河,暗金意境';

  @override
  AppThemeSource get source => AppThemeSource.builtin;

  @override
  NoraThemeTokens get tokens => wuxiaTokens;

  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

/// 武侠主题 token。
final NoraThemeTokens wuxiaTokens = NoraThemeTokens.fromJson(_wuxiaSpec);

/// 武侠主题规格:深色底 + 暖金色调 + 意境背景。
const Map<String, dynamic> _wuxiaSpec = {
  'schemaVersion': NoraThemeTokens.schemaVersion,
  'id': 'wuxia-dark',
  'name': '武侠意境',
  'brightness': 'dark',

  // 背景图设置
  'backgroundImage': 'assets/images/theme_bg_wuxia.jpg',
  'backgroundImageOpacity': 0.25,
  'backgroundImageBlur': 8.0,

  // 深色底色体系 - 偏暖色调
  'colors': {
    'canvas': '#0A0805',
    'canvasElevated': '#1A140D',
    'surface': '#241C12',
    'surfaceVariant': '#2A2016',
    'surfaceSunken': '#0D0A07',

    'hairline': '#1AFFFFFF',
    'hairlineStrong': '#33FFFFFF',

    // 文字 - 暖白色调
    'textPrimary': '#F5F2E8',
    'textSecondary': '#D9D3C5',
    'textTertiary': '#AFA89A',
    'textOnAccent': '#FFFFFF',

    // 强调色 - 暖金色
    'accent': '#D4A650',
    'accentPress': '#B88D3E',
    'accentSubtle': '#1AD4A650',

    // 状态色 - 偏暖
    'success': '#7CAE63',
    'successSubtle': '#1A7CAE63',
    'warning': '#E0A028',
    'warningSubtle': '#1AE0A028',
    'danger': '#D86A5E',
    'dangerSubtle': '#1AD86A5E',
    'favorite': '#D86A5E',

    'scrim': '#BF000000',
    'shadow': '#4D000000',

    'currentPlaying': '#D4A650',
    'rankFirst': '#E0A32E',
    'rankSecond': '#9AA3AF',
    'rankThird': '#C08457',
  },

  // 排版 - 使用标准配置
  'typo': {
    'display': {
      'fontSize': 28,
      'fontWeight': 700,
      'letterSpacing': -0.5,
      'height': 1.2,
    },
    'title': {
      'fontSize': 22,
      'fontWeight': 700,
      'letterSpacing': -0.4,
      'height': 1.3,
    },
    'heading': {
      'fontSize': 18,
      'fontWeight': 600,
      'letterSpacing': -0.3,
      'height': 1.4,
    },
    'bodyStrong': {
      'fontSize': 15,
      'fontWeight': 600,
      'letterSpacing': 0,
      'height': 1.5,
    },
    'body': {
      'fontSize': 15,
      'fontWeight': 400,
      'letterSpacing': 0,
      'height': 1.5,
    },
    'caption': {
      'fontSize': 13,
      'fontWeight': 400,
      'letterSpacing': 0,
      'height': 1.4,
    },
    'label': {
      'fontSize': 12,
      'fontWeight': 500,
      'letterSpacing': 0.2,
      'height': 1.3,
    },
  },

  'space': {
    'xxs': 4,
    'xs': 8,
    'sm': 12,
    'md': 16,
    'lg': 20,
    'xl': 24,
    'xxl': 32,
  },

  'shape': {
    'xs': 6,
    'sm': 10,
    'md': 14,
    'lg': 20,
    'xl': 28,
  },

  'heights': {
    'touchTarget': 48,
    'iconSm': 16,
    'iconMd': 20,
    'iconLg': 24,
    'appBarCompact': 56,
  },

  'motion': {
    'standard': 300,
    'emphasized': 500,
    'quick': 200,
  },

  // 玻璃效果 - 增强模糊营造意境
  'glass': {
    'lightBlur': 12.0,
    'mediumBlur': 24.0,
    'heavyBlur': 36.0,
    'lightOpacityDark': 0.7,
    'lightOpacityLight': 0.75,
    'mediumOpacityDark': 0.8,
    'mediumOpacityLight': 0.85,
    'heavyOpacityDark': 0.85,
    'heavyOpacityLight': 0.9,
    'borderOpacityDark': 0.15,
    'borderOpacityLight': 0.5,
    'borderWidth': 0.5,
    'shadowBlur': 28.0,
    'shadowOffsetX': 0.0,
    'shadowOffsetY': 10.0,
    'shadowOpacityDark': 0.4,
    'shadowOpacityLight': 0.1,
    'pressScale': 0.96,
  },

  // 组件配置
  'components': {
    'button': {
      'height': 48,
      'tonalHeight': 44,
      'ghostHeight': 44,
      'paddingH': 20,
      'iconGap': 8,
      'iconSize': 20,
      'borderWidth': 0,
    },
    'card': {
      'radius': 20,
      'padding': 20,
      'useFrostedByDefault': true,
    },
  },

  // 播放器配置 - 武侠意境
  'player': {
    'vinylEnabled': true,
    'vinylSize': 290.0,
    'tonearmEnabled': true,
    'haloEnabled': true,
    'haloOpacity': 0.35,
    'breathEnabled': true,
    'coverBorderRadius': 36.0,
    'coverShadowBlur': 90.0,
    'coverShadowOpacity': 0.6,
    'backgroundBlurIntensity': 80.0,
    'backgroundOverlayOpacity': 0.5,
    'darkBackgroundBase': 0xFF06090E,
  },
};
