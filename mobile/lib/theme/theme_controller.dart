import 'dart:async';
import 'dart:typed_data';

import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/theme/remote_theme_access.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/theme_registry.dart';
import 'package:noramusic/theme/theme_repository.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/theme/theme_package_manager.dart';
import 'package:noramusic/theme/theme_package.dart';

/// 主题控制器的状态。
@immutable
class ThemeState {
  /// 构造主题状态;激活主题与已安装列表必填。
  const ThemeState({
    required this.active,
    required this.installed,
    this.isTransitioning = false,
    this.error,
  });

  /// 当前生效的主题。**永远非空** —— 任何解析失败都在构造 state 时
  /// 回退到内置默认,页面不必处理「没有主题」的分支。
  final AppTheme active;

  /// 已安装(本地 / 在线)的主题,不含内置。
  final List<AppTheme> installed;

  /// 是否正在切换主题,用于驱动过渡动画。
  final bool isTransitioning;

  /// 最近一次安装 / 激活失败的**可展示**原因。成功后清空。
  final String? error;

  /// 主题商店列表:内置在前,已安装在后。
  List<AppTheme> get catalog => ThemeRegistry.merge(installed);

  /// 当前生效的是否为内置默认主题。
  bool get isDefault => active.id == ThemeRegistry.defaultId;

  /// 复制并覆写字段。[error] 用哨兵区分「未传」与「显式清空」。
  ThemeState copyWith({
    AppTheme? active,
    List<AppTheme>? installed,
    bool? isTransitioning,
    Object? error = _sentinel,
  }) => ThemeState(
    active: active ?? this.active,
    installed: installed ?? this.installed,
    isTransitioning: isTransitioning ?? this.isTransitioning,
    error: identical(error, _sentinel) ? this.error : error as String?,
  );

  /// 哨兵对象:区分 copyWith 中「参数未传」与「显式传 null」。
  static const Object _sentinel = Object();
}

/// 主题控制器。取代旧的 `theme_manager.dart` + `theme_mode_controller.dart`。
///
/// 职责只有四件:**读盘恢复**、**激活**、**安装 / 卸载**、**重置**。
/// 视觉决策一概不做 —— 那是 `AppTheme.build()` 与设计系统组件的事。
class ThemeController extends Notifier<ThemeState> {
  /// 远程主题的授权元数据,按主题 id 存放。
  final _remoteMetadata = <String, Map<String, dynamic>>{};
  /// 控制器是否已销毁;销毁后所有异步回调都要丢弃。
  bool _disposed = false;
  /// 激活代际号:并发激活时只允许最新一次落地。
  int _activationEpoch = 0;
  /// 远程主题升级是否正在提交;期间冻结其他安装/激活/卸载。
  bool _replacingRemote = false;

  /// 读取指定主题的授权元数据,返回只读快照;不存在时返回 null。
  Map<String, dynamic>? remoteMetadataFor(String id) {
    final metadata = _remoteMetadata[id];
    return metadata == null ? null : Map.unmodifiable(metadata);
  }

  /// 启动时读盘恢复初始状态:安装列表、激活主题与远程授权监听。
  @override
  ThemeState build() {
    final repository = ref.read(themeRepositoryProvider);
    _remoteMetadata.clear();
    for (final record in repository.readInstalled()) {
      if (record.remoteMetadata != null) {
        _remoteMetadata[record.id] = record.remoteMetadata!;
      }
    }
    final installed = _loadInstalled(repository);
    final restored = _restoreActive(repository, installed);
    // 后端主题恢复前先显示默认主题，等待授权校验；本地与链接主题无需
    // 远程授权，可直接恢复。
    final active = restored.source == AppThemeSource.remote
        ? _defaultTheme
        : restored;
    _disposed = false;
    final cloud = ref.read(cloudRepositoryProvider);
    // 云连接变化或应用回前台时重新校验远程主题授权。
    void changed() {
      unawaited(_validateActiveRemote());
    }

    cloud.addListener(changed);
    final lifecycle = AppLifecycleListener(onResume: changed);
    ref.onDispose(() {
      _disposed = true;
      lifecycle.dispose();
      cloud.removeListener(changed);
    });
    if (restored.source == AppThemeSource.remote &&
        _remoteMetadata.containsKey(restored.id)) {
      Future.microtask(() => activate(restored.id));
    } else if (restored.source != AppThemeSource.builtin) {
      Future.microtask(
        () => ref
            .read(themePackageManagerProvider.notifier)
            .loadInstalledTheme(restored.id),
      );
    }

    return ThemeState(active: active, installed: installed);
  }

