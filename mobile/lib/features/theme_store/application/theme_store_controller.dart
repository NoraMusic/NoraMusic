import 'dart:io';

import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/core/services/download_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/theme_store/data/theme_store_repository.dart';
import 'package:noramusic/features/theme_store/domain/theme_store_item.dart';
import 'package:noramusic/features/theme_store/domain/theme_update.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/theme_package_manager.dart';

const Object _unset = Object();

/// 主题商店控制器的状态。
@immutable
class ThemeStoreState {
  const ThemeStoreState({
    this.themes = const [],
    this.isLoading = false,
    this.error,
    this.downloadingThemeId,
    this.downloadProgress,
    this.installingThemeId,
    this.upgradingThemeId,
    this.availableUpdates = const {},
    this.isCheckingUpdates = false,
    this.updateCheckError,
  });

  /// 商店中的主题列表。
  final List<ThemeStoreItem> themes;

  /// 是否正在加载列表。
  final bool isLoading;

  /// 加载或操作失败的错误信息。
  final String? error;

  /// 正在下载的主题 ID。
  final String? downloadingThemeId;
  final DownloadProgress? downloadProgress;

  /// 正在安装的主题 ID。
  final String? installingThemeId;
  final String? upgradingThemeId;
  final Map<String, ThemeStoreItem> availableUpdates;
  final bool isCheckingUpdates;
  final String? updateCheckError;

  bool isDownloading(String themeId) => downloadingThemeId == themeId;
  bool isInstalling(String themeId) => installingThemeId == themeId;
  bool isBusy(String themeId) =>
      isDownloading(themeId) ||
      isInstalling(themeId) ||
      upgradingThemeId == themeId;

  ThemeStoreState copyWith({
    List<ThemeStoreItem>? themes,
    bool? isLoading,
    String? error,
    String? downloadingThemeId,
    Object? downloadProgress = _unset,
    String? installingThemeId,
    String? upgradingThemeId,
    Map<String, ThemeStoreItem>? availableUpdates,
    bool? isCheckingUpdates,
    String? updateCheckError,
  }) => ThemeStoreState(
    themes: themes ?? this.themes,
    isLoading: isLoading ?? this.isLoading,
    error: error,
    downloadingThemeId: downloadingThemeId,
    downloadProgress: identical(downloadProgress, _unset) ? this.downloadProgress : downloadProgress as DownloadProgress?,
    installingThemeId: installingThemeId,
    upgradingThemeId: upgradingThemeId,
    availableUpdates: availableUpdates ?? this.availableUpdates,
    isCheckingUpdates: isCheckingUpdates ?? this.isCheckingUpdates,
    updateCheckError: updateCheckError,
  );

  ThemeStoreItem? updateFor(String installedId) =>
      availableUpdates[installedId];
}

/// 主题商店控制器。
///
/// 职责：**加载商店列表**、**下载主题包**、**安装到本地**。
/// 与 [ThemeController] 分工明确：商店负责获取和下载，控制器负责安装和激活。
class ThemeStoreController extends Notifier<ThemeStoreState> {
  static const _cacheDuration = Duration(seconds: 20);
  int _revision = 0;
  bool _disposed = false;
  Future<void>? _loading;
  DateTime? _loadedAt;
  List<ThemeStoreItem> _allThemes = const [];
  String _query = '';

