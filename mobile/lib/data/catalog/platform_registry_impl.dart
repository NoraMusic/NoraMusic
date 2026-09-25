import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/music_platform_registry.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';

/// 不可变注册表实现。同一平台重复注册是组装错误，不是运行时降级。
final class PlatformRegistry implements MusicPlatformRegistry {
  PlatformRegistry(Iterable<MusicPlatformStrategy> strategies)
    : _byCode = _index(strategies);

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

  @override
  Iterable<SourceCode> get registeredSources => _byCode.keys;

  @override
  MusicPlatformStrategy? find(SourceCode code) => _byCode[code];

  @override
  bool isRegistered(SourceCode code) => _byCode.containsKey(code);

  @override
  MusicPlatformStrategy require(SourceCode code) {
    final strategy = _byCode[code];
    if (strategy == null) throw _unsupported(code, '平台未注册');
    return strategy;
  }

  @override
  CatalogCapabilities capabilities(SourceCode code) =>
      _byCode[code]?.capabilities ?? CatalogCapabilities(sourceCode: code);

  @override
  PlatformPageRules pageRulesFor(SourceCode code, CatalogOperation operation) {
    final strategy = require(code);
    if (!operation.isSupportedBy(strategy.capabilities)) {
      throw _unsupported(code, '平台未接入该目录能力');
    }
    return strategy.pageRulesFor(operation);
  }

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
