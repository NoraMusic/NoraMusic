import 'dart:io';

import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/theme_store/data/theme_store_repository.dart';
import 'package:noramusic/features/theme_store/domain/theme_store_item.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/theme_package_manager.dart';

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
  bool isBusy(String themeId) =>
      isDownloading(themeId) || isInstalling(themeId);

  ThemeStoreState copyWith({
    List<ThemeStoreItem>? themes,
    bool? isLoading,
    String? error,
    String? downloadingThemeId,
    String? installingThemeId,
  }) => ThemeStoreState(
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
  int _revision = 0;
  bool _disposed = false;
  @override
  ThemeStoreState build() {
    final cloud = ref.read(cloudRepositoryProvider);
    void changed() {
      Future.microtask(_loadThemes);
    }

    cloud.addListener(changed);
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      cloud.removeListener(changed);
    });
    // 自动加载主题列表
    Future.microtask(() => _loadThemes());
    return const ThemeStoreState(isLoading: true);
  }

  Future<void> _loadThemes() async {
    if (_disposed) return;
    final revision = ++_revision;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final repository = ref.read(themeStoreRepositoryProvider);
      final themes = await repository.fetchThemes();
      if (_disposed || revision != _revision) return;
      state = state.copyWith(themes: themes, isLoading: false);
    } on Object catch (e) {
      if (_disposed || revision != _revision) return;
      state = state.copyWith(
        isLoading: false,
        themes: const [],
        error: themeStoreFailureText(e),
      );
    }
  }

  /// 重新加载主题列表。
  Future<void> refresh() => _loadThemes();

  /// 搜索主题。
  Future<void> search(String query) async {
    if (_disposed) return;
    final revision = ++_revision;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final repository = ref.read(themeStoreRepositoryProvider);
      final themes = await repository.searchThemes(query);
      if (_disposed || revision != _revision) return;
      state = state.copyWith(themes: themes, isLoading: false);
    } on Object catch (e) {
      if (_disposed || revision != _revision) return;
      state = state.copyWith(isLoading: false, error: '搜索失败: $e');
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

      if (!bundle.startsWith('file://') || item.remoteMetadata == null) {
        throw StateError('服务端主题包无效');
      }
      final file = File(bundle.substring(7));
      final packageManager = ref.read(themePackageManagerProvider.notifier);
      try {
        final error = await packageManager.installThemeFromFile(file, item.id);
        if (error != null) throw StateError(error);
        final tokens = packageManager.getThemeTokens(item.id);
        if (tokens == null) throw StateError('无法加载主题');
        final theme = await ref
            .read(themeControllerProvider.notifier)
            .installRemote(
              tokens.copyWith(id: item.id, name: item.name),
              item.remoteMetadata!,
            );
        state = state.copyWith(installingThemeId: null);
        return theme;
      } finally {
        if (await file.exists()) await file.delete();
      }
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

  /// 商店版本由服务端决定，不再从 APK assets 自动安装。
  Future<void> checkAndUpdateInstalledThemes() async {}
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

String themeStoreFailureText(Object error) => switch (error) {
  ServiceFailure(code: 'CLOUD_NOT_CONFIGURED') => '连接后端后才能浏览和下载主题。',
  ServiceFailure(code: 'NEEDS_LOGIN' || 'AUTH_EXPIRED' || 'UNAUTHORIZED') =>
    '此后端要求登录后使用主题。',
  ServiceFailure(
    code: 'THEMES_UNSUPPORTED' || 'NOT_FOUND' || 'INVALID_RESPONSE',
  ) =>
    '此后端尚不支持主题商店，请升级服务端。',
  ServiceFailure(code: 'THEMES_DISABLED') => '管理员已关闭主题服务。',
  ServiceFailure(code: 'CANCELLED') => '后端连接已改变，请重新加载。',
  ServiceFailure(code: 'THEME_CHECKSUM_MISMATCH') => '主题包校验失败，请重试下载。',
  _ => '无法读取主题商店，请检查后端连接后重试。',
};
