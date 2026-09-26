import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/app/theme_mode_controller.dart';
import 'package:noramusic/core/debug/debug_overlay.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/routing/app_router.dart';

typedef AppContainerFactory = AppContainer Function();

class NoraMusicApp extends StatefulWidget {
  const NoraMusicApp({
    super.key,
    required this.createContainer,
    this.onStartupError,
  });

  final AppContainerFactory createContainer;
  final void Function(Object error, StackTrace stack)? onStartupError;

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
      child: _ThemedApp(router: _router!, logger: container.logger),
    );
  }
}

class _ThemedApp extends ConsumerWidget {
  const _ThemedApp({required this.router, required this.logger});

  final GoRouter router;
  final AppLogger logger;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'NoraMusic',
      debugShowCheckedModeBanner: false,
      theme: NoraTheme.light,
      darkTheme: NoraTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      routerConfig: router,
      builder: kDebugMode
          ? (context, child) => DebugOverlay(
              logger: logger,
              router: router,
              child: child ?? const SizedBox.shrink(),
            )
          : null,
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