  @override
  ThemeStoreState build() {
    final cloud = ref.read(cloudRepositoryProvider);
    void changed() {
      Future.microtask(() => _loadThemes(force: true));
    }

    cloud.addListener(changed);
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      cloud.removeListener(changed);
    });
    // 自动加载主题列表 once the persisted connection has been restored.
    Future.microtask(() async {
      await cloud.ready.catchError((Object _) {});
      if (cloud.base != null) {
        await _loadThemes();
      } else if (!_disposed) {
        state = state.copyWith(isLoading: false, isCheckingUpdates: false);
      }
    });
    return const ThemeStoreState(isLoading: true);
  }

  Future<void> _loadThemes({bool force = false}) {
    if (_disposed) return Future.value();
    final active = _loading;
    if (active != null) return active;
    if (!force &&
        _loadedAt != null &&
        DateTime.now().difference(_loadedAt!) < _cacheDuration) {
      return Future.value();
    }
    final future = _loadThemesInternal();
    _loading = future;
    return future.whenComplete(() {
      if (identical(_loading, future)) _loading = null;
    });
  }

  Future<void> _loadThemesInternal() async {
    final cloud = ref.read(cloudRepositoryProvider);
    await cloud.ready.catchError((Object _) {});
    if (cloud.base == null) {
      if (!_disposed) {
        _allThemes = const [];
        _loadedAt = null;
        state = state.copyWith(
          isLoading: false,
          isCheckingUpdates: false,
          availableUpdates: const {},
          updateCheckError: null,
        );
      }
      return;
    }
    final revision = ++_revision;
    state = state.copyWith(
      isLoading: true,
      error: null,
      updateCheckError: null,
      isCheckingUpdates: true,
      availableUpdates: const {},
    );
    try {
      final repository = ref.read(themeStoreRepositoryProvider);
      final themes = await repository.fetchThemes();
      if (_disposed || revision != _revision) return;
      _allThemes = themes;
      _loadedAt = DateTime.now();
      state = state.copyWith(
        themes: _filterThemes(),
        isLoading: false,
        isCheckingUpdates: false,
        availableUpdates: _findUpdates(themes),
      );
    } on Object catch (e) {
      if (_disposed || revision != _revision) return;
      state = state.copyWith(
        isLoading: false,
        themes: _filterThemes(),
        error: themeStoreFailureText(e),
        isCheckingUpdates: false,
        availableUpdates: const {},
        updateCheckError: ref.read(cloudRepositoryProvider).base == null
            ? null
            : themeStoreFailureText(e),
      );
    }
  }

  /// 重新加载主题列表。
  Future<void> refresh() => _loadThemes(force: true);

  /// 搜索主题。
  Future<void> search(String query) async {
    if (_disposed) return;
    _query = query.trim().toLowerCase();
    if (_allThemes.isEmpty && _loadedAt == null) await _loadThemes();
    if (_disposed) return;
    state = state.copyWith(themes: _filterThemes(), isLoading: false);
  }

  List<ThemeStoreItem> _filterThemes() {
    if (_query.isEmpty) return List.unmodifiable(_allThemes);
    return _allThemes
        .where(
          (theme) =>
              '${theme.name} ${theme.description} ${theme.tags.join(' ')}'
                  .toLowerCase()
                  .contains(_query),
        )
        .toList(growable: false);
  }

  /// 下载并安装主题。
  ///
  /// 流程：下载主题包 → 校验 → 安装到本地 → 可选择激活。
  /// 返回安装后的主题，失败时抛出异常。
  Future<AppTheme> downloadAndInstall(ThemeStoreItem item) async {
    if (state.isBusy(item.id)) return Future.error('操作进行中');

    // 标记下载中
    state = state.copyWith(downloadingThemeId: item.id, downloadProgress: null, error: null);

    try {
      // 1. 下载主题包
      final repository = ref.read(themeStoreRepositoryProvider);
      final bundle = await repository.downloadTheme(item.id,
          onProgress: (progress) => state = state.copyWith(downloadProgress: progress));

      // 标记安装中
      state = state.copyWith(
        downloadingThemeId: null,
        downloadProgress: null,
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
        downloadProgress: null,
        error: '安装失败: $e',
      );
      rethrow;
    }
  }

  Map<String, ThemeStoreItem> _findUpdates(List<ThemeStoreItem> themes) {
    final installed = ref.read(themeControllerProvider).installed;
    final updates = <String, ThemeStoreItem>{};
    for (final theme in installed) {
      if (theme.source != AppThemeSource.remote) continue;
      final metadata = ref
          .read(themeControllerProvider.notifier)
          .remoteMetadataFor(theme.id);
      final latest = themes
          .where((item) => isThemeUpgrade(metadata, item))
          .firstOrNull;
      if (latest != null) updates[theme.id] = latest;
    }
    return updates;
  }

  Future<AppTheme> upgradeInstalledTheme(
    AppTheme installed,
    ThemeStoreItem latest,
  ) async {
    if (state.isBusy(installed.id)) throw StateError('操作进行中');
    state = state.copyWith(upgradingThemeId: installed.id, error: null);
    var newPackageInstalled = false;
    try {
      final repository = ref.read(themeStoreRepositoryProvider);
      final bundle = await repository.downloadTheme(
        latest.id,
        onProgress: (progress) =>
            state = state.copyWith(downloadProgress: progress),
      );
      if (!bundle.startsWith('file://') || latest.remoteMetadata == null) {
        throw StateError('服务端主题包无效');
      }
      final file = File(bundle.substring(7));
      final manager = ref.read(themePackageManagerProvider.notifier);
      try {
        final installError = await manager.installThemeFromFile(
          file,
          latest.id,
        );
        if (installError != null) throw StateError(installError);
        newPackageInstalled = true;
        final tokens = manager.getThemeTokens(latest.id);
        if (tokens == null) throw StateError('无法加载主题');
        final result = await ref
            .read(themeControllerProvider.notifier)
            .replaceRemote(
              installed.id,
              tokens.copyWith(id: latest.id, name: latest.name),
              latest.remoteMetadata!,
            );
        final updates = Map<String, ThemeStoreItem>.from(state.availableUpdates)
          ..remove(installed.id);
        state = state.copyWith(
          upgradingThemeId: null,
          downloadProgress: null,
          availableUpdates: updates,
        );
        return result;
      } finally {
        if (await file.exists()) await file.delete();
      }
    } on Object catch (e) {
      if (newPackageInstalled) {
        await ref
            .read(themePackageManagerProvider.notifier)
            .removeTheme(latest.id);
      }
      state = state.copyWith(
        upgradingThemeId: null,
        downloadProgress: null,
        error: '升级失败：$e',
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
