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
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/theme_store/application/theme_store_controller.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/update_repository.dart';
import 'package:noramusic/features/update/application/update_prompt_controller.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/permission_onboarding.dart';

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
  void initState() {
    super.initState();
    // 在应用启动后检查并更新主题
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkThemeUpdates();
    });
  }

  Future<void> _checkThemeUpdates() async {
    try {
      // 等待主题商店初始化完成
      await Future.delayed(const Duration(seconds: 1));
      final controller = ref.read(themeStoreControllerProvider.notifier);
      await controller.checkAndUpdateInstalledThemes();
    } catch (e) {
      debugPrint('Theme update check failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    // 本应用只有一套浅色主题,所以不接 darkTheme / themeMode —— 系统深色
    // 切换不在本期范围内。换主题 = 换 activeTheme,页面代码零改动。
    final theme = ref.watch(activeThemeProvider);
    final themeData = theme.build();

    return AnimatedTheme(
      data: themeData,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      child: MaterialApp.router(
        title: 'NoraMusic',
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        theme: themeData,
        routerConfig: widget.router,
        builder: (context, child) {
          final content = _UpdatePromptHost(
            navigatorKey: widget.navigatorKey,
            child: child ?? const SizedBox.shrink(),
          );
          return kDebugMode && widget.enableDebugConsole
              ? _LogarteHost(child: content)
              : content;
        },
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
    final navigatorContext = widget.navigatorKey.currentState?.context;
    if (navigatorContext == null || !navigatorContext.mounted) {
      call.finish();
      return;
    }
    unawaited(
      showDialog<void>(
        context: navigatorContext,
        barrierDismissible: false,
        builder: (dialogContext) => const PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 20),
                Expanded(child: Text('正在下载更新，请稍候…')),
              ],
            ),
          ),
        ),
      ),
    );
    try {
      await controller.downloadAndInstall(release, call);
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
