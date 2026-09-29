import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/theme_store/data/theme_store_repository.dart';
import 'package:noramusic/features/theme_store/domain/theme_store_item.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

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
    _loadThemes();
    return const ThemeStoreState();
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

      // 2. 安装到本地（校验在 ThemeController.install 内部完成）
      final theme = await ref
          .read(themeControllerProvider.notifier)
          .install(bundle, source: AppThemeSource.remote);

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
