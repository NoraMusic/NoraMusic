import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:noramusic/theme/theme_loader.dart';
import 'package:noramusic/theme/theme_package.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 主题包状态
///
/// ThemePackageManager 现在是**纯资源加载器**，只维护已加载的主题包映射。
/// 不再维护 currentThemeId —— 当前激活主题由 ThemeController 单一管理。
class ThemePackageState {
  /// 构造主题包状态;默认无已加载包、无错误。
  const ThemePackageState({
    this.loadedThemes = const {},
    this.isLoading = false,
    this.error,
  });

  /// 已加载的主题包映射。键为主题 ID，值为解析后的包内容。
  final Map<String, LoadedThemePackage> loadedThemes;
  /// 是否有加载/安装操作正在进行。
  final bool isLoading;
  /// 最近一次操作的错误信息;成功时清空。
  final String? error;

  /// 复制并覆写字段。注意 [error] 传 null 会直接清空而非保留旧值。
  ThemePackageState copyWith({
    Map<String, LoadedThemePackage>? loadedThemes,
    bool? isLoading,
    String? error,
  }) {
    return ThemePackageState(
      loadedThemes: loadedThemes ?? this.loadedThemes,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

/// 主题包管理器
class ThemePackageManager extends Notifier<ThemePackageState> {
  /// 初始为空状态;主题包按需异步加载。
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

      return null; // null 表示无错误
    } catch (e) {
      final error = 'Failed to install theme: $e';
      state = state.copyWith(isLoading: false, error: error);
      return error;
    }
  }

  /// 从内存中的 `.noratheme` 包安装。临时文件只用于复用统一的 ZIP
  /// 校验与资源解压流程，安装完成后立即删除。
  Future<LoadedThemePackage?> installThemeFromBytes(
    Uint8List bytes,
    String themeId,
  ) async {
    final tempDir = await getTemporaryDirectory();
    final file = File(
      '${tempDir.path}/.nora-theme-${DateTime.now().microsecondsSinceEpoch}.noratheme',
    );
    await file.writeAsBytes(bytes, flush: true);
    try {
      final error = await installThemeFromFile(file, themeId);
      if (error != null) throw StateError(error);
      return state.loadedThemes[themeId];
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  /// 从 assets 加载内置主题包
  ///
  /// 内置主题通常没有脚本化资源，此方法主要用于有资源的内置主题包。
  /// 如果主题已加载，直接返回成功。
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
        isLoading: false,
      );

      return null; // null 表示无错误
    } catch (e) {
      final error = 'Failed to load builtin package: $e';
      state = state.copyWith(isLoading: false, error: error);
      return error;
    }
  }

  /// 加载已安装的主题
  ///
  /// 加载主题包资源到内存。如果已加载，直接返回成功。
  /// 这个方法**不设置当前主题** —— 主题激活由 ThemeController 管理。
  Future<String?> loadInstalledTheme(String themeId) async {
    // 如果已加载，直接返回成功
    if (state.loadedThemes.containsKey(themeId)) {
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
        isLoading: false,
      );

      return null; // null 表示无错误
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
      return null; // null 表示无错误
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

/// 主题包管理器的全局 provider。
final themePackageManagerProvider =
    NotifierProvider<ThemePackageManager, ThemePackageState>(() {
  return ThemePackageManager();
});
