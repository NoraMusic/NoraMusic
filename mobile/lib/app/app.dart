import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/core/debug/logarte_debug.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/tokens/color_tokens.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/theme_mode_controller.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/core/services/download_progress.dart';
import 'package:noramusic/designsystem/download_progress_panel.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/data/services/update_repository.dart';
import 'package:noramusic/features/update/application/update_prompt_controller.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/permission_onboarding.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_state.dart';
import 'package:noramusic/features/sources/presentation/source_update_dialog.dart';

/// 按需创建 [AppContainer] 的工厂类型，便于根组件与测试替换依赖容器。
typedef AppContainerFactory = AppContainer Function();

/// 应用根组件：先创建依赖容器与路由，成功后挂载主题化应用；启动失败时展示可重试的错误页。
class NoraMusicApp extends StatefulWidget {
  /// [enableDebugConsole] 为 true 且处于 debug 模式时，叠加 Logarte 调试控制台。
  const NoraMusicApp({
    super.key,
    required this.createContainer,
    this.onStartupError,
    this.enableDebugConsole = false,
  });

  final AppContainerFactory createContainer;
  final void Function(Object error, StackTrace stack)? onStartupError;
  final bool enableDebugConsole;

  /// 创建持有容器与路由的 State。
  @override
  State<NoraMusicApp> createState() => _NoraMusicAppState();
}

/// 管理应用容器与路由的生命周期，并在启动失败时回退到重试页。
class _NoraMusicAppState extends State<NoraMusicApp> {
  AppContainer? _container;
  GoRouter? _router;
  GlobalKey<NavigatorState>? _rootNavigatorKey;

  /// 启动时同步构建容器与路由。
  @override
  void initState() {
    super.initState();
    // 提高内存图片缓存上限（默认 100MB 在高分屏双 Tab 封面场景下容易被 LRU 淘汰），
    // 减少「发现 ↔ 我的」切换时触发不必要的磁盘重解码。
    final imageCache = PaintingBinding.instance.imageCache;
    const minCacheBytes = 200 << 20;
    if (imageCache.maximumSizeBytes < minCacheBytes) {
      imageCache.maximumSizeBytes = minCacheBytes;
    }
    _start();
  }

  /// 构建根导航 key、应用容器与路由；异常时清空半成品状态并回调启动失败。
  void _start() {
    try {
      final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
      _container = widget.createContainer();
      _router = AppRouter.create(navigatorKey: rootNavigatorKey);
      _rootNavigatorKey = rootNavigatorKey;
    } catch (error, stack) {
      _container = null;
      _router?.dispose();
      _router = null;
      _rootNavigatorKey = null;
      widget.onStartupError?.call(error, stack);
    }
  }

  /// 释放旧路由后重建容器与路由，用于启动失败后的重试。
  void _retry() {
    _router?.dispose();
    _router = null;
    setState(_start);
  }

  /// 销毁时释放路由资源。
  @override
  void dispose() {
    _router?.dispose();
    super.dispose();
  }

  /// 容器可用时挂载 ProviderScope 与主题化应用，否则展示启动失败页。
  @override
  Widget build(BuildContext context) {
    final container = _container;
    if (container == null) {
      return MaterialApp(
        title: 'NoraMusic',
        debugShowCheckedModeBanner: false,
        scrollBehavior: const _NoraScrollBehavior(),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        // 启动失败页也要用正式主题。这里不能 watch provider(容器还没建起来),
        // 所以直接取内置默认主题 —— 它是同步可用的,不依赖任何异步初始化。
        theme: buildThemeData(noraLightTokens),
        home: _StartupFailurePage(onRetry: _retry),
      );
    }
    return ProviderScope(
      overrides: [appContainerProvider.overrideWithValue(container)],
      child: _ThemedApp(
        router: _router!,
        navigatorKey: _rootNavigatorKey!,
        enableDebugConsole: widget.enableDebugConsole,
      ),
    );
  }
}

/// 主题化应用主体：根据外观设置构建浅色/深色主题，挂载路由与全局浮层宿主。
class _ThemedApp extends ConsumerStatefulWidget {
  const _ThemedApp({
    required this.router,
    required this.navigatorKey,
    required this.enableDebugConsole,
  });

