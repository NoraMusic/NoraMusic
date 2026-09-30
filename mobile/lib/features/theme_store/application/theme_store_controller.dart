import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/theme_store/data/theme_store_repository.dart';
import 'package:noramusic/features/theme_store/domain/theme_store_item.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/theme_package_manager.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/theme/tokens/color_tokens.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';

/// 主题商店控制器的状态。
@immutable
class ThemeStoreState {
  const ThemeStoreState({
    this.themes = const [],
    this.isLoading = false,
    this.error,
    this.downloadingThemeId,
    this.installingThemeId,
  });

  /// 商店中的主题列表。
  final List<ThemeStoreItem> themes;

  /// 是否正在加载列表。
  final bool isLoading;

  /// 加载或操作失败的错误信息。
  final String? error;

  /// 正在下载的主题 ID。
  final String? downloadingThemeId;

  /// 正在安装的主题 ID。
  final String? installingThemeId;

  bool isDownloading(String themeId) => downloadingThemeId == themeId;
  bool isInstalling(String themeId) => installingThemeId == themeId;
  bool isBusy(String themeId) => isDownloading(themeId) || isInstalling(themeId);

  ThemeStoreState copyWith({
    List<ThemeStoreItem>? themes,
    bool? isLoading,
    String? error,
    String? downloadingThemeId,
    String? installingThemeId,
  }) =>
      ThemeStoreState(
        themes: themes ?? this.themes,
        isLoading: isLoading ?? this.isLoading,
        error: error,
        downloadingThemeId: downloadingThemeId,
        installingThemeId: installingThemeId,
      );
}

/// 主题商店控制器。
///
/// 职责：**加载商店列表**、**下载主题包**、**安装到本地**。
/// 与 [ThemeController] 分工明确：商店负责获取和下载，控制器负责安装和激活。
class ThemeStoreController extends Notifier<ThemeStoreState> {
  @override
  ThemeStoreState build() {
    // 自动加载主题列表
    Future.microtask(() => _loadThemes());
    return const ThemeStoreState(isLoading: true);
  }

