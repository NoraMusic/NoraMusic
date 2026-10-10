import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/services/theme_file_source.dart';
import 'package:noramusic/domain/services/theme_link_source.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/infrastructure/theme/file_picker_theme_file_source.dart';
import 'package:noramusic/infrastructure/theme/https_theme_link_source.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 主题持久化。
///
/// 复用 [LibraryPersistence] 的既有桶(`local-library`)—— 它已经是
/// 「已初始化 + 串行写 + 超时错误可视」的通用文档存储,主题不值得再开一套。
///
/// 两个 key:
/// - `app-theme`         当前激活主题的 id 与其完整 bundle
/// - `app-theme-installed` 已安装(本地/在线)主题的 bundle 列表
///
/// **内置主题不进已安装列表** —— 它们由 [ThemeRegistry] 的代码提供,
/// 卸载列表只该出现用户自己装的东西。
final themeRepositoryProvider = Provider<ThemeRepository>((ref) {
  return ThemeRepository(ref.watch(libraryPersistenceProvider));
});

/// 主题文件选择器。未来接在线商店时换成实现即可,设置页无需改动。
final themeFileSourceProvider = Provider<ThemeFileSource>(
  (ref) => const FilePickerThemeFileSource(),
);

/// 主题在线链接来源。设置页只依赖领域接口，便于测试时替换。
final themeLinkSourceProvider = Provider<ThemeLinkSource>(
  (ref) => const HttpsThemeLinkSource(),
);

/// 主题与主题包的读写入口,底层复用 [LibraryPersistence] 文档存储。
class ThemeRepository {
  /// 注入共享的文档存储实例。
  ThemeRepository(this._persistence);

  /// 底层文档存储,负责串行写与错误可视。
  final LibraryPersistence _persistence;

  /// 当前激活主题的持久化 key。
  static const activeKey = 'app-theme';

  /// 已安装主题列表的持久化 key。
  static const installedKey = 'app-theme-installed';

  /// 读取激活主题。返回 null 表示从未设置过(全新安装)。
  ///
  /// 解析失败一律返回 null 而不是抛异常 —— 主题损坏不该阻塞启动,
  /// 调用方回退到内置默认主题。
  ActiveThemeRecord? readActive() {
    final doc = _persistence.read(activeKey);
    if (doc == null) return null;
    final id = doc['id'];
    if (id is! String || id.isEmpty) return null;
    final bundle = doc['bundle'];
    return ActiveThemeRecord(
      id: id,
      bundle: bundle is Map
          ? bundle.map((k, v) => MapEntry(k.toString(), v))
          : null,
    );
  }

  /// 写入当前激活主题的 id 与 bundle(bundle 可为 null)。
  Future<void> writeActive({
    required String id,
    Map<String, dynamic>? bundle,
  }) => _persistence.write(activeKey, {'id': id, 'bundle': ?bundle});

  /// 读取已安装主题的 bundle 列表。单个条目损坏时跳过该条,不影响其余主题。
  List<InstalledThemeRecord> readInstalled() {
    final doc = _persistence.read(installedKey);
    final raw = doc?['items'];
    if (raw is! List) return const [];
    final out = <InstalledThemeRecord>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final map = entry.map((k, v) => MapEntry(k.toString(), v));
      final id = map['id'];
      final bundle = map['bundle'];
      if (id is! String || id.isEmpty || bundle is! Map) continue;
      out.add(
        InstalledThemeRecord(
          id: id,
          source: _sourceOf(map['source']),
          bundle: bundle.map((k, v) => MapEntry(k.toString(), v)),
          remoteMetadata: map['remoteMetadata'] is Map
              ? Map<String, dynamic>.from(map['remoteMetadata'] as Map)
              : null,
        ),
      );
    }
    return out;
  }

  /// 覆写已安装主题列表(安装 / 卸载后整体写回)。
  Future<void> writeInstalled(List<InstalledThemeRecord> items) =>
      _persistence.write(installedKey, {
        'items': [
          for (final item in items)
            {
              'id': item.id,
              'source': item.source.name,
              'bundle': item.bundle,
              'remoteMetadata': item.remoteMetadata,
            },
        ],
      });

  /// 原子地替换已安装列表(及可选的激活主题);写入前逐次执行
  /// [check] 以确认外部状态未变化。
  Future<void> replaceRemote({
    required List<InstalledThemeRecord> installed,
    required void Function() check,
    AppTheme? active,
  }) => _persistence.writeConfirmedBatch({
    installedKey: {
      'items': [
        for (final item in installed)
          {
            'id': item.id,
            'source': item.source.name,
            'bundle': item.bundle,
            'remoteMetadata': item.remoteMetadata,
          },
      ],
    },
    if (active != null)
      activeKey: {'id': active.id, 'bundle': active.tokens.toJson()},
  }, check: check);

  /// 清除主题持久化。仅测试与「恢复默认外观」的彻底重置使用。
  Future<void> clear() async {
    await _persistence.write(activeKey, const {});
    await _persistence.write(installedKey, const {'items': []});
  }

  /// 把持久化里的来源字符串解析为枚举;未知值按 local 处理。
  static AppThemeSource _sourceOf(Object? raw) => switch (raw) {
    'local' => AppThemeSource.local,
    'remote' => AppThemeSource.remote,
    'onlineLink' => AppThemeSource.onlineLink,
    _ => AppThemeSource.local,
  };
}

/// 激活主题的持久化记录。
class ActiveThemeRecord {
  /// 构造激活主题记录。
  const ActiveThemeRecord({required this.id, this.bundle});

  /// 主题 id。
  final String id;

  /// 非内置主题必须带上 bundle,否则重启后找不到主题文件。
  final Map<String, dynamic>? bundle;
}

/// 已安装主题的持久化记录。
class InstalledThemeRecord {
  /// 构造已安装主题记录。
  const InstalledThemeRecord({
    required this.id,
    required this.source,
    required this.bundle,
    this.remoteMetadata,
  });

  /// 主题 id、来源、完整 bundle,以及远程主题的服务端授权元数据。
  final String id;
  final AppThemeSource source;
  final Map<String, dynamic> bundle;
  final Map<String, dynamic>? remoteMetadata;

  /// 转成本地可用的 [AppTheme]。bundle 损坏时返回 null。
  AppTheme? toTheme() {
    try {
      // 强制用记录自己的 id,而不是 bundle 自称的 id。bundle 是外部数据:
      // 一个缺 id、或自称 `nora-light` 的条目若原样放行,就会顶替内置主题,
      // 再被 [ThemeRegistry.merge] 按 id 去重 —— 表现为「装过但列表里没有」。
      final tokens = NoraThemeTokens.fromJson(bundle).copyWith(id: id);
      return TokenAppTheme(
        tokens: tokens,
        source: source,
        customDescription: bundle['description'] is String
            ? bundle['description'] as String
            : null,
      );
    } on Object {
      return null;
    }
  }
}