  /// 恢复已安装主题。损坏的条目直接丢弃(不阻塞启动,也不留在列表里
  /// 让用户点到一个永远装不上的主题)。
  List<AppTheme> _loadInstalled(ThemeRepository repository) => [
    for (final record in repository.readInstalled()) ?record.toTheme(),
  ];

  /// 恢复激活主题。三种情况都回退到内置默认:
  /// 从未设置、指向已不存在的主题、主题包损坏。
  AppTheme _restoreActive(
    ThemeRepository repository,
    List<AppTheme> installed,
  ) {
    final record = repository.readActive();
    if (record == null) return _defaultTheme;

    final found = ThemeRegistry.find(record.id, installed);
    if (found != null) return found;

    // 持久化里带着 bundle(非内置主题),就地解析一次 —— 用于
    // 「已安装列表损坏但激活主题本身还在」的容错。
    //
    // id 必须用记录里的 `record.id`,不能听 bundle 自称的 —— 与
    // [InstalledThemeRecord.toTheme] 同一条规则:外部 bundle 的 id 是不可信的,
    // 放行会让下一轮 merge 把激活主题认成内置主题而丢掉。
    final bundle = record.bundle;
    if (bundle != null) {
      try {
        return TokenAppTheme(
          tokens: NoraThemeTokens.fromJson(bundle).copyWith(id: record.id),
          source: AppThemeSource.local,
        );
      } on Object {
        // 落到下面的默认主题。
      }
    }
    return _defaultTheme;
  }

  /// 内置默认主题(注册表首个),所有回退路径的最终落点。
  AppTheme get _defaultTheme =>
      ThemeRegistry.builtin.firstWhere((t) => t.id == ThemeRegistry.defaultId);

  /// 激活一个已安装 / 内置主题。
  ///
  /// 主题不存在时只设置 [ThemeState.error] 而不改变当前外观 ——
  /// 「切换失败」不该表现为「界面变成了另一套东西」。
  Future<void> activate(String id) async {
    if (_replacingRemote) return;
    final epoch = ++_activationEpoch;
    final target = ThemeRegistry.find(id, state.installed);
    if (target == null) {
      state = state.copyWith(error: '主题不存在: $id');
      return;
    }
    if (target.source == AppThemeSource.remote) {
      final metadata = _remoteMetadata[target.id];
      if (metadata == null) {
        state = state.copyWith(error: '旧版主题需要从后端重新下载安装');
        return;
      }
      try {
        await ref.read(remoteThemeAccessProvider).validate(metadata);
        await _writeInstalled(state.installed);
      } catch (_) {
        if (!_disposed) state = state.copyWith(error: '主题授权不可用，请连接原后端');
        return;
      }
      if (_disposed || epoch != _activationEpoch) return;
    }
    if (target.id == state.active.id) return;

    // 先切状态再落盘,保证用户看到即时反馈;写失败不回收外观,
    // 只上报错误(下次冷启动会回到持久化里的主题)。
    state = state.copyWith(active: target, isTransitioning: true, error: null);

    // 加载主题包资源(字体等);内置主题通常没有包,失败不阻塞切换。
    try {
      await ref
          .read(themePackageManagerProvider.notifier)
          .loadInstalledTheme(target.id);
    } catch (e) {
      debugPrint(
        '⚠️ Failed to load theme package resources for ${target.id}: $e',
      );
    }

    try {
      await ref
          .read(themeRepositoryProvider)
          .writeActive(id: target.id, bundle: _bundleFor(target));
      state = state.copyWith(isTransitioning: false);
    } on Object catch (e) {
      state = state.copyWith(isTransitioning: false, error: '主题保存失败:$e');
    }
  }

  /// 内置主题不需要 bundle;已安装主题必须带,否则重启后找不到。
  Map<String, dynamic>? _bundleFor(AppTheme theme) =>
      theme.source == AppThemeSource.builtin ? null : theme.tokens.toJson();

  /// 从主题包文本安装。失败时抛出 [NoraThemeBundleException],
  /// 由调用方(设置页)转成可读提示。
  Future<AppTheme> install(
    String rawBundle, {
    AppThemeSource source = AppThemeSource.local,
  }) async {
    final theme = ThemeBundleCodec.parse(rawBundle, source: source);

    // 先提交状态,再落盘 —— 与 [activate] 同一条规则。
    //
    // 两个并发安装(用户在两次选择器之间连点)若都在 await 之前读 state、
    // await 之后再写,就会各自基于同一份旧列表算出 next,后写的那份把先装的
    // 那套从内存和磁盘上一起抹掉。这里同步提交,第二次安装读到的是第一次的
    // 结果。写失败时不回滚:主题已经装上了,回收列表只会让用户看到「装完
    // 消失了」,错误交给 [ThemeState.error] 与持久化错误通道上报。
    return _installTheme(theme);
  }

