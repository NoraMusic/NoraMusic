import 'dart:async';
import 'dart:io';

import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:drift/native.dart' show SqliteException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/infrastructure/persistence/nora_database_connection.dart';
import 'package:noramusic/theme/legacy/theme_config_migration.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum _LibraryLoadStage {
  directory('目录定位'),
  database('数据库打开'),
  documents('文档校验'),
  legacyTheme('旧主题迁移');

  const _LibraryLoadStage(this.label);
  final String label;
}

String _errorSummary(Object error) => switch (error) {
  TimeoutException() => '操作超时',
  MissingPlatformDirectoryException() => '系统目录不可用',
  MissingPluginException() => '平台插件不可用',
  FileSystemException(:final osError) =>
    osError == null ? '文件系统错误' : '文件系统错误（${osError.errorCode}）',
  SqliteException(:final extendedResultCode) =>
    'SQLite 错误（$extendedResultCode）',
  DriftRemoteException(:final remoteCause) =>
    remoteCause is String ? '数据库后台连接失败' : _errorSummary(remoteCause),
  FormatException() => '文档格式无效',
  TypeError() => '文档字段类型不匹配',
  _ => error.runtimeType.toString(),
};

/// 先把音乐库数据水合完成，再暴露给可变控制器，
/// 避免首个空帧用空库覆盖上一次进程留下的曲库数据。
class LibraryBootstrap extends StatefulWidget {
  /// 水合完成后通过 [builder] 把持久化实例交给下层应用。
  const LibraryBootstrap({
    super.key,
    required this.builder,
    required this.logger,
  });
  final Widget Function(LibraryPersistence) builder;
  final AppLogger logger;

  /// 创建负责加载与重试的音乐库引导 State。
  @override
  State<LibraryBootstrap> createState() => _LibraryBootstrapState();
}

/// 初始化曲库数据库并执行主题迁移；失败时保留原数据并提供重试入口。
class _LibraryBootstrapState extends State<LibraryBootstrap> {
  LibraryPersistence? _store;
  String? _diagnostic;

  /// 首帧前开始加载曲库。
  @override
  void initState() {
    super.initState();
    _load();
  }

  /// 打开并初始化曲库数据库，随后迁移旧主题 key；任一步失败都释放实例并进入失败态。
  Future<void> _load() async {
    final logger = widget.logger;
    LibraryPersistence? opening;
    var stage = _LibraryLoadStage.directory;
    try {
      final directory =
          await (isIOS
                  ? getApplicationSupportDirectory()
                  : getApplicationDocumentsDirectory())
              .timeout(const Duration(seconds: 10));
      final downloadRoot = isIOS
          ? p.join(directory.path, 'NoraMusic', 'Downloads')
          : null;
      stage = _LibraryLoadStage.database;
      final store = opening = LibraryPersistence(
        CloudStore(openNoraDatabase('nora_library', directory: directory)),
        downloadRoot,
      );
      await store.initialize(
        onValidate: () => stage = _LibraryLoadStage.documents,
      );
      stage = _LibraryLoadStage.legacyTheme;
      // 主题迁移必须在第一帧之前完成,否则旧 key 里的选择会在启动瞬间
      // 表现为「没有主题」再被纠正,出现一次可看见的闪回。
      await migrateLegacyThemeKeys(store);
      if (!mounted) {
        store.dispose();
        return;
      }
      setState(() => _store = store);
    } catch (error) {
      opening?.dispose();
      final summary = _errorSummary(error);
      logger.record('library.bootstrap.${stage.name} [$summary]', error);
      if (mounted) setState(() => _diagnostic = '${stage.label}失败 · $summary');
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
    final diagnostic = _diagnostic;
    return MaterialApp(
      theme: buildThemeData(noraLightTokens),
      darkTheme: buildThemeData(noraDarkTokens),
      home: Scaffold(
        body: Center(
          child: diagnostic != null
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('本地音乐库读取失败，原有数据未被覆盖'),
                      Text(diagnostic, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: () {
                          if (_diagnostic == null) return;
                          setState(() => _diagnostic = null);
                          _load();
                        },
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                )
              : const _LibraryBootstrapSkeleton(),
        ),
      ),
    );
  }
}

class _LibraryBootstrapSkeleton extends StatelessWidget {
  const _LibraryBootstrapSkeleton();

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return SafeArea(
      child: ListView(
        padding: tokens.space.contentPadding,
        children: [
          NoraSkeletonGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: tokens.space.lg,
              children: [
                NoraSkeletonLine(
                  style: tokens.typo.display,
                  widthFactors: const [0.39],
                ),
                const CardListSkeleton(rowCount: 3),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
