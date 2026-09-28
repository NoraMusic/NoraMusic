import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/app/theme_mode_controller.dart';
import 'package:noramusic/app/theme_manager.dart';
import 'package:noramusic/core/debug/logarte_debug.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/routing/app_router.dart';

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

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    try {
      _container = widget.createContainer();
      _router = AppRouter.create();
    } catch (error, stack) {
      _container = null;
      _router?.dispose();
      _router = null;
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
        theme: NoraTheme.light,
        darkTheme: NoraTheme.dark,
        themeMode: ThemeMode.dark,
        home: _StartupFailurePage(onRetry: _retry),
      );
    }
    return ProviderScope(
      overrides: [appContainerProvider.overrideWithValue(container)],
      child: _ThemedApp(
        router: _router!,
        enableDebugConsole: widget.enableDebugConsole,
      ),
    );
  }
}

class _ThemedApp extends ConsumerWidget {
  const _ThemedApp({required this.router, required this.enableDebugConsole});

  final GoRouter router;
  final bool enableDebugConsole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeConfig = ref.watch(currentThemeConfigProvider);
    final themeMode = ref.watch(themeModeProvider);

    // 根据主题配置构建ThemeData
    final lightTheme = NoraTheme.buildFromConfig(
      Brightness.light,
      accentColors: [
        themeConfig.colors.primary.first,
        themeConfig.colors.secondary.first,
      ],
      backgroundGradient: themeConfig.colors.backgroundLight,
    );

    final darkTheme = NoraTheme.buildFromConfig(
      Brightness.dark,
      accentColors: [
        themeConfig.colors.primary.last,
        themeConfig.colors.secondary.last,
      ],
      backgroundGradient: themeConfig.colors.backgroundDark,
    );

    return AnimatedTheme(
      data: themeMode == ThemeMode.dark ? darkTheme : lightTheme,
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOutCubic,
      child: MaterialApp.router(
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
        routerConfig: router,
        builder: kDebugMode && enableDebugConsole
            ? (context, child) =>
                  _LogarteHost(child: child ?? const SizedBox.shrink())
            : null,
      ),
    );
  }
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
