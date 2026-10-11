import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';

/// 平台策略注册表。
///
/// 只负责查找和能力声明，不持有页面状态、激活脚本状态或云会话。
/// 新增平台只需注册新策略，页面不得出现 `if (source == ...)` 分支。
abstract interface class MusicPlatformRegistry {
  /// 已注册的平台音源编码集合。
  Iterable<SourceCode> get registeredSources;

  /// 查找平台策略，未注册返回 null。
  MusicPlatformStrategy? find(SourceCode code);

  /// 未注册时抛 `CatalogException(CatalogUnsupported)`。
  MusicPlatformStrategy require(SourceCode code);

  /// 未注册平台返回全 false 的能力声明，使 UI 能渲染明确的不可用状态，
  /// 而不是空结果。
  CatalogCapabilities capabilities(SourceCode code);

  /// 未注册或该动作没有分页规则时抛 `CatalogException(CatalogUnsupported)`。
  PlatformPageRules pageRulesFor(SourceCode code, CatalogOperation operation);

  /// 判断该音源是否已注册平台策略。
  bool isRegistered(SourceCode code);
}
