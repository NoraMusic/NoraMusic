import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';

/// `inited` 握手解析结果。
///
/// [capabilities] 只包含过滤后仍然有效的平台；[diagnostics] 记录被过滤掉
/// 的平台、action 和 quality，供兼容报告使用，不作为失败原因。
final class SourceHandshake {
  /// 创建握手结果；能力集与诊断列表应为不可变视图。
  const SourceHandshake({
    required this.capabilities,
    this.diagnostics = const [],
  });

  final Map<SourceCode, SourceCapability> capabilities;
  final List<String> diagnostics;

  /// 握手过滤后仍然有效的平台集合。
  Set<SourceCode> get platforms => capabilities.keys.toSet();

  /// 请求音质必须先与脚本声明求交集，不能直接采信目录侧的质量提示。
  Set<String> qualitiesFor(SourceCode platform) =>
      capabilities[platform]?.qualities ?? const {};

  /// 目录侧质量提示与脚本声明的交集。交集为空表示该平台该曲目无法
  /// 按声明音质解析，调用方应报 `SourceQualityUnsupported` 或请用户降质。
  Set<String> intersectQualities(
    SourceCode platform,
    Iterable<String> catalogQualityHints,
  ) {
    final declared = qualitiesFor(platform);
    return catalogQualityHints.where(declared.contains).toSet();
  }

  /// 判断某平台是否声明了指定 action；未声明即视为不支持。
  bool supports(SourceCode platform, String action) =>
      capabilities[platform]?.actions.contains(action) ?? false;
}

/// LX `inited` 握手解析。
///
/// 外部拼写必须是 `qualitys`，不是 `qualities`。在线
/// 平台只允许 `musicUrl`；不能因为类型定义里出现 lyric/pic 就声明线上脚本
/// 可搜索或可取歌词。过滤未知平台/action/quality 后必须至少剩一个有效的
/// musicUrl 平台，否则激活失败。
final class SourceHandshakeParser {
  /// 创建握手解析器（无状态，可复用）。
  const SourceHandshakeParser();

  /// `lx.version`，与 App 版本无关。
  static const String protocolVersion = RuntimeProtocol.protocolVersion;

  /// P1 在线平台只接受 musicUrl。
  static const Set<String> supportedActions = {'musicUrl'};

  /// P1 支持的在线平台。`local` 的 lyric/pic 分支不是 P1 必需能力，不在此列。
  static const Set<String> supportedPlatforms = {
    'kw',
    'kg',
    'tx',
    'wy',
    'mg',
    'qs',
  };

  /// P1 已验证的音质枚举，保留平台原始含义。
  static const Set<String> supportedQualities = {
    '128k',
    '320k',
    'flac',
    'flac24bit',
  };

  /// 解析并过滤 `inited` 载荷：逐平台校验名称、actions 与 qualitys，
  /// 未知或畸形项记入诊断而不是拒绝整个脚本；过滤后一个有效 musicUrl
  /// 平台都不剩才抛初始化失败。
  SourceHandshake parse(Object? payload) {
    if (payload is! Map) {
      throw _initFailed('inited 载荷不是对象', {'payload': _typeName(payload)});
    }
    final sources = payload['sources'];
    if (sources is! Map) {
      throw _initFailed('inited 缺少 sources 对象', {
        'payload': _typeName(payload),
      });
    }
    if (sources.isEmpty) {
      throw _initFailed('inited sources 为空', const {});
    }

    final capabilities = <SourceCode, SourceCapability>{};
    final diagnostics = <String>[];

    for (final entry in sources.entries) {
      final rawPlatform = entry.key;
      if (rawPlatform is! String) {
        diagnostics.add('platform:${_typeName(rawPlatform)}:非字符串平台名');
        continue;
      }
      final platform = rawPlatform.trim().toLowerCase();
      if (!supportedPlatforms.contains(platform)) {
        diagnostics.add('platform:$rawPlatform:未知或不支持的平台');
        continue;
      }

      final declaration = entry.value;
      if (declaration is! Map) {
        diagnostics.add('platform:$platform:能力声明不是对象');
        continue;
      }

      final actions = _filterStrings(
        declaration['actions'],
        supportedActions,
        diagnostics,
        'platform:$platform:action',
      );
      final qualities = _filterStrings(
        declaration['qualitys'],
        supportedQualities,
        diagnostics,
        'platform:$platform:quality',
      );

      if (actions.isEmpty) {
        diagnostics.add('platform:$platform:没有支持的 action');
        continue;
      }
      if (qualities.isEmpty) {
        diagnostics.add('platform:$platform:没有支持的音质');
        continue;
      }

      final code = SourceCode(platform);
      if (capabilities.containsKey(code)) {
        // 记录原始拼写，兼容报告才能看出脚本写了 KW 而不是 kw。
        diagnostics.add('platform:$rawPlatform:重复声明，保留首个');
        continue;
      }
      capabilities[code] = SourceCapability(
        actions: Set.unmodifiable(actions),
        qualities: Set.unmodifiable(qualities),
      );
    }

    if (capabilities.isEmpty) {
      throw _initFailed('过滤后没有可用的 musicUrl 平台', {
        'diagnostics': diagnostics.join('|'),
      });
    }

    return SourceHandshake(
      capabilities: Map.unmodifiable(capabilities),
      diagnostics: List.unmodifiable(diagnostics),
    );
  }

  /// 过滤字符串声明：缺失、非数组、非字符串项与未知取值都记入诊断，
  /// 只保留白名单内的值，绝不因单条脏数据炸掉整个握手。
  static Set<String> _filterStrings(
    Object? raw,
    Set<String> allowed,
    List<String> diagnostics,
    String label,
  ) {
    if (raw is! List) {
      diagnostics.add('$label:声明缺失或不是数组');
      return const {};
    }
    final kept = <String>{};
    for (final item in raw) {
      if (item is! String) {
        diagnostics.add('$label:${_typeName(item)}:非字符串项');
        continue;
      }
      final value = item.trim();
      if (value.isEmpty) continue;
      if (!allowed.contains(value)) {
        diagnostics.add('$label:$value:未知取值');
        continue;
      }
      kept.add(value);
    }
    return kept;
  }

  static String _typeName(Object? value) => value.runtimeType.toString();

  /// 构造握手失败异常；fieldErrors 保留原始类型线索供兼容报告。
  static SourceException _initFailed(
    String message,
    Map<String, String> fieldErrors,
  ) => SourceException(
    AppError(
      code: ErrorCodes.sourceInitFailed,
      message: message,
      kind: AppErrorKind.validation,
      retryable: false,
      fieldErrors: fieldErrors,
    ),
  );
}
