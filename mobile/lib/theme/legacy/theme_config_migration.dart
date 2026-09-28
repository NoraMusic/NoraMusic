import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/theme/theme_registry.dart';
import 'package:noramusic/theme/theme_repository.dart';

/// 旧主题系统 → 新主题系统的一次性迁移。
///
/// 旧实现有两份互不相干的持久化:
/// - `theme-palette` —— 5 套调色板换肤里的一个 id(`nora` / `ocean` / …)
/// - `theme-mode`    —— `ThemeMode` 的索引
///
/// 新系统只有一套浅色主题,旧的两项**都没有可映射的目标**:
/// 调色板换肤已被「完整主题包」取代,深色模式本期不实现。
///
/// 因此迁移的语义是**一次性消费**:读一次旧值、写一次新值(内置默认)、
/// 然后把旧 key 清空 —— 保留旧值会让「用户已经换过主题」这个状态
/// 永远悬在那里,也会让后续版本的迁移逻辑反复触发。
///
/// 关键约束:**迁移只在从未设置过新 key 时执行**。用户已经在新系统里
/// 选过主题后,任何遗留的旧值都不得覆盖它。
Future<ThemeMigrationResult> migrateLegacyThemeKeys(
  LibraryPersistence persistence,
) async {
  final repository = ThemeRepository(persistence);

  // 新 key 已存在 → 已经迁移过或用户已显式选择,不动。
  if (repository.readActive() != null) {
    return ThemeMigrationResult.skipped;
  }

  final legacyPalette = persistence.read(_legacyPaletteKey);
  final legacyMode = persistence.read(_legacyModeKey);
  if (legacyPalette == null && legacyMode == null) {
    return ThemeMigrationResult.skipped;
  }

  final legacyId = legacyPalette?['id'];
  await repository.writeActive(id: ThemeRegistry.defaultId);

  // 清空旧 key。写空文档而不是留着 —— `read()` 返回 null 即「未设置」。
  await persistence.write(_legacyPaletteKey, const {});
  await persistence.write(_legacyModeKey, const {});

  return ThemeMigrationResult.migrated(
    legacyPaletteId: legacyId is String && legacyId.isNotEmpty
        ? legacyId
        : null,
  );
}

const _legacyPaletteKey = 'theme-palette';
const _legacyModeKey = 'theme-mode';

/// 迁移结果。用于启动日志与测试断言。
class ThemeMigrationResult {
  const ThemeMigrationResult._({
    required this.didMigrate,
    this.legacyPaletteId,
  });

  static const skipped = ThemeMigrationResult._(didMigrate: false);

  factory ThemeMigrationResult.migrated({String? legacyPaletteId}) =>
      ThemeMigrationResult._(
        didMigrate: true,
        legacyPaletteId: legacyPaletteId,
      );

  final bool didMigrate;

  /// 被丢弃的旧调色板 id。仅用于日志。
  final String? legacyPaletteId;

  @override
  String toString() => didMigrate
      ? 'theme migrated (dropped legacy palette: '
            '${legacyPaletteId ?? 'unknown'})'
      : 'theme migration skipped';
}
