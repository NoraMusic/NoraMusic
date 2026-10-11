import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 唯一的内置主题:**Nora Light**。
///
/// 设计签名:「纸感底色 + 无边界内容 + 单点强调」。
///
/// 实现上刻意**不直接写 token 字面量**,而是先声明一份 JSON 规格,
/// 再经 [NoraThemeTokens.fromJson] 构造 —— 与第三方主题包完全同一条路径。
/// 这样「内置主题能表达的,主题包都能表达」是结构上的事实,而不是承诺;
/// 反过来说,任何只在代码里做得到、主题包做不到的外观修饰都不该存在。
class NoraLightTheme implements AppTheme {
  /// 无状态,可 const 构造。
  const NoraLightTheme();

  /// 稳定主题 id。
  @override
  String get id => 'nora-light';

  /// 展示名。
  @override
  String get name => 'Nora Light';

  /// 一句话描述。
  @override
  String get description => '清新纸感浅色主题,温和渐变底色,蓝色强调';

  /// 内置来源,不可卸载。
  @override
  AppThemeSource get source => AppThemeSource.builtin;

  /// 全局复用的浅色主题 token。
  @override
  NoraThemeTokens get tokens => noraLightTokens;

  /// 由 token 构建 `ThemeData`。
  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

/// 内置主题的 token。构造一次,全局复用。
///
/// 组件测试与设计系统预览直接用它,避免每次都搭一个 `MaterialApp`。
final NoraThemeTokens noraLightTokens = NoraThemeTokens.fromJson(_spec);

/// `Nora Light` 的完整规格(§6)。**格式与 `.noratheme` 主题包完全一致** ——
/// 把这段 JSON 原样写进一个 `.noratheme` 文件,就是一个合法的第三方主题包。
///
/// 也正因如此,`ThemeBundleCodec.parse` 对这段内容只会做与内置主题
/// 相同的处理,不存在「内置走特殊通道」的可能。
const Map<String, dynamic> _spec = {
  'schemaVersion': NoraThemeTokens.schemaVersion,
  'id': 'nora-light',
  'name': 'Nora Light',
  'brightness': 'light',
  // §6.2 —— 清新纸感底色 + 活力蓝色强调。
  'colors': {
    'canvas': '#F8F9FB',
    'canvasElevated': '#FFFFFF',
    'surface': '#FFFFFF',
    'surfaceVariant': '#F1F5F9',
    'surfaceSunken': '#E2E8F0',
    'hairline': '#0F000000',
    'hairlineStrong': '#1A000000',
    'textPrimary': '#0F172A',
    'textSecondary': '#475569',
    'textTertiary': '#94A3B8',
    'textOnAccent': '#FFFFFF',
    'accent': '#3B82F6', // 更明亮的蓝色
    'accentPress': '#2563EB',
    'accentSubtle': '#1A3B82F6',
    'success': '#10B981',
    'successSubtle': '#1A10B981',
    'warning': '#F59E0B',
    'warningSubtle': '#1AF59E0B',
    'danger': '#EF4444',
    'dangerSubtle': '#1AEF4444',
    'favorite': '#F43F5E',
    'scrim': '#80000000',
    'shadow': '#14000000',
    'currentPlaying': '#3B82F6',
    'rankFirst': '#FBBF24',
    'rankSecond': '#94A3B8',
    'rankThird': '#FB923C',
  },
  // §6.3 —— 系统字体;层级只由字号 / 字重 / 字距建立。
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
  },
  // §6.4 —— 4 的倍数;页面水平内边距固定 20。
  'space': {
    'xs': 4,
    'sm': 8,
    'md': 12,
    'lg': 16,
    'xl': 20,
    'xxl': 24,
    'huge': 32,
    'pageH': 20,
  },
  'shape': {'xs': 6, 'sm': 10, 'md': 14, 'lg': 20, 'pill': 999},
  'heights': {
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
      'height': 50,
      'paddingH': 26,
      'iconSize': 21,
      'iconSpacing': 9,
      'borderWidth': 1,
    },
    'chip': {
      'height': 34,
      'paddingH': 14,
      'iconSize': 17,
      'iconSpacing': 7,
    },
    'input': {
      'height': 50,
      'paddingH': 18,
      'iconSize': 21,
      'iconSpacing': 9,
      'borderWidth': 1,
    },
    'list': {
      'dividerHeight': 0.5,
      'coverSize': 60,
      'coverRadius': 12,
      'itemSpacing': 2,
      'indicatorWidth': 3,
    },
    'nav': {
      'iconSize': 25,
      'iconSizeActive': 27,
      'labelSpacing': 5,
      'indicatorHeight': 3,
    },
    'miniPlayer': {
      'coverSize': 52,
      'coverRadius': 12,
      'titleSpacing': 14,
      'controlSpacing': 17,
      'bottomSafeArea': 12,
    },
    'sheet': {
      'handleWidth': 38,
      'handleHeight': 4.5,
      'handleSpacing': 13,
      'maxHeightRatio': 0.91,
    },
    'dialog': {
      'minWidth': 290,
      'maxWidth': 430,
      'paddingH': 25,
      'paddingV': 25,
      'actionSpacing': 9,
    },
    'cover': {
      'radiusSmall': 12,
      'radiusMedium': 16,
      'radiusLarge': 22,
      'playingBorderWidth': 2.5,
      'shadowBlur': 16,
      'shadowOffset': 5,
      'placeholderStyle': 'gradient',
    },
    'player': {
      // 背景与光晕
      'backgroundBlurIntensity': 75,
      'haloEnabled': true,
      'haloOpacity': 0.4,
      'haloBlur': 90,
      'haloScale': 1.25,
      'overlayOpacity': 0.78,
      // 布局尺寸
      'topBarHeight': 42,
      'playButtonSize': 74,
      'controlButtonSize': 48,
      'smallButtonSize': 40,
      'coverSize': 272,
      'progressBarHeight': 4.5,
      // 间距
      'topBarPaddingLeft': 24,
      'topBarPaddingTop': 11,
      'topBarPaddingRight': 24,
      'topBarPaddingBottom': 21,
      'contentPaddingH': 30,
      'contentPaddingV': 24,
      'controlsSpacing': 44,
      // 颜色
      'darkBackgroundBase': 0xFF0F0F23,
      'lightBackgroundBase': 0xFFF8F9FB,
      'progressBarBackground': 0x1FE2E8F0,
      // 阴影
      'coverShadowBlur': 28,
      'coverShadowOffsetX': 0,
      'coverShadowOffsetY': 11,
      'coverShadowOpacity': 0.3,
      // 歌词页面
      'lyricsBackgroundBlur': 75,
      'lyricsDarkOverlayStart': 0xBD0F0F23,
      'lyricsDarkOverlayEnd': 0xEB0F0F23,
      'lyricsLightOverlayStart': 0x8AF8F9FB,
      'lyricsLightOverlayEnd': 0xD9F8F9FB,
      'lyricsTopBarHeight': 42,
      'lyricsTopButtonSize': 40,
      'lyricsTopButtonMargin': 13,
      'lyricsTopButtonIconSize': 21,
      'lyricsTitleFontSize': 14.5,
      'lyricsFontSizeSmall': 13,
      'lyricsFontSizeMedium': 16,
      'lyricsFontSizeLarge': 20,
    },
  },
  // §6.7 —— 玻璃态配置
  'glass': {
    'lightBlur': 12,
    'mediumBlur': 22,
    'heavyBlur': 35,
    'lightOpacityDark': 0.68,
    'lightOpacityLight': 0.72,
    'mediumOpacityDark': 0.77,
    'mediumOpacityLight': 0.86,
    'heavyOpacityDark': 0.82,
    'heavyOpacityLight': 0.91,
    'borderOpacityDark': 0.12,
    'borderOpacityLight': 0.55,
    'borderWidth': 0.6,
    'shadowBlur': 26,
    'shadowOffsetX': 0,
    'shadowOffsetY': 9,
    'shadowOpacityDark': 0.35,
    'shadowOpacityLight': 0.1,
    'pressScale': 0.96,
  },
};