  final GoRouter router;
  final GlobalKey<NavigatorState> navigatorKey;
  final bool enableDebugConsole;

  /// 创建主题应用 State。
  @override
  ConsumerState<_ThemedApp> createState() => _ThemedAppState();
}

/// 监听外观与主题模式，组装 MaterialApp.router 及更新提示、Agent 浮层、调试控制台宿主。
class _ThemedAppState extends ConsumerState<_ThemedApp> {
  /// 根据当前生效主题构建浅色与深色两套 ThemeData，并按主题模式交给路由应用选择。
  @override
  Widget build(BuildContext context) {
    // 支持浅色/深色/跟随系统三种主题模式。
    // 浅色和深色主题分别构建，由 MaterialApp.router 根据 themeMode 选择。
    final theme = ref.watch(appearanceEffectiveThemeProvider);
    final themeMode = ref.watch(themeModeControllerProvider);

    // 构建浅色主题
    final lightTheme = theme.tokens.brightness == Brightness.light
        ? theme.build()
        : buildThemeData(theme.tokens.copyWith(brightness: Brightness.light));

    // 构建深色主题
    final darkTheme = theme.tokens.brightness == Brightness.dark
        ? theme.build()
        : buildThemeData(_deriveDarkTokens(theme.tokens));

    return MaterialApp.router(
      title: 'NoraMusic',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _NoraScrollBehavior(),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeMode,
      routerConfig: widget.router,
      builder: (context, child) {
        final page = child ?? const SizedBox.shrink();
        final hosted = isIOS
            ? page
            : _UpdatePromptHost(
                navigatorKey: widget.navigatorKey,
                child: page,
              );
        return Consumer(
          builder: (context, ref, child) {
            final frostedGlass = ref.watch(
              settingsProvider.select((s) => s.frostedGlass),
            );
            final fontScale = ref.watch(
              settingsProvider.select((s) => s.fontScale),
            );
            Widget content = NoraGlassEffectsScope(
              enabled: frostedGlass,
              child: child!,
            );
            if ((fontScale - 1.0).abs() > 0.001) {
              final media = MediaQuery.of(context);
              content = MediaQuery(
                data: media.copyWith(
                  textScaler: _ScaledTextScaler(media.textScaler, fontScale),
                ),
                child: content,
              );
            }
            return content;
          },
          child: NoraShimmerScope(
            child: !isIOS && kDebugMode && widget.enableDebugConsole
                ? _LogarteHost(child: hosted)
                : hosted,
          ),
        );
      },
    );
  }

