import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/theme/theme_loader.dart';
import 'package:noramusic/theme/theme_package.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 主题包状态
class ThemePackageState {
  const ThemePackageState({
    this.loadedThemes = const {},
    this.currentThemeId,
    this.isLoading = false,
    this.error,
  });

  final Map<String, LoadedThemePackage> loadedThemes;
  final String? currentThemeId;
  final bool isLoading;
  final String? error;

  LoadedThemePackage? get currentTheme => currentThemeId != null
      ? loadedThemes[currentThemeId]
      : null;

  ThemePackageState copyWith({
    Map<String, LoadedThemePackage>? loadedThemes,
    String? currentThemeId,
    bool? isLoading,
    String? error,
  }) {
    return ThemePackageState(
      loadedThemes: loadedThemes ?? this.loadedThemes,
      currentThemeId: currentThemeId ?? this.currentThemeId,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

/// 主题包管理器
class ThemePackageManager extends Notifier<ThemePackageState> {
  @override
  ThemePackageState build() {
    return const ThemePackageState();
  }

  /// 初始化内置主题包
  Future<void> initializeBuiltinPackages() async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      // 加载内置主题包（如果有的话）
      // 目前先跳过，后续添加

      state = state.copyWith(isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'Failed to initialize builtin packages: $e',
      );
    }
  }

  /// 从文件安装主题包
  Future<String?> installThemeFromFile(File packageFile, String themeId) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final loadedPackage = await ExtendedThemeLoader.installAndLoad(
        packageFile,
        themeId,
      );

      final newThemes = Map<String, LoadedThemePackage>.from(
        state.loadedThemes,
      );
      newThemes[themeId] = loadedPackage;

      state = state.copyWith(
        loadedThemes: newThemes,
        isLoading: false,
      );

      return null; // Success
    } catch (e) {
      final error = 'Failed to install theme: $e';
      state = state.copyWith(isLoading: false, error: error);
      return error;
    }
  }

  /// 从 assets 加载内置主题包
  Future<String?> loadBuiltinPackage(String assetPath, String themeId) async {
    // 如果已加载，直接返回
    if (state.loadedThemes.containsKey(themeId)) {
      return null;
    }

    state = state.copyWith(isLoading: true, error: null);

    try {
      final loadedPackage = await ExtendedThemeLoader.loadBuiltinPackage(
        assetPath,
        themeId,
      );

      final newThemes = Map<String, LoadedThemePackage>.from(
        state.loadedThemes,
      );
      newThemes[themeId] = loadedPackage;

      state = state.copyWith(
        loadedThemes: newThemes,
        currentThemeId: themeId,
        isLoading: false,
      );

      return null; // Success
    } catch (e) {
      final error = 'Failed to load builtin package: $e';
      state = state.copyWith(isLoading: false, error: error);
      return error;
    }
  }

  /// 加载已安装的主题
  Future<String?> loadInstalledTheme(String themeId) async {
    // 如果已加载，直接切换
    if (state.loadedThemes.containsKey(themeId)) {
      state = state.copyWith(currentThemeId: themeId);
      return null;
    }

    state = state.copyWith(isLoading: true, error: null);

    try {
      final themeDir = await ThemePackageLoader.getThemeDirectory(themeId);
      if (!await themeDir.exists()) {
        throw Exception('Theme directory not found');
      }

      final loadedPackage = await ExtendedThemeLoader.loadFromDirectory(
        themeId,
        themeDir,
      );

      final newThemes = Map<String, LoadedThemePackage>.from(
        state.loadedThemes,
      );
      newThemes[themeId] = loadedPackage;

      state = state.copyWith(
        loadedThemes: newThemes,
        currentThemeId: themeId,
        isLoading: false,
      );

      return null; // Success
    } catch (e) {
      final error = 'Failed to load theme: $e';
      state = state.copyWith(isLoading: false, error: error);
      return error;
    }
  }

  /// 卸载主题包
  Future<void> unloadTheme(String themeId) async {
    final newThemes = Map<String, LoadedThemePackage>.from(
      state.loadedThemes,
    );
    newThemes.remove(themeId);

    state = state.copyWith(loadedThemes: newThemes);
  }

  /// 删除主题包
  Future<String?> removeTheme(String themeId) async {
    try {
      await ThemePackageLoader.removeTheme(themeId);
      await unloadTheme(themeId);
      return null; // Success
    } catch (e) {
      return 'Failed to remove theme: $e';
    }
  }

  /// 获取主题 tokens
  NoraThemeTokens? getThemeTokens(String themeId) {
    return state.loadedThemes[themeId]?.tokens;
  }

  /// 获取主题资源解析器
  ThemeAssetResolver? getAssetResolver(String themeId) {
    final package = state.loadedThemes[themeId];
    if (package == null) return null;
    return ExtendedThemeLoader.createAssetResolver(package.themeDir);
  }

  /// 列出所有已安装的主题
  Future<List<String>> listInstalledThemes() async {
    return ThemePackageLoader.listInstalledThemes();
  }
}

/// Provider
final themePackageManagerProvider =
    NotifierProvider<ThemePackageManager, ThemePackageState>(() {
  return ThemePackageManager();
});
