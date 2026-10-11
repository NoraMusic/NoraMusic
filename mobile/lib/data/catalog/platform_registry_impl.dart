import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/music_platform_registry.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';

/// 不可变注册表实现。同一平台重复注册是组装错误，不是运行时降级。
final class PlatformRegistry implements MusicPlatformRegistry {
  /// 以策略列表构建注册表；重复注册同平台会立即抛出。
  PlatformRegistry(Iterable<MusicPlatformStrategy> strategies)
    : _byCode = _index(strategies);

  /// 按平台码索引策略，遇到同码不同实例视为组装错误。
  static Map<SourceCode, MusicPlatformStrategy> _index(
    Iterable<MusicPlatformStrategy> strategies,
  ) {
    final indexed = <SourceCode, MusicPlatformStrategy>{};
    for (final strategy in strategies) {
      final existing = indexed.putIfAbsent(strategy.code, () => strategy);
      if (!identical(existing, strategy)) {
        throw ArgumentError.value(
          strategy.code.value,
          'strategies',
          'Duplicate music platform strategy registration',
        );
      }
    }
    return Map.unmodifiable(indexed);
  }

  final Map<SourceCode, MusicPlatformStrategy> _byCode;

  /// 已注册的平台码集合。
  @override
  Iterable<SourceCode> get registeredSources => _byCode.keys;

  /// 查找平台策略，未注册时返回 null。
  @override
  MusicPlatformStrategy? find(SourceCode code) => _byCode[code];

  /// 判断平台是否已接入目录能力。
  @override
  bool isRegistered(SourceCode code) => _byCode.containsKey(code);

  /// 查找平台策略，未注册时抛出目录不支持异常。
  @override
  MusicPlatformStrategy require(SourceCode code) {
    final strategy = _byCode[code];
    if (strategy == null) throw _unsupported(code, '平台未注册');
    return strategy;
  }

  /// 返回平台能力声明；未注册平台返回全关闭的默认能力。
  @override
  CatalogCapabilities capabilities(SourceCode code) =>
      _byCode[code]?.capabilities ?? CatalogCapabilities(sourceCode: code);

  /// 返回该平台对应目录操作的分页规则，操作不受支持时抛异常。
  @override
  PlatformPageRules pageRulesFor(SourceCode code, CatalogOperation operation) {
    final strategy = require(code);
    if (!operation.isSupportedBy(strategy.capabilities)) {
      throw _unsupported(code, '平台未接入该目录能力');
    }
    return strategy.pageRulesFor(operation);
  }

  /// 构造"平台未接入"类目录异常的通用工厂。
  static CatalogException _unsupported(SourceCode code, String reason) =>
      CatalogException(
        AppError(
          code: ErrorCodes.catalogUnsupported,
          message: reason,
          kind: AppErrorKind.unsupported,
          retryable: false,
          fieldErrors: {'platform': code.value},
        ),
      );
}
