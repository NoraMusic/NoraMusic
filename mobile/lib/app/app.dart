import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/discover/presentation/discover_page.dart';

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

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    try {
      _container = widget.createContainer();
    } catch (error, stack) {
      _container = null;
      widget.onStartupError?.call(error, stack);
    }
  }

  void _retry() {
    setState(_start);
  }

  @override
  Widget build(BuildContext context) {
    final container = _container;
    return MaterialApp(
      title: 'NoraMusic',
      debugShowCheckedModeBanner: false,
      theme: NoraTheme.light,
      darkTheme: NoraTheme.dark,
      themeMode: ThemeMode.system,
      home: container == null
          ? _StartupFailurePage(onRetry: _retry)
          : ProviderScope(
              overrides: [appContainerProvider.overrideWithValue(container)],
              child: const DiscoverPage(),
            ),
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
