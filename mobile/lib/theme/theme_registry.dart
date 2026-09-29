import 'dart:convert';

import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/forest_green_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/builtin/ocean_blue_theme.dart';
import 'package:noramusic/theme/builtin/purple_dream_theme.dart';
import 'package:noramusic/theme/builtin/sakura_pink_theme.dart';
import 'package:noramusic/theme/builtin/sunset_orange_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 主题注册表:内置主题 + 已安装主题的统一视图。
///
/// `theme_controller` 只从这里取主题,因此「内置」与「安装」的差异
/// 只存在于 [AppThemeSource],不存在于任何调用点。
abstract final class ThemeRegistry {
  /// 内置主题。**顺序即主题商店中的展示顺序**,首个为默认主题。
  ///
  /// 提供多套浅色主题供用户选择，覆盖不同的视觉风格与情绪氛围。
  static const List<AppTheme> builtin = [
    NoraLightTheme(),
    SakuraPinkTheme(),
    PurpleDreamTheme(),
    OceanBlueTheme(),
    ForestGreenTheme(),
    SunsetOrangeTheme(),
  ];

  /// 默认主题 id。全新安装、主题损坏、卸载当前主题时都回退到这里。
  static String get defaultId => builtin.first.id;

  /// 内置主题是否存在。
  static bool isBuiltin(String id) => builtin.any((t) => t.id == id);

  /// 合并内置与已安装主题。同 id 时内置优先 —— 防止用户安装一个
  /// 伪装成内置 id 的主题包来劫持默认外观。
  static List<AppTheme> merge(List<AppTheme> installed) {
    final seen = {for (final t in builtin) t.id};
    return [
      ...builtin,
      for (final t in installed)
        if (seen.add(t.id)) t,
    ];
  }

  /// 按 id 查找。未命中返回 null。
  static AppTheme? find(String id, List<AppTheme> installed) {
    for (final t in builtin) {
      if (t.id == id) return t;
    }
    for (final t in installed) {
      if (t.id == id) return t;
    }
    return null;
  }
}

/// 主题包(`.noratheme`)的解析与校验。
///
/// **校验失败绝不半应用** —— 只回一条可读原因,当前主题保持不变。
abstract final class ThemeBundleCodec {
  /// 支持的主题包 schema 版本。
  static const Set<int> supportedSchemaVersions = {1};

  /// 从 JSON 文本解析主题包。
  ///
  /// 这是「从本地安装」与未来「在线下载」共用的入口。内置主题
  /// [NoraLightTheme] 走同一套 token 解析路径,保证能力对等。
  static AppTheme parse(String raw, {required AppThemeSource source}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      throw NoraThemeBundleException(
        '主题文件不是合法的 JSON',
        detail: e.message,
      );
    }

    if (decoded is! Map) {
      throw const NoraThemeBundleException('主题文件的顶层必须是一个对象');
    }
    final json = decoded.map((k, v) => MapEntry(k.toString(), v));

    final schema = json['schemaVersion'];
    if (schema is! int || !supportedSchemaVersions.contains(schema)) {
      throw NoraThemeBundleException(
        '不支持的主题包版本',
        detail: 'schemaVersion=${schema ?? '缺失'},'
            '支持 ${supportedSchemaVersions.join('/')}',
      );
    }

    final id = json['id'];
    if (id is! String || id.trim().isEmpty) {
      throw const NoraThemeBundleException('主题包缺少 id');
    }
    if (ThemeRegistry.isBuiltin(id)) {
      throw NoraThemeBundleException('id 与内置主题冲突', detail: id);
    }

    final name = json['name'];
    if (name is! String || name.trim().isEmpty) {
      throw const NoraThemeBundleException('主题包缺少 name');
    }

    // 本期只支持浅色。深色包直接拒绝,而不是静默降级 —— 静默降级会
    // 得到一个「亮度声明与实际 token 不符」的主题,比拒绝更糟。
    final brightness = json['brightness'];
    if (brightness != null && brightness != 'light') {
      throw NoraThemeBundleException(
        '当前版本只支持浅色主题',
        detail: 'brightness=$brightness',
      );
    }

    final colors = json['colors'];
    if (colors is! Map || colors.isEmpty) {
      throw const NoraThemeBundleException('主题包缺少 colors');
    }

    try {
      final tokens = NoraThemeTokens.fromJson(json);
      return TokenAppTheme(
        tokens: tokens.copyWith(id: id.trim(), name: name.trim()),
        source: source,
        customDescription: json['description'] is String
            ? json['description'] as String
            : null,
      );
    } on Object catch (e) {
      // token 字段类型非法(例如颜色写成了数组)会在这里被拦下。
      throw NoraThemeBundleException('主题包的 token 无法解析', detail: '$e');
    }
  }

  /// 把主题序列化为可分享 / 可下载的主题包文本。
  ///
  /// 未来「导出当前主题」与在线商店上传都走这里。
  static String encode(AppTheme theme, {String? description}) =>
      const JsonEncoder.withIndent('  ').convert({
        ...theme.tokens.toJson(),
        'description': ?description,
      });
}
