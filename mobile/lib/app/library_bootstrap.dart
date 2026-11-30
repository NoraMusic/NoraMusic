import 'package:flutter/material.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/infrastructure/persistence/nora_database_connection.dart';
import 'package:noramusic/theme/legacy/theme_config_migration.dart';

/// 先把音乐库数据水合完成，再暴露给可变控制器，
/// 避免首个空帧用空库覆盖上一次进程留下的曲库数据。
class LibraryBootstrap extends StatefulWidget {
  /// 水合完成后通过 [builder] 把持久化实例交给下层应用。
  const LibraryBootstrap({super.key, required this.builder});
  final Widget Function(LibraryPersistence) builder;

  /// 创建负责加载与重试的音乐库引导 State。
  @override
  State<LibraryBootstrap> createState() => _LibraryBootstrapState();
}

/// 初始化曲库数据库并执行主题迁移；失败时保留原数据并提供重试入口。
class _LibraryBootstrapState extends State<LibraryBootstrap> {
  LibraryPersistence? _store;
  bool _failed = false;

  /// 首帧前开始加载曲库。
  @override
  void initState() {
    super.initState();
    _load();
  }

  /// 打开并初始化曲库数据库，随后迁移旧主题 key；任一步失败都释放实例并进入失败态。
  Future<void> _load() async {
    LibraryPersistence? opening;
    try {
      final downloadRoot = isIOS
          ? (await iosMusicDirectory('Downloads')).path
          : null;
      final store = opening = LibraryPersistence(
        CloudStore(openNoraDatabase('nora_library')),
        downloadRoot,
      );
      await store.initialize();
      // 主题迁移必须在第一帧之前完成,否则旧 key 里的选择会在启动瞬间
      // 表现为「没有主题」再被纠正,出现一次可看见的闪回。
      // 迁移失败不阻塞启动:新 key 缺失时 ThemeController 会回退默认主题。
      await migrateLegacyThemeKeys(store);
      if (!mounted) {
        store.dispose();
        return;
      }
      setState(() => _store = store);
    } catch (_) {
      opening?.dispose();
      if (mounted) setState(() => _failed = true);
    }
  }

  /// 卸载时释放数据库实例。
  @override
  void dispose() {
    _store?.dispose();
    super.dispose();
  }

  /// 加载成功渲染业务应用，否则展示进度或失败重试界面。
  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store != null) {
      return widget.builder(store);
    }
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: _failed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('本地音乐库读取失败，原有数据未被覆盖'),
                    TextButton(
                      onPressed: () {
                        setState(() => _failed = false);
                        _load();
                      },
                      child: const Text('重试'),
                    ),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      ),
    );
  }
}