  /// 安装带资源的 `.noratheme` ZIP 包。
  Future<AppTheme> installPackage(
    Uint8List bytes, {
    AppThemeSource source = AppThemeSource.local,
  }) async {
    if (_replacingRemote) throw StateError('主题升级正在保存，请稍后重试');
    if (source != AppThemeSource.local && source != AppThemeSource.onlineLink) {
      throw ArgumentError.value(source, 'source', '必须是本地或在线链接来源');
    }
    final manifest = ThemePackageLoader.readManifestFromBytes(bytes);
    if (ThemeRegistry.isBuiltin(manifest.id)) {
      throw NoraThemeBundleException('id 与内置主题冲突', detail: manifest.id);
    }
    final package = await ref
        .read(themePackageManagerProvider.notifier)
        .installThemeFromBytes(bytes, manifest.id);
    if (package == null) throw const FormatException('主题包安装失败');
    final theme = TokenAppTheme(
      tokens: package.tokens.copyWith(id: manifest.id, name: manifest.name),
      source: source,
      customDescription: manifest.description,
    );
    return _installTheme(theme);
  }

  /// 各安装入口的共同收尾:同 id 覆盖、提交状态,再整体写盘。
  Future<AppTheme> _installTheme(AppTheme theme) async {
    if (_replacingRemote) throw StateError('主题升级正在保存，请稍后重试');
    final next = [...state.installed.where((t) => t.id != theme.id), theme];
    state = state.copyWith(installed: next, error: null);
    await _writeInstalled(next);
    return theme;
  }

  /// 安装来自后端的远程主题:先校验授权元数据与连接代际,再写入
  /// 授权表、安装列表与持久化。
  Future<AppTheme> installRemote(
    NoraThemeTokens tokens,
    Map<String, dynamic> metadata,
  ) async {
    final grant = Map<String, dynamic>.from(metadata);
    final access = ref.read(remoteThemeAccessProvider);
    final generation = access.cloud.generation;
    if (grant['generation'] != generation ||
        access.cloud.base.toString() != grant['base']) {
      throw StateError('后端连接已改变，请重新下载');
    }
    await access.validate(grant);
    access.cloud.checkGeneration(generation);
    if (_replacingRemote) throw StateError('主题升级正在保存，请稍后重试');
    final theme = TokenAppTheme(tokens: tokens, source: AppThemeSource.remote);
    _remoteMetadata[theme.id] = grant;
    final next = [...state.installed.where((x) => x.id != theme.id), theme];
    await _writeInstalled(next);
    if (!_disposed) state = state.copyWith(installed: next, error: null);
    return theme;
  }

  /// 新资源已用新版本 id 单独加载;先把新旧两条记录一起提交落盘,
  /// 再释放旧资源——任何一步提交失败都保留旧资源。
  Future<AppTheme> replaceRemote(
    String installedId,
    NoraThemeTokens tokens,
    Map<String, dynamic> metadata,
  ) async {
    if (_replacingRemote) throw StateError('主题升级正在保存，请稍后重试');
    final original = state.installed
        .where((t) => t.id == installedId)
        .firstOrNull;
    final previous = _remoteMetadata[installedId];
    if (original?.source != AppThemeSource.remote ||
        previous == null ||
        tokens.id == installedId ||
        [
          'base',
          'instanceId',
          'serverThemeId',
        ].any((key) => previous[key] != metadata[key])) {
      throw StateError('已安装主题已改变，请重新检查更新');
    }
    final grant = Map<String, dynamic>.from(metadata);
    final access = ref.read(remoteThemeAccessProvider);
    final generation = access.cloud.generation;
    // 校验控制器未销毁、后端连接与授权代际仍未变化;变化即抛出。
    void check() {
      if (_disposed ||
          grant['generation'] != generation ||
          access.cloud.base.toString() != grant['base']) {
        throw StateError('后端连接已改变，请重新检查更新');
      }
      access.cloud.checkGeneration(generation);
    }

    check();
    await access.validate(grant);
    check();
    if (!state.installed.contains(original) || _replacingRemote) {
      throw StateError('已安装主题已改变，请重新检查更新');
    }
    _replacingRemote = true;
    ++_activationEpoch;
    final upgraded = TokenAppTheme(
      tokens: tokens,
      source: AppThemeSource.remote,
    );
    final next = [
      for (final theme in state.installed)
        if (theme.id == installedId)
          upgraded
        else if (theme.id != upgraded.id)
          theme,
    ];
    final wasActive = state.active.id == installedId;
    try {
      await ref
          .read(themeRepositoryProvider)
          .replaceRemote(
            installed: [
              for (final theme in next)
                InstalledThemeRecord(
                  id: theme.id,
                  source: theme.source,
                  bundle: theme.tokens.toJson(),
                  remoteMetadata: theme.id == upgraded.id
                      ? grant
                      : _remoteMetadata[theme.id],
                ),
            ],
            active: wasActive ? upgraded : null,
            check: check,
          );
      _remoteMetadata.remove(installedId);
      _remoteMetadata[upgraded.id] = grant;
      if (!_disposed) {
        state = state.copyWith(
          installed: next,
          active: wasActive ? upgraded : null,
          isTransitioning: false,
          error: null,
        );
      }
    } finally {
      _replacingRemote = false;
    }
    // 旧资源清理失败不能把已提交的升级当成升级失败,只单独上报。
    final cleanupError = await ref
        .read(themePackageManagerProvider.notifier)
        .removeTheme(installedId);
    if (!_disposed && cleanupError != null) {
      state = state.copyWith(error: '主题已升级，旧版资源清理失败');
    }
    return upgraded;
  }

