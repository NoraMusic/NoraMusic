import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 内置深色主题:**Nora Dark**。
///
/// 设计签名:「暗底多层次 + 高对比度文字 + 明亮强调色」。
///
/// 与浅色主题保持相同的排版、间距、圆角、动效,只反转颜色层次。
class NoraDarkTheme implements AppTheme {
  /// 无状态,可 const 构造。
  const NoraDarkTheme();

  /// 稳定主题 id。
  @override
  String get id => 'nora-dark';

  /// 展示名。
  @override
  String get name => 'Nora Dark';

  /// 一句话描述。
  @override
  String get description => 'Apple 曜石深色液态玻璃主题，纯粹暗色层次与绯红强调';

  /// 内置来源,不可卸载。
  @override
  AppThemeSource get source => AppThemeSource.builtin;

  /// 全局复用的深色主题 token。
  @override
  NoraThemeTokens get tokens => noraDarkTokens;

  /// 由 token 构建 `ThemeData`。
  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

/// 内置深色主题的 token。
final NoraThemeTokens noraDarkTokens = NoraThemeTokens.fromJson(_darkSpec);

/// `Nora Dark` 的完整规格。沉浸式深色音乐播放器主题。
const Map<String, dynamic> _darkSpec = {
  'schemaVersion': NoraThemeTokens.schemaVersion,
  'id': 'nora-dark',
  'name': 'Nora Dark',
  'brightness': 'dark',

  // Apple 曜石深色液态玻璃体系 —— OLED 友好的纯粹中性暗色
  'colors': {
    'canvas': '#090B10',
    'canvasElevated': '#161922',
    'surface': '#1B1E28',
    'surfaceVariant': '#242836',
    'surfaceSunken': '#12151E',
    'hairline': '#1AFFFFFF',
    'hairlineStrong': '#2EFFFFFF',
    'textPrimary': '#F5F7FA',
    'textSecondary': '#A2AAB9',
    'textTertiary': '#70788A',
    'textOnAccent': '#FFFFFF',
    'accent': '#FF375F',
    'accentPress': '#E0284E',
    'accentSubtle': '#22FF375F',
    'success': '#22C55E',
    'successSubtle': '#1A22C55E',
    'warning': '#F59E0B',
    'warningSubtle': '#1AF59E0B',
    'danger': '#FF453A',
    'dangerSubtle': '#1AFF453A',
    'favorite': '#FF375F',
    'scrim': '#B8000000',
    'shadow': '#66000000',
    'currentPlaying': '#FF375F',
    'rankFirst': '#FBBF24',
    'rankSecond': '#94A3B8',
    'rankThird': '#FB923C',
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

/// 与浅色主题一致的 Apple 排版规格。
const Map<String, dynamic> _lightSpecTypo = {
  'display': {
    'fontSize': 32,
    'fontWeight': 800,
    'letterSpacing': -0.7,
    'height': 1.15,
  },
  'title': {
    'fontSize': 22,
    'fontWeight': 700,
    'letterSpacing': -0.4,
    'height': 1.22,
  },
  'heading': {
    'fontSize': 18,
    'fontWeight': 700,
    'letterSpacing': -0.25,
    'height': 1.28,
  },
  'body': {'fontSize': 15, 'fontWeight': 500, 'height': 1.4},
  'bodyStrong': {'fontSize': 15, 'fontWeight': 600, 'height': 1.4},
  'caption': {'fontSize': 13, 'fontWeight': 400, 'height': 1.38},
  'label': {
    'fontSize': 11,
    'fontWeight': 600,
    'letterSpacing': 0.1,
    'height': 1.2,
  },
  'numeric': {'fontSize': 13, 'fontWeight': 600, 'height': 1.2},
};

/// 与浅色主题一致的间距规格。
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

/// 与浅色主题一致的圆角规格。
const Map<String, dynamic> _lightSpecShape = {
  'xs': 8,
  'sm': 12,
  'md': 18,
  'lg': 24,
  'pill': 999,
};

/// 与浅色主题一致的关键高度规格。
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

/// 与浅色主题一致的动效规格。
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

/// 深色主题下加大的组件形态规格。
const Map<String, dynamic> _lightSpecComponents = {
  'button': {
    'height': 52, // 增加按钮高度,更易触控
    'paddingH': 28,
    'iconSize': 22,
    'iconSpacing': 10,
    'borderWidth': 1,
  },
  'chip': {'height': 34, 'paddingH': 14, 'iconSize': 18, 'iconSpacing': 7},
  'input': {
    'height': 52,
    'paddingH': 18,
    'iconSize': 22,
    'iconSpacing': 10,
    'borderWidth': 1,
  },
  'list': {
    'dividerHeight': 0.5,
    'coverSize': 60, // 增大封面尺寸
    'coverRadius': 12, // 更圆润的封面
    'itemSpacing': 2, // 增加列表项间距
    'indicatorWidth': 3,
  },
  'nav': {
    'iconSize': 26,
    'iconSizeActive': 28,
    'labelSpacing': 6,
    'indicatorHeight': 3,
  },
  'miniPlayer': {
    'coverSize': 54, // 增大迷你播放器封面
    'coverRadius': 12,
    'titleSpacing': 14,
    'controlSpacing': 18,
    'bottomSafeArea': 12,
  },
  'sheet': {
    'handleWidth': 40,
    'handleHeight': 5,
    'handleSpacing': 14,
    'maxHeightRatio': 0.92,
  },
  'dialog': {
    'minWidth': 300,
    'maxWidth': 440,
    'paddingH': 26,
    'paddingV': 26,
    'actionSpacing': 10,
  },
  'cover': {
    'radiusSmall': 12,
    'radiusMedium': 16,
    'radiusLarge': 24, // 更圆润的大封面
    'playingBorderWidth': 2.5, // 加粗播放中边框
    'shadowBlur': 20, // 增强阴影
    'shadowOffset': 6,
    'placeholderStyle': 'gradient',
  },
  'player': {
    'backgroundBlurIntensity': 80, // 增强背景模糊
    'haloEnabled': true,
    'haloOpacity': 0.45, // 增强光晕效果
    'haloBlur': 100,
    'haloScale': 1.3,
    'overlayOpacity': 0.65, // 增强遮罩
    'topBarHeight': 44,
    'playButtonSize': 76, // 增大播放按钮
    'controlButtonSize': 50,
    'smallButtonSize': 42,
    'coverSize': 280, // 增大封面尺寸
    'progressBarHeight': 5, // 加粗进度条
    'topBarPaddingLeft': 24,
    'topBarPaddingTop': 12,
    'topBarPaddingRight': 24,
    'topBarPaddingBottom': 22,
    'contentPaddingH': 32,
    'contentPaddingV': 26,
    'controlsSpacing': 48,
    'darkBackgroundBase': 0xFF0F0F23, // 使用新的深邃底色
    'lightBackgroundBase': 0xFFF7F8FA,
    'progressBarBackground': 0x2A1E1B4B, // 更明显的进度条背景
    'coverShadowBlur': 32, // 更强的封面阴影
    'coverShadowOffsetX': 0,
    'coverShadowOffsetY': 12,
    'coverShadowOpacity': 0.6,
    'lyricsBackgroundBlur': 80,
    'lyricsDarkOverlayStart': 0xCC0F0F23, // 使用新底色
    'lyricsDarkOverlayEnd': 0xF00F0F23,
    'lyricsLightOverlayStart': 0x8CF7F6F3,
    'lyricsLightOverlayEnd': 0xDBF7F6F3,
    'lyricsTopBarHeight': 44,
    'lyricsTopButtonSize': 42,
    'lyricsTopButtonMargin': 14,
    'lyricsTopButtonIconSize': 22,
    'lyricsTitleFontSize': 15,
    'lyricsFontSizeSmall': 13,
    'lyricsFontSizeMedium': 16,
    'lyricsFontSizeLarge': 21, // 增大歌词字号
  },
};

/// 深色主题下的曜石液态玻璃规格（对齐 Apple iOS 26/27 清透光学折射）。
const Map<String, dynamic> _lightSpecGlass = {
  'lightBlur': 14,
  'mediumBlur': 20,
  'heavyBlur': 28,
  'lightOpacityDark': 0.34,
  'lightOpacityLight': 0.42,
  'mediumOpacityDark': 0.44,
  'mediumOpacityLight': 0.50,
  'heavyOpacityDark': 0.58,
  'heavyOpacityLight': 0.66,
  'borderOpacityDark': 0.22,
  'borderOpacityLight': 0.78,
  'borderWidth': 0.75,
  'shadowBlur': 24,
  'shadowOffsetX': 0,
  'shadowOffsetY': 6,
  'shadowOpacityDark': 0.38,
  'shadowOpacityLight': 0.10,
  'pressScale': 0.96,
  'refractionIndex': 1.18,
  'refractionWidth': 16.0,
  'dispersion': 1.15,
  'saturation': 1.38,
};
