import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/app/theme_mode_controller.dart';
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
    return MaterialApp.router(
      title: 'NoraMusic',
      debugShowCheckedModeBanner: false,
      theme: NoraTheme.light,
      darkTheme: NoraTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      routerConfig: router,
      builder: kDebugMode && enableDebugConsole
          ? (context, child) => _LogarteHost(
              router: router,
              child: child ?? const SizedBox.shrink(),
            )
          : null,
    );
  }
}

class _LogarteHost extends StatefulWidget {
  const _LogarteHost({required this.child, required this.router});

  final Widget child;
  final GoRouter router;

  @override
  State<_LogarteHost> createState() => _LogarteHostState();
}

class _LogarteHostState extends State<_LogarteHost> {
  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 96,
          right: 16,
          child: Material(
            color: Colors.transparent,
            child: Semantics(
              button: true,
              label: '打开调试工作台',
              child: InkWell(
                onTap: () {
                  final navigatorContext =
                      widget.router.routerDelegate.navigatorKey.currentContext;
                  if (navigatorContext != null) {
                    noraLogarte.openConsole(navigatorContext);
                  }
                },
                borderRadius: BorderRadius.circular(16),
                child: Ink(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: const Color(0xFF03A9F4),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x55000000),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.terminal,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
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