  /// 从浅色 token 派生深色 token。
  /// 当用户选择的主题是浅色主题时，自动为其生成深色变体。
  NoraThemeTokens _deriveDarkTokens(NoraThemeTokens light) {
    return light.copyWith(
      brightness: Brightness.dark,
      colors: NoraColorTokens(
        canvas: const Color(0xFF0A0D12),
        canvasElevated: const Color(0xFF0F131C),
        surface: const Color(0xFF161D2B),
        surfaceVariant: const Color(0xFF1A2230),
        surfaceSunken: const Color(0xFF05070C),
        hairline: const Color(0x1FFFFFFF),
        hairlineStrong: const Color(0x33FFFFFF),
        textPrimary: const Color(0xFFF7F6F3),
        textSecondary: const Color(0xFFD4D6DB),
        textTertiary: const Color(0xFFA8ABB3),
        textOnAccent: const Color(0xFFFFFFFF),
        accent: light.colors.accent,
        accentPress: light.colors.accentPress,
        accentSubtle: light.colors.accentSubtle,
        success: const Color(0xFF2AB66A),
        successSubtle: const Color(0x1A2AB66A),
        warning: const Color(0xFFE09028),
        warningSubtle: const Color(0x1AE09028),
        danger: const Color(0xFFE55555),
        dangerSubtle: const Color(0x1AE55555),
        scrim: const Color(0xBF000000),
        shadow: const Color(0x3F000000),
        currentPlaying: light.colors.currentPlaying,
        rankFirst: light.colors.rankFirst,
        rankSecond: light.colors.rankSecond,
        rankThird: light.colors.rankThird,
        favorite: light.colors.favorite,
      ),
      player: NoraPlayerTokens(
        backgroundOverlayOpacity: 0.55,
        // 复制其他 player token 参数
        coverRadius: light.player.coverRadius,
        coverMaxInset: light.player.coverMaxInset,
        coverSize: light.player.coverSize,
        titleGap: light.player.titleGap,
        controlGap: light.player.controlGap,
        playButtonSize: light.player.playButtonSize,
        sideButtonSize: light.player.sideButtonSize,
        playIconSize: light.player.playIconSize,
        sideIconSize: light.player.sideIconSize,
        progressThickness: light.player.progressThickness,
        thumbSize: light.player.thumbSize,
        backdropOpacity: light.player.backdropOpacity,
        backdropBlurSigma: light.player.backdropBlurSigma,
        playButtonShadowBlur: light.player.playButtonShadowBlur,
        playButtonShadowOffsetY: light.player.playButtonShadowOffsetY,
        playButtonShadowOpacity: light.player.playButtonShadowOpacity,
        topBarHeight: light.player.topBarHeight,
        topBarPaddingH: light.player.topBarPaddingH,
        topBarPaddingTop: light.player.topBarPaddingTop,
        topBarPaddingBottom: light.player.topBarPaddingBottom,
        backgroundBlurIntensity: light.player.backgroundBlurIntensity,
        darkBackgroundBase: light.player.darkBackgroundBase,
        lightBackgroundBase: light.player.lightBackgroundBase,
        haloEnabled: light.player.haloEnabled,
        haloDuration: light.player.haloDuration,
        haloBlur: light.player.haloBlur,
        haloOpacity: light.player.haloOpacity,
        haloSize: light.player.haloSize,
        breathEnabled: light.player.breathEnabled,
        breathDuration: light.player.breathDuration,
        breathScale: light.player.breathScale,
        coverBorderRadius: light.player.coverBorderRadius,
        coverShadowBlur: light.player.coverShadowBlur,
        coverShadowOpacity: light.player.coverShadowOpacity,
        lyricsBackgroundBlur: light.player.lyricsBackgroundBlur,
        lyricsDarkOverlayStart: light.player.lyricsDarkOverlayStart,
        lyricsDarkOverlayEnd: light.player.lyricsDarkOverlayEnd,
        lyricsLightOverlayStart: light.player.lyricsLightOverlayStart,
        lyricsLightOverlayEnd: light.player.lyricsLightOverlayEnd,
        lyricsTopBarHeight: light.player.lyricsTopBarHeight,
        lyricsTopButtonSize: light.player.lyricsTopButtonSize,
        lyricsTopButtonMargin: light.player.lyricsTopButtonMargin,
        lyricsTopButtonIconSize: light.player.lyricsTopButtonIconSize,
        lyricsTitleFontSize: light.player.lyricsTitleFontSize,
        lyricsFontSizeSmall: light.player.lyricsFontSizeSmall,
        lyricsFontSizeMedium: light.player.lyricsFontSizeMedium,
        lyricsFontSizeLarge: light.player.lyricsFontSizeLarge,
        scene: light.player.scene,
      ),
    );
  }
}

/// 更新提示宿主：首帧后执行权限引导与版本检查，并维持前台周期性轮询。
class _UpdatePromptHost extends ConsumerStatefulWidget {
  const _UpdatePromptHost({required this.child, required this.navigatorKey});

  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;

  /// 创建更新提示宿主 State。
  @override
  ConsumerState<_UpdatePromptHost> createState() => _UpdatePromptHostState();
}

