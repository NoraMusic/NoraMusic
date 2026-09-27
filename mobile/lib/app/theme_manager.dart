import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 主题配置模型
class ThemeConfig {
  const ThemeConfig({
    required this.id,
    required this.name,
    required this.colors,
  });

  final String id;
  final String name;
  final ColorPalette colors;

  ThemeConfig copyWith({
    String? id,
    String? name,
    ColorPalette? colors,
  }) {
    return ThemeConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      colors: colors ?? this.colors,
    );
  }
}

/// 色彩配置
class ColorPalette {
  const ColorPalette({
    required this.primary,
    required this.secondary,
    required this.backgroundLight,
    required this.backgroundDark,
  });

  final List<Color> primary;
  final List<Color> secondary;
  final List<Color> backgroundLight;
  final List<Color> backgroundDark;

  ColorPalette copyWith({
    List<Color>? primary,
    List<Color>? secondary,
    List<Color>? backgroundLight,
    List<Color>? backgroundDark,
  }) {
    return ColorPalette(
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      backgroundLight: backgroundLight ?? this.backgroundLight,
      backgroundDark: backgroundDark ?? this.backgroundDark,
    );
  }
}

/// 预设主题
abstract final class NoraThemePresets {
  /// Nora 蓝 - 默认主题
  static const nora = ThemeConfig(
    id: 'nora',
    name: 'Nora 蓝',
    colors: ColorPalette(
      primary: [Color(0xFF2563EB), Color(0xFF3B82F6)],
      secondary: [Color(0xFF0891B2), Color(0xFF22D3EE)],
      backgroundLight: [Color(0xFFF7F6F3), Color(0xFFEFF1F5)],
      backgroundDark: [Color(0xFF0B0E13), Color(0xFF12161D)],
    ),
  );

  /// 海洋 - 深海蓝绿
  static const ocean = ThemeConfig(
    id: 'ocean',
    name: '海洋',
    colors: ColorPalette(
      primary: [Color(0xFF0891B2), Color(0xFF06B6D4)],
      secondary: [Color(0xFF059669), Color(0xFF10B981)],
      backgroundLight: [Color(0xFFF0FDFA), Color(0xFFCCFBF1)],
      backgroundDark: [Color(0xFF0A1F1E), Color(0xFF134E4A)],
    ),
  );

  /// 日落 - 橙紫渐变
  static const sunset = ThemeConfig(
    id: 'sunset',
    name: '日落',
    colors: ColorPalette(
      primary: [Color(0xFFF97316), Color(0xFFFB923C)],
      secondary: [Color(0xFFA855F7), Color(0xFFC084FC)],
      backgroundLight: [Color(0xFFFFF7ED), Color(0xFFFFEDD5)],
      backgroundDark: [Color(0xFF1C1917), Color(0xFF292524)],
    ),
  );

  /// 森林 - 自然绿
  static const forest = ThemeConfig(
    id: 'forest',
    name: '森林',
    colors: ColorPalette(
      primary: [Color(0xFF16A34A), Color(0xFF22C55E)],
      secondary: [Color(0xFF65A30D), Color(0xFF84CC16)],
      backgroundLight: [Color(0xFFF7FEE7), Color(0xFFECFCCB)],
      backgroundDark: [Color(0xFF14120B), Color(0xFF1C1917)],
    ),
  );

  /// 极简 - 黑白灰
  static const mono = ThemeConfig(
    id: 'mono',
    name: '极简',
    colors: ColorPalette(
      primary: [Color(0xFF18181B), Color(0xFF3F3F46)],
      secondary: [Color(0xFF71717A), Color(0xFFA1A1AA)],
      backgroundLight: [Color(0xFFFFFFFF), Color(0xFFFAFAFA)],
      backgroundDark: [Color(0xFF000000), Color(0xFF18181B)],
    ),
  );

  /// 所有预设主题列表
  static const List<ThemeConfig> all = [
    nora,
    ocean,
    sunset,
    forest,
    mono,
  ];

  /// 根据ID获取主题
  static ThemeConfig? getById(String id) {
    try {
      return all.firstWhere((theme) => theme.id == id);
    } catch (e) {
      return null;
    }
  }
}

/// 主题管理器状态
class ThemeManagerState {
  const ThemeManagerState({
    required this.currentTheme,
    this.isTransitioning = false,
  });

  final ThemeConfig currentTheme;
  final bool isTransitioning;

  ThemeManagerState copyWith({
    ThemeConfig? currentTheme,
    bool? isTransitioning,
  }) {
    return ThemeManagerState(
      currentTheme: currentTheme ?? this.currentTheme,
      isTransitioning: isTransitioning ?? this.isTransitioning,
    );
  }
}

/// 主题管理器 Notifier
class ThemeManager extends Notifier<ThemeManagerState> {
  @override
  ThemeManagerState build() {
    _loadSavedTheme();
    return const ThemeManagerState(currentTheme: NoraThemePresets.nora);
  }

  /// 加载保存的主题
  Future<void> _loadSavedTheme() async {
    // TODO: 从 SharedPreferences 加载
    // 暂时使用默认主题
  }

  /// 切换主题
  Future<void> switchTheme(String themeId) async {
    final newTheme = NoraThemePresets.getById(themeId);
    if (newTheme == null || newTheme.id == state.currentTheme.id) {
      return;
    }

    // 标记正在过渡
    state = state.copyWith(isTransitioning: true);

    // 等待动画完成
    await Future.delayed(const Duration(milliseconds: 600));

    // 更新主题
    state = ThemeManagerState(
      currentTheme: newTheme,
      isTransitioning: false,
    );

    // TODO: 保存到 SharedPreferences
  }

  /// 更新自定义颜色
  void updateColors(ColorPalette colors) {
    final customTheme = state.currentTheme.copyWith(
      id: 'custom',
      name: '自定义',
      colors: colors,
    );

    state = state.copyWith(currentTheme: customTheme);

    // TODO: 保存到 SharedPreferences
  }

  /// 重置为默认主题
  void resetToDefault() {
    state = const ThemeManagerState(currentTheme: NoraThemePresets.nora);
    // TODO: 清除 SharedPreferences
  }
}

/// 主题管理器 Provider
final themeManagerProvider =
    NotifierProvider<ThemeManager, ThemeManagerState>(() {
  return ThemeManager();
});

/// 当前主题配置 Provider
final currentThemeConfigProvider = Provider<ThemeConfig>((ref) {
  return ref.watch(themeManagerProvider).currentTheme;
});

/// 主题是否正在过渡 Provider
final themeTransitioningProvider = Provider<bool>((ref) {
  return ref.watch(themeManagerProvider).isTransitioning;
});
