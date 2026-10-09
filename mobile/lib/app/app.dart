import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/core/debug/logarte_debug.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/tokens/color_tokens.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/theme_mode_controller.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/core/services/download_progress.dart';
import 'package:noramusic/designsystem/download_progress_panel.dart';
import 'package:noramusic/data/services/update_repository.dart';
import 'package:noramusic/features/update/application/update_prompt_controller.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/permission_onboarding.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/features/agent/presentation/agent_overlay.dart';

typedef AppContainerFactory = AppContainer Function();

class NoraMusicApp extends StatefulWidget {
  const NoraMusicApp({
    super.key,
    required this.createContainer,
    this.onStartupError,
    this.enableDebugConsole = false,
  });

  final AppContainerFactory createContainer;
  final void Function(Object error, StackTrace stack)? onStartupError;
  final bool enableDebugConsole;

  @override
  State<NoraMusicApp> createState() => _NoraMusicAppState();
}

class _NoraMusicAppState extends State<NoraMusicApp> {
  AppContainer? _container;
  GoRouter? _router;
  GlobalKey<NavigatorState>? _rootNavigatorKey;

  @override
  void initState() {
    super.initState();
    _start();
  }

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

  void _retry() {
    _router?.dispose();
    _router = null;
    setState(_start);
  }

  @override
  void dispose() {
    _router?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final container = _container;
    if (container == null) {
      return MaterialApp(
        title: 'NoraMusic',
        debugShowCheckedModeBanner: false,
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

class _ThemedApp extends ConsumerStatefulWidget {
  const _ThemedApp({
    required this.router,
    required this.navigatorKey,
    required this.enableDebugConsole,
  });

  final GoRouter router;
  final GlobalKey<NavigatorState> navigatorKey;
  final bool enableDebugConsole;

  @override
  ConsumerState<_ThemedApp> createState() => _ThemedAppState();
}

class _ThemedAppState extends ConsumerState<_ThemedApp> {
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
        final content = _UpdatePromptHost(
          navigatorKey: widget.navigatorKey,
          child: child ?? const SizedBox.shrink(),
        );
        final hosted = AgentOverlayHost(router: widget.router, child: content);
        return kDebugMode && widget.enableDebugConsole
            ? _LogarteHost(child: hosted)
            : hosted;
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

class _UpdatePromptHost extends ConsumerStatefulWidget {
  const _UpdatePromptHost({required this.child, required this.navigatorKey});

  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  ConsumerState<_UpdatePromptHost> createState() => _UpdatePromptHostState();
}

class _UpdatePromptHostState extends ConsumerState<_UpdatePromptHost>
    with WidgetsBindingObserver {
  Timer? _pollTimer;
  DateTime? _lastCheckedAt;
  bool _startupFinished = false;
  bool _promptActive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_runStartupPrompts());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _startupFinished) {
      unawaited(_checkForUpdateIfDue(force: true));
    }
  }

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

  Future<BuildContext?> _navigatorContext() async {
    for (var attempt = 0; attempt < 5; attempt++) {
      final navigatorContext = widget.navigatorKey.currentState?.context;
      if (navigatorContext != null) return navigatorContext;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return null;
  }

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
      builder: (dialogContext) => AlertDialog(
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
          child: AlertDialog(
            content: ValueListenableBuilder<DownloadProgress?>(
              valueListenable: progress,
              builder: (_, value, __) => Row(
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

  @override
  Widget build(BuildContext context) => widget.child;
}

class _LogarteHost extends StatefulWidget {
  const _LogarteHost({required this.child});

  final Widget child;

  @override
  State<_LogarteHost> createState() => _LogarteHostState();
}

class _LogarteHostState extends State<_LogarteHost> {
  @override
  Widget build(BuildContext context) {
    return Overlay(
      initialEntries: [
        OverlayEntry(builder: (_) => _LogarteAttachment(child: widget.child)),
      ],
    );
  }
}

class _LogarteAttachment extends StatefulWidget {
  const _LogarteAttachment({required this.child});

  final Widget child;

  @override
  State<_LogarteAttachment> createState() => _LogarteAttachmentState();
}

class _LogarteAttachmentState extends State<_LogarteAttachment> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) noraLogarte.attach(context: context, visible: true);
    });
  }

  @override
  void dispose() {
    noraLogarte.detachOverlay();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _StartupFailurePage extends StatelessWidget {
  const _StartupFailurePage({required this.onRetry});

  final VoidCallback onRetry;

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