  /// 复核当前激活的远程主题授权;授权失效时恢复默认外观并提示。
  Future<void> _validateActiveRemote() async {
    if (_disposed ||
        _replacingRemote ||
        state.active.source != AppThemeSource.remote) {
      return;
    }
    final id = state.active.id;
    final metadata = _remoteMetadata[id];
    try {
      if (metadata == null) throw StateError('主题缺少服务端授权');
      await ref.read(remoteThemeAccessProvider).validate(metadata);
      if (!_disposed) await _writeInstalled(state.installed);
    } catch (_) {
      if (!_disposed && state.active.id == id) {
        await resetToDefault();
        if (!_disposed) state = state.copyWith(error: '后端主题授权不可用，已恢复默认外观');
      }
    }
  }

  /// 把已安装列表整体写回持久化。
  Future<void> _writeInstalled(List<AppTheme> themes) =>
      ref.read(themeRepositoryProvider).writeInstalled([
        for (final t in themes)
          InstalledThemeRecord(
            id: t.id,
            source: t.source,
            bundle: t.tokens.toJson(),
            remoteMetadata: _remoteMetadata[t.id],
          ),
      ]);

  /// 卸载一个已安装主题。卸载当前激活主题时自动回退到内置默认。
  Future<void> uninstall(String id) async {
    if (_replacingRemote) return;
    if (ThemeRegistry.isBuiltin(id)) {
      state = state.copyWith(error: '内置主题无法卸载');
      return;
    }
    final next = [
      for (final t in state.installed)
        if (t.id != id) t,
    ];
    if (next.length == state.installed.length) return;

    // 同 [install]:先提交状态再落盘,避免与并发安装互相覆盖。
    // 先摘掉这一条再激活默认主题,否则 activate 会在还带着待卸载主题的
    // 列表里查找 defaultId(能找到,但顺序上更易读)。
    state = state.copyWith(installed: next, error: null);
    _remoteMetadata.remove(id);
    await _writeInstalled(next);

    final packageError = await ref
        .read(themePackageManagerProvider.notifier)
        .removeTheme(id);
    if (packageError != null && !_disposed) {
      state = state.copyWith(error: packageError);
    }

    if (state.active.id == id) {
      await activate(ThemeRegistry.defaultId);
    }
  }

  /// 「恢复默认外观」= 激活内置默认主题。
  Future<void> resetToDefault() => activate(ThemeRegistry.defaultId);

  /// 清除一次性错误提示。
  void clearError() {
    if (state.error != null) state = state.copyWith(error: null);
  }
}

/// 主题控制器 provider:主题页面的唯一状态入口。
final themeControllerProvider =
    NotifierProvider.autoDispose<ThemeController, ThemeState>(
      ThemeController.new,
    );

/// 当前生效的主题。`app.dart` 只 watch 这一个 provider。
final activeThemeProvider = Provider.autoDispose<AppTheme>(
  (ref) => ref.watch(themeControllerProvider).active,
);

/// 主题商店列表(内置 + 已安装)。
final themeCatalogProvider = Provider.autoDispose<List<AppTheme>>(
  (ref) => ref.watch(themeControllerProvider).catalog,
);

/// 是否正在切换主题,用于过渡动画。
final themeTransitioningProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(themeControllerProvider).isTransitioning,
);
