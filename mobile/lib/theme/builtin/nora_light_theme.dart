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
  const NoraLightTheme();

  @override
  String get id => 'nora-light';

  @override
  String get name => 'Nora Light';

  @override
  String get description => '温和纸感底、无边界内容与单点强调的默认浅色主题';

  @override
  AppThemeSource get source => AppThemeSource.builtin;

  @override
  NoraThemeTokens get tokens => noraLightTokens;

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
  // §6.2 —— 纸感底色 + 单点强调。
  'colors': {
    'canvas': '#F7F8FA',
    'canvasElevated': '#FFFFFF',
    'surface': '#FFFFFF',
    'surfaceVariant': '#F7F6F3',
    'surfaceSunken': '#F2F0EC',
    'hairline': '#12000000',
    'hairlineStrong': '#1F000000',
    'textPrimary': '#15171A',
    'textSecondary': '#666A70',
    'textTertiary': '#92969C',
    'textOnAccent': '#FFFFFF',
    'accent': '#2F6BFF',
    'accentPress': '#2455D6',
    'accentSubtle': '#1A2F6BFF',
    'success': '#1F9D5B',
    'successSubtle': '#1A1F9D5B',
    'warning': '#C77A16',
    'warningSubtle': '#1AC77A16',
    'danger': '#D64545',
    'dangerSubtle': '#1AD64545',
    'favorite': '#E55555',
    'scrim': '#73000000',
    'shadow': '#0F000000',
    'currentPlaying': '#2F6BFF',
    'rankFirst': '#E0A32E',
    'rankSecond': '#9AA3AF',
    'rankThird': '#C08457',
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
      // 背景与光晕
      'backgroundBlurIntensity': 70,
      'haloEnabled': true,
      'haloOpacity': 0.35,
      'haloBlur': 80,
      'haloScale': 1.2,
      'overlayOpacity': 0.75,
      // 布局尺寸
      'topBarHeight': 40,
      'playButtonSize': 70,
      'controlButtonSize': 46,
      'smallButtonSize': 38,
      'coverSize': 262,
      'progressBarHeight': 4,
      // 间距
      'topBarPaddingLeft': 22,
      'topBarPaddingTop': 10,
      'topBarPaddingRight': 22,
      'topBarPaddingBottom': 20,
      'contentPaddingH': 28,
      'contentPaddingV': 22,
      'controlsSpacing': 40,
      // 颜色
      'darkBackgroundBase': 0xFF030507,
      'lightBackgroundBase': 0xFFF7F8FA,
      'progressBarBackground': 0x1F1A2230,
      // 阴影
      'coverShadowBlur': 26,
      'coverShadowOffsetX': 0,
      'coverShadowOffsetY': 10,
      'coverShadowOpacity': 0.45,
      // 歌词页面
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
