import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 内置极光主题:**Nora Aurora**。
///
/// 设计签名:「极光紫粉 + 梦幻毛玻璃 + 蓝色科技感 + 柔和动效」。
///
/// 基于 Pro Max 设计系统,营造梦幻氛围的音乐播放器主题。
class NoraAuroraTheme implements AppTheme {
  /// 无状态,可 const 构造。
  const NoraAuroraTheme();

  /// 稳定主题 id。
  @override
  String get id => 'nora-aurora';

  /// 展示名。
  @override
  String get name => 'Nora Aurora';

  /// 一句话描述。
  @override
  String get description => '极光风格深色主题,紫粉渐变氛围,蓝色科技感';

  /// 内置来源,不可卸载。
  @override
  AppThemeSource get source => AppThemeSource.builtin;

  /// 全局复用的极光主题 token。
  @override
  NoraThemeTokens get tokens => noraAuroraTokens;

  /// 由 token 构建 `ThemeData`。
  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

/// 内置极光主题的 token。
final NoraThemeTokens noraAuroraTokens = NoraThemeTokens.fromJson(_auroraSpec);

/// `Nora Aurora` 的完整规格。极光梦幻音乐播放器主题。
const Map<String, dynamic> _auroraSpec = {
  'schemaVersion': NoraThemeTokens.schemaVersion,
  'id': 'nora-aurora',
  'name': 'Nora Aurora',
  'brightness': 'dark',

  // 极光紫粉色调体系 + 蓝色强调
  'colors': {
    'canvas': '#0A0616', // 深紫黑底
    'canvasElevated': '#1A1333', // 紫色悬浮
    'surface': '#241B42', // 紫色卡片
    'surfaceVariant': '#352659', // 饱和紫
    'surfaceSunken': '#050310', // 更深紫黑
    'hairline': '#1AFFFFFF', // 10% 白线
    'hairlineStrong': '#2FFFFFFF', // 18% 白线
    'textPrimary': '#F8F7FF', // 主文字 - 微紫白
    'textSecondary': '#D4C5F9', // 副文字 - 淡紫
    'textTertiary': '#9D8FCA', // 三级 - 紫灰
    'textOnAccent': '#FFFFFF',
    'accent': '#3B82F6', // 科技蓝
    'accentPress': '#2563EB', // 深蓝按下
    'accentSubtle': '#1A3B82F6', // 淡蓝底
    'success': '#10B981',
    'successSubtle': '#1A10B981',
    'warning': '#F59E0B',
    'warningSubtle': '#1AF59E0B',
    'danger': '#EF4444',
    'dangerSubtle': '#1AEF4444',
    'favorite': '#EC4899', // 粉色爱心
    'scrim': '#CC000000',
    'shadow': '#66000000',
    'currentPlaying': '#3B82F6', // 当前播放蓝色
    'rankFirst': '#FBBF24',
    'rankSecond': '#94A3B8',
    'rankThird': '#FB923C',
  },

  // 复用标准配置
  'typo': _standardTypo,
  'space': _standardSpace,
  'shape': _standardShape,
  'heights': _standardHeights,

  // 柔和的动效配置
  'motion': {
    'fast': 140,
    'normal': 260, // 稍快于 Cinematic
    'slow': 340,
    'pageTransition': 280,
    'stagger': 32,
    'enter': 'easeOut',
    'exit': 'easeIn',
    'emphasis': 'easeOutCubic',
    'pressScale': 0.97,
    'enterOffset': 5,
  },

  // 梦幻级毛玻璃配置
  'glass': {
    'lightBlur': 14,
    'mediumBlur': 28,
    'heavyBlur': 45, // 更强模糊
    'lightOpacityDark': 0.75,
    'mediumOpacityDark': 0.85,
    'heavyOpacityDark': 0.90, // 更高不透明度
    'borderOpacityDark': 0.35,
    'borderWidth': 0.5,
    'shadowBlur': 36,
    'shadowOffsetX': 0,
    'shadowOffsetY': 12,
    'shadowOpacityDark': 0.18,
    'pressScale': 0.97,
  },

  // 增强的组件配置
  'components': _enhancedComponents,

  // 环境氛围播放器配置
  'player': {
    'preset': 'ambient', // 环境预设
    'background': {'mode': 'gradient'}, // 渐变背景
    'cover': {
      'shape': 'rounded',
      'halo': 'pulse', // 脉冲光晕
      'spin': false,
    },
    'lyrics': {
      'align': 'center',
      'highlight': 'glow', // 发光高亮
      'activeScale': 4,
      'inactiveOpacity': [0.55, 0.35, 0.2],
      'lineHeight': 1.6,
      'fadeEdge': 0.2, // 更宽淡化区
      'showTranslation': true,
    },
    'haloEnabled': true,
    'haloDuration': 16000, // 16秒光晕周期
    'breathEnabled': true,
    'breathDuration': 5000, // 5秒呼吸周期
    'backgroundBlurIntensity': 75,
    'backgroundOverlayOpacity': 0.5,
  },
};

/// 与内置标准主题一致的排版规格。
const Map<String, dynamic> _standardTypo = {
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

/// 与内置标准主题一致的间距规格。
const Map<String, dynamic> _standardSpace = {
  'xs': 4,
  'sm': 8,
  'md': 12,
  'lg': 16,
  'xl': 20,
  'xxl': 24,
  'huge': 32,
  'pageH': 20,
};

/// 与内置标准主题一致的圆角规格。
const Map<String, dynamic> _standardShape = {
  'xs': 6,
  'sm': 10,
  'md': 14,
  'lg': 20,
  'pill': 999,
};

/// 与内置标准主题一致的关键高度规格。
const Map<String, dynamic> _standardHeights = {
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

/// 极光主题加大后的组件形态规格。
const Map<String, dynamic> _enhancedComponents = {
  'button': {
    'height': 52,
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
    'coverSize': 60,
    'coverRadius': 12,
    'itemSpacing': 2,
    'indicatorWidth': 3,
  },
  'nav': {
    'iconSize': 26,
    'iconSizeActive': 28,
    'labelSpacing': 6,
    'indicatorHeight': 3,
  },
  'miniPlayer': {
    'coverSize': 54,
    'coverRadius': 12,
    'titleSpacing': 14,
    'controlSpacing': 18,
    'bottomSafeArea': 12,
  },
  'sheet': {
    'handleWidth': 40,
    'handleHeight': 4,
    'handleTopMargin': 12,
    'topRadius': 24,
    'headerHeight': 64,
    'headerBottomPadding': 16,
  },
  'dialog': {
    'radius': 24,
    'padding': 24,
    'titleSpacing': 16,
    'actionSpacing': 12,
    'maxWidth': 400,
  },
  'snackbar': {
    'height': 56,
    'paddingH': 20,
    'radius': 12,
    'iconSize': 20,
    'iconSpacing': 12,
  },
};
