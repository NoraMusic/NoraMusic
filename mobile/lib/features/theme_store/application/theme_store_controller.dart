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

/// copyWith 的哨兵值：区分「参数未传（保留原值）」与「显式传 null（清空）」，
/// 目前仅用于 downloadProgress 这类需要在进度回调中保留、在状态切换时清空的字段。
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
  /// 当前下载进度（含阶段与百分比），仅在下载期间有值。
  final DownloadProgress? downloadProgress;

  /// 正在安装的主题 ID。
  final String? installingThemeId;
  /// 正在升级的主题 ID（以已安装主题的 id 标记）。
  final String? upgradingThemeId;
  /// 可用更新映射：已安装远程主题的 id → 商店中对应的最新条目。
  final Map<String, ThemeStoreItem> availableUpdates;
  /// 是否正在随主题列表拉取检查更新。
  final bool isCheckingUpdates;
  /// 更新检查失败的提示文案，null 表示无错误。
  final String? updateCheckError;

  /// 指定主题是否处于下载中。
  bool isDownloading(String themeId) => downloadingThemeId == themeId;
  /// 指定主题是否处于安装中。
  bool isInstalling(String themeId) => installingThemeId == themeId;
  /// 指定主题是否正在进行下载/安装/升级任一操作，用于互斥、防止重复触发。
  bool isBusy(String themeId) =>
      isDownloading(themeId) ||
      isInstalling(themeId) ||
      upgradingThemeId == themeId;

  /// 复制状态并覆盖字段：error 与各「进行中 ID」字段未传即置空，
  /// 体现一次性提示/瞬时操作状态在每次状态变更时自然复位的语义；
  /// downloadProgress 通过 _unset 哨兵区分「未传保留」与「显式清空」。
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

  /// 按已安装主题 id 查询商店中的最新可升级条目，无可用更新时返回 null。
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

  /// 构建初始状态并挂接云连接监听：后端地址/登录态变化时强制刷新主题列表，
  /// 并在 dispose 时移除监听、用 _disposed 标记拦截回调后的状态写入。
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
    // 待持久化的后端连接恢复后，自动加载一次主题列表。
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

  /// 带短缓存与 single-flight 的加载入口：缓存有效期内非强制刷新直接跳过，
  /// 已有进行中的加载时复用同一个 Future，防止云连接回调触发并发重复请求。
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

  /// 实际发起列表请求并落地状态：用 _revision 序号丢弃已被后续刷新取代的旧结果；
  /// 后端未连接时静默清空列表与更新状态而不是报错，失败时统一转成用户可读文案。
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

  /// 在已拉取的完整列表上按查询词做本地过滤（名称/描述/标签），搜索因此不再请求后端。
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

  /// 比对已安装远程主题与商店列表：经 isThemeUpgrade 校验身份字段一致且版本更新，
  /// 为每个已安装主题找出最新可升级条目，得到「已安装 id → 商店条目」的可用更新映射。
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

  /// 升级已安装的远程主题：下载新版主题包 → 安装新包 → 经 replaceRemote 替换旧主题
  /// 身份元数据，并把该主题从可用更新中移除。
  ///
  /// 新包安装成功后设置 newPackageInstalled 标记；此后任何一步失败都会回滚删除新包，
  /// 保证不留下半安装状态，旧主题仍可正常使用。临时文件在 finally 中统一清理。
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

/// 全局主题商店控制器 provider，页面统一经它访问商店状态与操作。
final themeStoreControllerProvider =
    NotifierProvider<ThemeStoreController, ThemeStoreState>(
      ThemeStoreController.new,
    );

/// 检查主题是否已安装。
final isThemeInstalledProvider = Provider.family<bool, String>((ref, themeId) {
  final installed = ref.watch(themeControllerProvider).installed;
  return installed.any((t) => t.id == themeId);
});

/// 把主题商店的 ServiceFailure 等错误翻译为用户可读的中文提示，未知错误给出兜底文案。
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
