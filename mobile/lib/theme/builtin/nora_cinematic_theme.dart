import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 内置影院级深色主题:**Nora Cinematic**。
///
/// 设计签名:「影院级沉浸 + 强化毛玻璃 + 动态光晕 + 绿色生命力」。
///
/// 基于 Pro Max 设计系统,专为音乐播放优化的视觉体验。
class NoraCinematicTheme implements AppTheme {
  /// 无状态,可 const 构造。
  const NoraCinematicTheme();

  /// 稳定主题 id。
  @override
  String get id => 'nora-cinematic';

  /// 展示名。
  @override
  String get name => 'Nora Cinematic';

  /// 一句话描述。
  @override
  String get description => '影院级沉浸式深色主题,增强毛玻璃特效与动态光晕';

  /// 内置来源,不可卸载。
  @override
  AppThemeSource get source => AppThemeSource.builtin;

  /// 全局复用的影院级主题 token。
  @override
  NoraThemeTokens get tokens => noraCinematicTokens;

  /// 由 token 构建 `ThemeData`。
  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

/// 内置影院级主题的 token。
final NoraThemeTokens noraCinematicTokens = NoraThemeTokens.fromJson(_cinematicSpec);

/// `Nora Cinematic` 的完整规格。影院级沉浸式音乐播放器主题。
const Map<String, dynamic> _cinematicSpec = {
  'schemaVersion': NoraThemeTokens.schemaVersion,
  'id': 'nora-cinematic',
  'name': 'Nora Cinematic',
  'brightness': 'dark',

  // 深邃多层次暗色体系 + 增强对比度
  'colors': {
    'canvas': '#0F0F23', // 深邃底色,OLED 优化
    'canvasElevated': '#1E1B4B', // 悬浮层 - 深紫蓝
    'surface': '#27273B', // 卡片底 - 中性暗紫
    'surfaceVariant': '#312E81', // 表面变体 - 饱和暗紫
    'surfaceSunken': '#0A0A18', // 内陷区 - 更深的底
    'hairline': '#1AFFFFFF', // 10% 白色细线
    'hairlineStrong': '#2FFFFFFF', // 18% 白色粗线
    'textPrimary': '#F8FAFC', // 主文字 - 高对比度
    'textSecondary': '#CBD5E1', // 副文字
    'textTertiary': '#94A3B8', // 三级文字
    'textOnAccent': '#FFFFFF', // 强调色上文字
    'accent': '#22C55E', // 活力绿色 - Pro Max 标准
    'accentPress': '#16A34A', // 按下态
    'accentSubtle': '#1A22C55E', // 绿色淡底
    'success': '#10B981',
    'successSubtle': '#1A10B981',
    'warning': '#F59E0B',
    'warningSubtle': '#1AF59E0B',
    'danger': '#EF4444',
    'dangerSubtle': '#1AEF4444',
    'favorite': '#EF4444',
    'scrim': '#CC000000', // 更厚重的遮罩
    'shadow': '#66000000', // 更明显的阴影
    'currentPlaying': '#22C55E', // 当前播放用绿色
    'rankFirst': '#FBBF24',
    'rankSecond': '#94A3B8',
    'rankThird': '#FB923C',
  },

  // 排版、间距、形状复用标准配置
  'typo': _standardTypo,
  'space': _standardSpace,
  'shape': _standardShape,
  'heights': _standardHeights,

  // 增强的动效配置
  'motion': {
    'fast': 150,
    'normal': 280, // 更慢的常规动画
    'slow': 350, // 更慢的慢速动画
    'pageTransition': 300,
    'stagger': 35, // 更明显的交错
    'enter': 'easeOut',
    'exit': 'easeIn',
    'emphasis': 'easeOutCubic',
    'pressScale': 0.96, // 更大的按压缩放
    'enterOffset': 6, // 更大的入场位移
  },

  // 增强的毛玻璃配置
  'glass': {
    'lightBlur': 12,
    'mediumBlur': 24, // 增强中等模糊
    'heavyBlur': 40, // 更强的重度模糊
    'lightOpacityDark': 0.70,
    'mediumOpacityDark': 0.82,
    'heavyOpacityDark': 0.88, // 更不透明
    'borderOpacityDark': 0.30,
    'borderWidth': 0.5,
    'shadowBlur': 32, // 更大的阴影模糊
    'shadowOffsetX': 0,
    'shadowOffsetY': 10,
    'shadowOpacityDark': 0.15,
    'pressScale': 0.96,
  },

  // 增强的组件配置
  'components': _enhancedComponents,

  // 沉浸式播放器配置
  'player': {
    'preset': 'immersive', // 沉浸式预设
    'background': {'mode': 'coverBlur'}, // 封面模糊背景
    'cover': {
      'shape': 'rounded',
      'halo': 'sweep', // 扫光光晕
      'spin': false,
    },
    'lyrics': {
      'align': 'center',
      'highlight': 'gradient',
      'activeScale': 5,
      'inactiveOpacity': [0.6, 0.4, 0.25],
      'lineHeight': 1.5,
      'fadeEdge': 0.18, // 增强边缘淡化
      'showTranslation': true,
    },
    'haloEnabled': true,
    'haloDuration': 14000, // 14秒光晕周期
    'breathEnabled': true,
    'breathDuration': 4000, // 4秒呼吸周期
    'backgroundBlurIntensity': 80, // 更强的背景模糊
    'backgroundOverlayOpacity': 0.45, // 更明显的遮罩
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

// 增强的组件配置
/// 影院级主题加大后的组件形态规格。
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
    'topRadius': 24, // 更大的顶部圆角
    'headerHeight': 64,
    'headerBottomPadding': 16,
  },
  'dialog': {
    'radius': 24, // 更大的圆角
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
