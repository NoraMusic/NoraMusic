import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 内置深色主题:**Nora Dark**。
///
/// 设计签名:「暗底多层次 + 高对比度文字 + 明亮强调色」。
///
/// 与浅色主题保持相同的排版、间距、圆角、动效,只反转颜色层次。
class NoraDarkTheme implements AppTheme {
  const NoraDarkTheme();

  @override
  String get id => 'nora-dark';

  @override
  String get name => 'Nora Dark';

  @override
  String get description => '暗底多层次表面与高对比度文字的深色主题';

  @override
  AppThemeSource get source => AppThemeSource.builtin;

  @override
  NoraThemeTokens get tokens => noraDarkTokens;

  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

/// 内置深色主题的 token。
final NoraThemeTokens noraDarkTokens = NoraThemeTokens.fromJson(_darkSpec);

/// `Nora Dark` 的完整规格。颜色反转,其余配置复用浅色主题。
const Map<String, dynamic> _darkSpec = {
  'schemaVersion': NoraThemeTokens.schemaVersion,
  'id': 'nora-dark',
  'name': 'Nora Dark',
  'brightness': 'dark',

  // 深色底色体系 —— 5 层表面,从深到浅
  'colors': {
    'canvas': '#030507', // 最深底色
    'canvasElevated': '#0F131C', // 悬浮层(导航栏、迷你播放器)
    'surface': '#161D2B', // 卡片底
    'surfaceVariant': '#1A2230', // 表面变体
    'surfaceSunken': '#05070C', // 内陷区(搜索框底、chip 底)
    // 分隔线 —— 深色下用亮色线
    'hairline': '#1FFFFFFF', // 12% 白色
    'hairlineStrong': '#33FFFFFF', // 20% 白色
    // 文字反转 —— 白底变黑字,黑字变白字
    'textPrimary': '#F7F6F3', // 主文字(浅色主题的 canvas)
    'textSecondary': '#D4D6DB', // 副文字(显著提高对比度)
    'textTertiary': '#A8ABB3', // 三级文字(显著提高对比度)
    'textOnAccent': '#FFFFFF', // 强调色上的文字
    // 强调色保持 —— 蓝色在深色下依然清晰
    'accent': '#2F6BFF',
    'accentPress': '#2455D6',
    'accentSubtle': '#1A2F6BFF',

    // 状态色 —— 在深色下稍微提亮
    'success': '#2AB66A',
    'successSubtle': '#1A2AB66A',
    'warning': '#E09028',
    'warningSubtle': '#1AE09028',
    'danger': '#E55555',
    'dangerSubtle': '#1AE55555',
    'favorite': '#E55555',

    // 遮罩与阴影
    'scrim': '#BF000000', // 深色下遮罩更不透明
    'shadow': '#3F000000', // 深色下阴影更明显
    // 功能色
    'currentPlaying': '#2F6BFF',
    'rankFirst': '#E0A32E',
    'rankSecond': '#9AA3AF',
    'rankThird': '#C08457',
  },

  // 排版、间距、形状、高度完全复用浅色主题
  'typo': _lightSpecTypo,
  'space': _lightSpecSpace,
  'shape': _lightSpecShape,
  'heights': _lightSpecHeights,
  'motion': _lightSpecMotion,
  'components': _lightSpecComponents,
  'glass': _lightSpecGlass,
};

// 从浅色主题规格中提取配置,避免重复声明
const Map<String, dynamic> _lightSpecTypo = {
  'display': {
    'fontSize': 28,
    'fontWeight': 700,
    'letterSpacing': -0.5,
    'height': 1.2,
  },
  'title': {
    'fontSize': 22,
    'fontWeight': 700,
    'letterSpacing': -0.2,
    'height': 1.25,
  },
  'heading': {'fontSize': 17, 'fontWeight': 600, 'height': 1.3},
  'body': {'fontSize': 15, 'fontWeight': 500, 'height': 1.4},
  'bodyStrong': {'fontSize': 15, 'fontWeight': 600, 'height': 1.4},
  'caption': {'fontSize': 13, 'fontWeight': 400, 'height': 1.4},
  'label': {
    'fontSize': 11,
    'fontWeight': 500,
    'letterSpacing': 0.3,
    'height': 1.2,
  },
  'numeric': {'fontSize': 13, 'fontWeight': 600, 'height': 1.2},
};

const Map<String, dynamic> _lightSpecSpace = {
  'xs': 4,
  'sm': 8,
  'md': 12,
  'lg': 16,
  'xl': 20,
  'xxl': 24,
  'huge': 32,
  'pageH': 20,
};

const Map<String, dynamic> _lightSpecShape = {
  'xs': 6,
  'sm': 10,
  'md': 14,
  'lg': 20,
  'pill': 999,
};

const Map<String, dynamic> _lightSpecHeights = {
  'navBar': 56,
  'miniPlayer': 60,
  'rowCompact': 56,
  'rowComfortable': 68,
  'appBarCompact': 44,
  'touchTarget': 48,
  'coverLarge': 0.62,
  'iconSm': 16,
  'iconMd': 20,
  'iconLg': 24,
};

const Map<String, dynamic> _lightSpecMotion = {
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
};

const Map<String, dynamic> _lightSpecComponents = {
  'button': {
    'height': 48,
    'paddingH': 24,
    'iconSize': 20,
    'iconSpacing': 8,
    'borderWidth': 1,
  },
  'chip': {'height': 32, 'paddingH': 12, 'iconSize': 16, 'iconSpacing': 6},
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
    'overlayOpacity': 0.55,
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
    'lightBackgroundBase': 0xFFF7F7F5,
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
};

const Map<String, dynamic> _lightSpecGlass = {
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
};