/// 负责更新检查的触发时机、弹窗确认以及在线下载安装流程。
class _UpdatePromptHostState extends ConsumerState<_UpdatePromptHost>
    with WidgetsBindingObserver {
  Timer? _pollTimer;
  DateTime? _lastCheckedAt;
  bool _startupFinished = false;
  bool _promptActive = false;
  bool _sourceUpdateActive = false;

  /// 注册生命周期监听，并在首帧后启动开机提示流程。
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_runStartupPrompts());
    });
  }

  /// 注销监听并停止更新轮询定时器。
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  /// 应用启动流程完成后，回到前台时立即补一次更新检查。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _startupFinished) {
      unawaited(_checkForUpdateIfDue(force: true));
    }
  }

  /// 依次执行权限引导与更新检查，完成后启动 15 分钟周期的更新轮询。
  Future<void> _runStartupPrompts() async {
    try {
      final navigatorContext = await _navigatorContext();
      if (!mounted || navigatorContext == null || !navigatorContext.mounted) {
        return;
      }
      await maybeShowPermissionOnboarding(
        navigatorContext,
        persistence: ref.read(libraryPersistenceProvider),
      );
      if (mounted) await _checkForUpdateIfDue(force: true);
    } finally {
      _startupFinished = true;
      if (mounted) {
        _pollTimer ??= Timer.periodic(
          const Duration(minutes: 15),
          (_) => unawaited(_checkForUpdateIfDue()),
        );
      }
    }
  }

  /// 等待根 Navigator 的上下文可用，最多快速重试 5 次。
  Future<BuildContext?> _navigatorContext() async {
    for (var attempt = 0; attempt < 5; attempt++) {
      final navigatorContext = widget.navigatorKey.currentState?.context;
      if (navigatorContext != null) return navigatorContext;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return null;
  }

  /// 距上次检查不足 15 分钟且非强制时跳过；已有弹窗在展示时不重入。
  Future<void> _checkForUpdateIfDue({bool force = false}) async {
    if (_promptActive) return;
    final now = DateTime.now();
    if (!force &&
        _lastCheckedAt != null &&
        now.difference(_lastCheckedAt!) < const Duration(minutes: 15)) {
      return;
    }
    _lastCheckedAt = now;
    _promptActive = true;
    try {
      await _checkForUpdate();
    } finally {
      _promptActive = false;
    }
  }

  /// 检查新版本并弹窗让用户选择「暂不更新」或「在线下载」。
  Future<void> _checkForUpdate() async {
    final controller = ref.read(updatePromptProvider);
    final release = await controller.check();
    if (!mounted || release == null) return;
    final navigatorContext = widget.navigatorKey.currentState?.context;
    if (navigatorContext == null || !navigatorContext.mounted) return;
    final version = release['version'] as String;
    final choice = await showDialog<String>(
      context: navigatorContext,
      barrierDismissible: false,
      builder: (dialogContext) => NoraGlassDialog(
        title: Text('发现新版本 v$version'),
        content: SingleChildScrollView(
          child: Text(
            (release['releaseNotes'] as String?)?.trim().isNotEmpty == true
                ? release['releaseNotes'] as String
                : '检测到新版本，在线下载后即可安装。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('ignore'),
            child: const Text('暂不更新'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('download'),
            child: const Text('在线下载'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice != 'download') {
      await controller.dismiss(version);
      return;
    }
    await _downloadAndInstall(controller, release);
  }

  /// 展示不可关闭的下载进度弹窗并下载安装包；失败时关闭弹窗并用 SnackBar 提示。
  Future<void> _downloadAndInstall(
    UpdatePromptController controller,
    Map<String, dynamic> release,
  ) async {
    final call = ServiceCall(
      timeout: UpdateRepository.downloadTimeoutFor(release['sizeBytes']),
    );
    final progress = ValueNotifier<DownloadProgress?>(null);
    final navigatorContext = widget.navigatorKey.currentState?.context;
    if (navigatorContext == null || !navigatorContext.mounted) {
      call.finish();
      progress.dispose();
      return;
    }
    unawaited(
      showDialog<void>(
        context: navigatorContext,
        barrierDismissible: false,
        builder: (dialogContext) => PopScope(
          canPop: false,
          child: NoraGlassDialog(
            content: ValueListenableBuilder<DownloadProgress?>(
              valueListenable: progress,
              builder: (_, value, _) => Row(
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(width: 20),
                  Expanded(
                    child: value == null
                        ? const Text('正在准备下载…')
                        : DownloadProgressPanel(progress: value),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    try {
      await controller.downloadAndInstall(
        release,
        call,
        onProgress: (value) => progress.value = value,
      );
      if (mounted) widget.navigatorKey.currentState?.pop();
    } catch (error) {
      if (mounted) {
        widget.navigatorKey.currentState?.pop();
        final navigatorContext = widget.navigatorKey.currentState?.context;
        if (navigatorContext == null || !navigatorContext.mounted) return;
        ScaffoldMessenger.of(navigatorContext)
            .showSnackBar(SnackBar(content: Text(failureText(error))));
      }
    } finally {
      call.finish();
      progress.dispose();
    }
  }

  /// 音源脚本上报新版本时自动弹出升级提示，避免与其它弹窗重入。
  Future<void> _showSourceUpdate(SourceUpdateNotice notice) async {
    if (_sourceUpdateActive) return;
    _sourceUpdateActive = true;
    try {
      final navigatorContext = await _navigatorContext();
      if (!mounted || navigatorContext == null || !navigatorContext.mounted) {
        return;
      }
      await showSourceUpdateDialog(
        context: navigatorContext,
        ref: ref,
        notice: notice,
      );
    } finally {
      _sourceUpdateActive = false;
    }
  }

  /// 宿主本身不渲染内容，监听激活音源的升级提示并直接返回子树。
  @override
  Widget build(BuildContext context) {
    ref.listen<SourceUpdateNotice?>(
      sourceManagerProvider.select((state) => state.pendingUpdatePrompt),
      (previous, next) {
        if (next == null) return;
        if (previous?.scriptId == next.scriptId &&
            previous?.log == next.log &&
            previous?.updateUrl == next.updateUrl) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_showSourceUpdate(next));
        });
      },
    );
    return widget.child;
  }
}

/// debug 模式下用 Overlay 承载应用内容，让 Logarte 调试控制台可以悬浮在最上层。
class _LogarteHost extends StatefulWidget {
  const _LogarteHost({required this.child});

  final Widget child;

  /// 创建调试控制台挂载 State。
  @override
  State<_LogarteHost> createState() => _LogarteHostState();
}

/// 提供单一 OverlayEntry 作为 Logarte 面板的挂载容器。
class _LogarteHostState extends State<_LogarteHost> {
  /// 构建承载调试面板与应用内容的 Overlay。
  @override
  Widget build(BuildContext context) {
    return Overlay(
      initialEntries: [
        OverlayEntry(builder: (_) => _LogarteAttachment(child: widget.child)),
      ],
    );
  }
}

/// 在树挂载后将 Logarte 调试面板附加到当前上下文，卸载时分离。
class _LogarteAttachment extends StatefulWidget {
  const _LogarteAttachment({required this.child});

  final Widget child;

  /// 创建 Logarte 附加 State。
  @override
  State<_LogarteAttachment> createState() => _LogarteAttachmentState();
}

/// 负责 Logarte 面板的附着与分离时机。
class _LogarteAttachmentState extends State<_LogarteAttachment> {
  /// 首帧后把调试面板附加到当前 Overlay 上下文。
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) noraLogarte.attach(context: context, visible: true);
    });
  }

  /// 移除悬浮的调试面板。
  @override
  void dispose() {
    noraLogarte.detachOverlay();
    super.dispose();
  }

  /// 仅透传子树，不承担视觉职责。
  @override
  Widget build(BuildContext context) => widget.child;
}

/// 启动失败页：容器无法构建时用错误状态提示用户重试。
class _StartupFailurePage extends StatelessWidget {
  const _StartupFailurePage({required this.onRetry});

  final VoidCallback onRetry;

  /// 展示启动失败的错误态与重试入口。
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('NoraMusic')),
      body: ErrorState(
        title: '启动失败',
        description: '应用暂时无法启动，请重试。',
        actionLabel: '重试',
        onAction: onRetry,
      ),
    );
  }
}

/// 全局滚动行为：关闭会隔离 BackdropFilter 合成层的 Android 拉伸越界效果，
/// 改用纯几何位移的 iOS 风格弹性回弹物理。
class _NoraScrollBehavior extends MaterialScrollBehavior {
  const _NoraScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(decelerationRate: ScrollDecelerationRate.normal);
}

/// 在系统原有 [TextScaler] 基础上叠乘应用内字号偏好，保留系统辅助功能缩放。
class _ScaledTextScaler extends TextScaler {
  const _ScaledTextScaler(this.base, this.multiplier);

  final TextScaler base;
  final double multiplier;

  @override
  double scale(double fontSize) => base.scale(fontSize) * multiplier;

  @override
  double get textScaleFactor => base.scale(14.0) / 14.0 * multiplier;

  @override
  bool operator ==(Object other) =>
      other is _ScaledTextScaler &&
      other.base == base &&
      other.multiplier == multiplier;

  @override
  int get hashCode => Object.hash(base, multiplier);
}