  Future<void> _loadThemes() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final repository = ref.read(themeStoreRepositoryProvider);
      final themes = await repository.fetchThemes();
      state = state.copyWith(themes: themes, isLoading: false);
    } on Object catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: '加载主题商店失败: $e',
      );
    }
  }

  /// 重新加载主题列表。
  Future<void> refresh() => _loadThemes();

  /// 搜索主题。
  Future<void> search(String query) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final repository = ref.read(themeStoreRepositoryProvider);
      final themes = await repository.searchThemes(query);
      state = state.copyWith(themes: themes, isLoading: false);
    } on Object catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: '搜索失败: $e',
      );
    }
  }

  /// 下载并安装主题。
  ///
  /// 流程：下载主题包 → 校验 → 安装到本地 → 可选择激活。
  /// 返回安装后的主题，失败时抛出异常。
  Future<AppTheme> downloadAndInstall(ThemeStoreItem item) async {
    if (state.isBusy(item.id)) return Future.error('操作进行中');

    // 标记下载中
    state = state.copyWith(downloadingThemeId: item.id, error: null);

    try {
      // 1. 下载主题包
      final repository = ref.read(themeStoreRepositoryProvider);
      final bundle = await repository.downloadTheme(item.id);

      // 标记安装中
      state = state.copyWith(
        downloadingThemeId: null,
        installingThemeId: item.id,
      );

      // 2. 判断是文件路径还是 JSON 字符串
      final AppTheme theme;
      if (bundle.startsWith('dir://')) {
        // 测试主题 - 目录格式（用于开发测试）
        // 使用简单的 JSON 配置创建一个紫色主题

        final testThemeJson = '''
{
  "schemaVersion": 1,
  "id": "test-scripted-theme",
  "name": "测试脚本主题",
  "description": "Phase 2 脚本系统测试主题",
  "brightness": "light",
  "colors": {
    "canvas": "#F3E5F5",
    "canvasElevated": "#FFFFFF",
    "surface": "#FFFFFF",
    "surfaceSunken": "#E1BEE7",
    "hairline": "#12000000",
    "hairlineStrong": "#1F000000",
    "textPrimary": "#4A148C",
    "textSecondary": "#6A1B9A",
    "textTertiary": "#8E24AA",
    "textOnAccent": "#FFFFFF",
    "accent": "#9C27B0",
    "accentPress": "#7B1FA2",
    "accentSubtle": "#1A9C27B0",
    "success": "#00C853",
    "successSubtle": "#1A00C853",
    "warning": "#FFD600",
    "warningSubtle": "#1AFFD600",
    "danger": "#D50000",
    "dangerSubtle": "#1AD50000",
    "scrim": "#80000000",
    "shadow": "#33000000",
    "currentPlaying": "#E91E63",
    "rankFirst": "#FFD700",
    "rankSecond": "#C0C0C0",
    "rankThird": "#CD7F32"
  }
}
''';

        // 使用 JSON 安装主题
        theme = await ref
            .read(themeControllerProvider.notifier)
            .install(testThemeJson, source: AppThemeSource.remote);
      } else if (bundle.startsWith('file://')) {
        // Pro 主题包 - 从文件安装
        final filePath = bundle.substring(7); // 移除 "file://" 前缀
        final file = File(filePath);

        if (!await file.exists()) {
          throw Exception('主题包文件不存在: $filePath');
        }

        // 使用 ThemePackageManager 安装
        final packageManager = ref.read(themePackageManagerProvider.notifier);
        final error = await packageManager.installThemeFromFile(file, item.id);

        if (error != null) {
          throw Exception(error);
        }

        // 加载已安装的主题
        final loadError = await packageManager.loadInstalledTheme(item.id);
        if (loadError != null) {
          throw Exception(loadError);
        }

        // 获取主题 tokens 并创建 AppTheme
        final tokens = packageManager.getThemeTokens(item.id);
        if (tokens == null) {
          throw Exception('无法加载主题 tokens');
        }

        // 创建一个简单的 AppTheme 实现
        theme = _PackagedTheme(
          id: item.id,
          name: item.name,
          description: item.description,
          source: AppThemeSource.remote,
          tokens: tokens,
        );

        // 将主题添加到 ThemeController
        await ref
            .read(themeControllerProvider.notifier)
            .install(jsonEncode(tokens.toJson()), source: AppThemeSource.remote);
      } else {
        // 普通 JSON 主题 - 使用原有逻辑
        theme = await ref
            .read(themeControllerProvider.notifier)
            .install(bundle, source: AppThemeSource.remote);
      }

      // 清除状态
      state = state.copyWith(installingThemeId: null);
      return theme;
    } on NoraThemeBundleException catch (e) {
      state = state.copyWith(
        downloadingThemeId: null,
        installingThemeId: null,
        error: e.message,
      );
      rethrow;
    } on Object catch (e) {
      state = state.copyWith(
        downloadingThemeId: null,
        installingThemeId: null,
        error: '安装失败: $e',
      );
      rethrow;
    }
  }

  /// 清除错误提示。
  void clearError() {
    if (state.error != null) {
      state = state.copyWith(error: null);
    }
  }

  /// 检查并更新已安装的主题包（如果 assets 中有新版本）
  Future<void> checkAndUpdateInstalledThemes() async {
    try {
      final repository = ref.read(themeStoreRepositoryProvider);
      final themeController = ref.read(themeControllerProvider.notifier);
      final installedThemes = ref.read(themeControllerProvider).installed;

      // Pro 主题包列表
      final proThemes = {
        'cosmic-universe-pro': 'assets/themes/cosmic-universe-pro.noratheme',
        'ink-wash-mountains-pro': 'assets/themes/ink-wash-mountains-pro.noratheme',
        'sakura-dream-pro': 'assets/themes/sakura-dream-pro.noratheme',
      };

      // 检查每个已安装的 Pro 主题，强制更新
      for (final installed in installedThemes) {
        if (proThemes.containsKey(installed.id) &&
            installed.source == AppThemeSource.remote) {
          debugPrint('Updating theme: ${installed.id}');

          try {
            final themePath = await repository.downloadTheme(installed.id);

            if (themePath.startsWith('file://')) {
              // Pro 主题包 - 使用 ThemePackageManager
              final file = File(themePath.substring(7));
              final packageManager = ref.read(themePackageManagerProvider.notifier);
              await packageManager.installThemeFromFile(file, installed.id);

              // 如果这是当前激活的主题，重新加载
              final currentTheme = ref.read(themeControllerProvider).active;
              if (currentTheme.id == installed.id) {
                await themeController.activate(installed.id);
              }

              debugPrint('Successfully updated theme: ${installed.id}');
            }
          } catch (e) {
            debugPrint('Failed to update theme ${installed.id}: $e');
          }
        }
      }
    } catch (e) {
      debugPrint('Theme update check failed: $e');
    }
  }
}

final themeStoreControllerProvider =
    NotifierProvider<ThemeStoreController, ThemeStoreState>(
  ThemeStoreController.new,
);

/// 检查主题是否已安装。
final isThemeInstalledProvider = Provider.family<bool, String>((ref, themeId) {
  final installed = ref.watch(themeControllerProvider).installed;
  return installed.any((t) => t.id == themeId);
});

/// Pro 主题包的 AppTheme 实现
class _PackagedTheme implements AppTheme {
  _PackagedTheme({
    required this.id,
    required this.name,
    required this.description,
    required this.source,
    required this.tokens,
  });

  @override
  final String id;

  @override
  final String name;

  @override
  final String description;

  @override
  final AppThemeSource source;

  @override
  final NoraThemeTokens tokens;

  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}
