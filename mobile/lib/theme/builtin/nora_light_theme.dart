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
  String get description => 'Apple 简洁浅色液态玻璃主题，通透折射质感，绯红强调';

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
  // §6.2 —— Apple 简洁浅色液态玻璃色板 + Apple Music 绯红强调。
  'colors': {
    'canvas': '#F7F5F2',
    'canvasElevated': '#FFFFFF',
    'surface': '#FFFFFF',
    'surfaceVariant': '#F2EFEA',
    'surfaceSunken': '#EAE6DF',
    'hairline': '#120D0F14',
    'hairlineStrong': '#200D0F14',
    'textPrimary': '#0D0F14',
    'textSecondary': '#535C6E',
    'textTertiary': '#848D9E',
    'textOnAccent': '#FFFFFF',
    'accent': '#E5485B',
    'accentPress': '#CC384B',
    'accentSubtle': '#1CE5485B',
    'success': '#16A34A',
    'successSubtle': '#1A16A34A',
    'warning': '#F59E0B',
    'warningSubtle': '#1AF59E0B',
    'danger': '#EF4444',
    'dangerSubtle': '#1AEF4444',
    'favorite': '#E5485B',
    'scrim': '#6B0D0F14',
    'shadow': '#140F172A',
    'currentPlaying': '#E5485B',
    'rankFirst': '#F59E0B',
    'rankSecond': '#94A3B8',
    'rankThird': '#CD7F32',
  },
  // §6.3 —— Apple 风格排版层级:紧致负字距大标题 + 清晰正副层级。
  'typo': {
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
  'shape': {'xs': 8, 'sm': 12, 'md': 18, 'lg': 24, 'pill': 999},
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
      'lightBackgroundBase': 0xFFC3CBD9,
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
  // §6.7 —— Apple iOS 26/27 液态玻璃配置：清透低模糊折射 + 鲜活透色 + 细腻色散
  'glass': {
    'lightBlur': 14,
    'mediumBlur': 20,
    'heavyBlur': 28,
    'lightOpacityDark': 0.34,
    'lightOpacityLight': 0.42,
    'mediumOpacityDark': 0.44,
    'mediumOpacityLight': 0.50,
    'heavyOpacityDark': 0.58,
    'heavyOpacityLight': 0.66,
    'borderOpacityDark': 0.20,
    'borderOpacityLight': 0.78,
    'borderWidth': 0.75,
    'shadowBlur': 24,
    'shadowOffsetX': 0,
    'shadowOffsetY': 6,
    'shadowOpacityDark': 0.34,
    'shadowOpacityLight': 0.10,
    'pressScale': 0.96,
    'refractionIndex': 1.18,
    'refractionWidth': 16.0,
    'dispersion': 1.15,
    'saturation': 1.88,
  },
};
