import 'package:flutter/material.dart';

import 'color_tokens.dart';
import 'component_tokens.dart';
import 'glass_tokens.dart';
import 'space_tokens.dart';
import 'type_tokens.dart';

export 'motion_tokens.dart';

/// 全应用**唯一**的 `ThemeExtension`。聚合 §6 的全部 token:
/// 颜色 + 排版 + 间距 + 形状 + 高度 + 阴影 + 动效 + 组件形态。
///
/// 取值入口只有一个 —— `NoraTokens.of(context)`。页面因此不存在
/// 「主题改不到的东西」:凡是能影响视觉的值都在这里。
///
/// ```dart
/// final t = NoraTokens.of(context);
/// Text(title, style: t.typo.title.copyWith(color: t.colors.textPrimary));
/// ```
///
/// 注意字段名是 [typo] 而不是 `type` —— `ThemeExtension` 已经声明了
/// `Object get type`(返回泛型参数),同名会冲突。
class NoraThemeTokens extends ThemeExtension<NoraThemeTokens> {
  /// 组装一套完整主题;id/name/brightness 与各 token 分组均必填,
  /// 背景图 / 字体 / 播放器配置可选。
  const NoraThemeTokens({
    required this.id,
    required this.name,
    required this.brightness,
    required this.colors,
    required this.typo,
    required this.space,
    required this.shape,
    required this.heights,
    required this.elevation,
    required this.motion,
    required this.components,
    required this.glass,
    this.backgroundImage,
    this.backgroundImageOpacity = 0.3,
    this.backgroundImageBlur = 0.0,
    this.fontFamily,
    this.player = const NoraPlayerTokens(),
  });

  /// 稳定主题 id。用于持久化与「已安装主题」索引。
  final String id;

  /// 展示名。
  final String name;

  /// 各 token 分组:明暗模式、色彩、排版、间距、圆角、高度、阴影、
  /// 动效、组件形态与玻璃效果。
  final Brightness brightness;

  final NoraColorTokens colors;
  final NoraTypeTokens typo;
  final NoraSpace space;
  final NoraShape shape;
  final NoraHeights heights;
  final NoraElevation elevation;
  final NoraMotion motion;
  final NoraComponentTokens components;
  final NoraGlassTokens glass;

  /// 背景图片 URL 或本地资源路径。
  /// 支持网络图片 (https://...)、本地资源 (assets/...)、或 base64 数据。
  final String? backgroundImage;

  /// 背景图片不透明度 (0.0 - 1.0)，默认 0.3。
  final double backgroundImageOpacity;

  /// 背景图片模糊程度 (0.0 - 20.0)，默认 0.0（不模糊）。
  final double backgroundImageBlur;

  /// 自定义字体家族名称。
  /// 例如：'NotoSerifSC'（思源宋体）、'LXGWWenKai'（霞鹜文楷）等。
  final String? fontFamily;

  /// 播放器主题配置
  final NoraPlayerTokens player;

  /// 从最近的 `Theme` 取 token。**这是页面与组件唯一的取值入口。**
  ///
  /// 找不到扩展时回退到内置默认,而不是抛异常 —— 主题包损坏、或测试直接
  /// 挂载裸 `MaterialApp` 时页面仍应能渲染,只是呈现默认外观。
  static NoraThemeTokens of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<NoraThemeTokens>() ?? lightFallback;
  }

  /// 从最近的 `Theme` 取 token;找不到扩展时返回 null,由调用方决定回退。
  static NoraThemeTokens? maybeOf(BuildContext context) =>
      Theme.of(context).extension<NoraThemeTokens>();

  /// 兜底 token。本期只实现浅色一套,因此无论 `brightness` 为何都返回
  /// 浅色 token —— 宁可整套用浅色渲染,也不要让页面拿到半套值。
  static final NoraThemeTokens lightFallback = _buildLightFallback();

  /// 兜底用的内置浅色色板。
  static const NoraColorTokens _fallbackColors = NoraColorTokens(
    canvas: Color(0xFFFAF9F7),
    canvasElevated: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFF2F0EC),
    surfaceSunken: Color(0xFFF2F0EC),
    hairline: Color(0x12000000),
    hairlineStrong: Color(0x1F000000),
    textPrimary: Color(0xFF17181A),
    textSecondary: Color(0xFF6B6E76),
    textTertiary: Color(0xFF9A9CA3),
    textOnAccent: Color(0xFFFFFFFF),
    accent: Color(0xFF2F6BFF),
    accentPress: Color(0xFF2455D6),
    accentSubtle: Color(0x1A2F6BFF),
    success: Color(0xFF1F9D5B),
    successSubtle: Color(0x1A1F9D5B),
    warning: Color(0xFFC77A16),
    warningSubtle: Color(0x1AC77A16),
    danger: Color(0xFFD64545),
    dangerSubtle: Color(0x1AD64545),
    scrim: Color(0x73000000),
    shadow: Color(0x0F000000),
    currentPlaying: Color(0xFF2F6BFF),
    rankFirst: Color(0xFFE0A32E),
    rankSecond: Color(0xFF9AA3AF),
    rankThird: Color(0xFFC08457),
  );

  /// 用兜底色板与标准尺度组装浅色兜底 token。
  static NoraThemeTokens _buildLightFallback() => NoraThemeTokens(
    id: 'nora-light',
    name: 'Nora Light',
    brightness: Brightness.light,
    colors: _fallbackColors,
    typo: NoraTypeTokens.light,
    space: NoraSpace.standard,
    shape: NoraShape.standard,
    heights: NoraHeights.standard,
    elevation: NoraElevation.standard(_fallbackColors.shadow),
    motion: NoraMotion.standard,
    components: NoraComponentTokens.derived(
      space: NoraSpace.standard,
      shape: NoraShape.standard,
    ),
    glass: NoraGlassTokens.standard,
  );

  /// 主题包 token 的 schema 版本。接入在线主题时必须校验。
  static const int schemaVersion = 2;

  /// 派生一份新 token。因为全部字段都是可选的命名参数,这个实现同时也
  /// 满足 `ThemeExtension` 要求的无参 `copyWith()`。
  @override
  NoraThemeTokens copyWith({
    String? id,
    String? name,
    Brightness? brightness,
    NoraColorTokens? colors,
    NoraTypeTokens? typo,
    NoraSpace? space,
    NoraShape? shape,
    NoraHeights? heights,
    NoraElevation? elevation,
    NoraMotion? motion,
    NoraComponentTokens? components,
    NoraGlassTokens? glass,
    String? backgroundImage,
    double? backgroundImageOpacity,
    double? backgroundImageBlur,
    String? fontFamily,
    NoraPlayerTokens? player,
  }) => NoraThemeTokens(
    id: id ?? this.id,
    name: name ?? this.name,
    brightness: brightness ?? this.brightness,
    colors: colors ?? this.colors,
    typo: typo ?? this.typo,
    space: space ?? this.space,
    shape: shape ?? this.shape,
    heights: heights ?? this.heights,
    elevation: elevation ?? this.elevation,
    motion: motion ?? this.motion,
    components: components ?? this.components,
    glass: glass ?? this.glass,
    backgroundImage: backgroundImage ?? this.backgroundImage,
    backgroundImageOpacity: backgroundImageOpacity ?? this.backgroundImageOpacity,
    backgroundImageBlur: backgroundImageBlur ?? this.backgroundImageBlur,
    fontFamily: fontFamily ?? this.fontFamily,
    player: player ?? this.player,
  );

  /// 用一组新的颜色重建 token,并把随颜色派生的值同步刷新。
  /// 主题包通常只需给出颜色,形态沿用默认。
  NoraThemeTokens withColors(NoraColorTokens next) => copyWith(
    colors: next,
    elevation: NoraElevation.standard(next.shadow),
    components: NoraComponentTokens.derived(space: space, shape: shape),
  );

  /// 在两套 token 之间过渡插值;id、动效、组件等离散字段在中点直接切换。
  @override
  NoraThemeTokens lerp(
    covariant ThemeExtension<NoraThemeTokens>? other,
    double t,
  ) {
    if (other is! NoraThemeTokens) return this;
    return NoraThemeTokens(
      // id / name 不插值:过渡到一半的主题没有「半个名字」的语义。
      id: t < 0.5 ? id : other.id,
      name: t < 0.5 ? name : other.name,
      brightness: t < 0.5 ? brightness : other.brightness,
      colors: NoraColorTokens.lerp(colors, other.colors, t),
      typo: NoraTypeTokens.lerp(typo, other.typo, t),
      space: NoraSpace.lerp(space, other.space, t),
      shape: NoraShape.lerp(shape, other.shape, t),
      heights: NoraHeights.lerp(heights, other.heights, t),
      elevation: NoraElevation(
        none: BoxShadow.lerpList(elevation.none, other.elevation.none, t)!,
        raised: BoxShadow.lerpList(elevation.raised, other.elevation.raised, t)!,
      ),
      motion: t < 0.5 ? motion : other.motion,
      components: t < 0.5 ? components : other.components,
      glass: t < 0.5 ? glass : other.glass,
      // 背景图片和字体在切换时直接切换，不插值
      backgroundImage: t < 0.5 ? backgroundImage : other.backgroundImage,
      backgroundImageOpacity: t < 0.5 ? backgroundImageOpacity : other.backgroundImageOpacity,
      backgroundImageBlur: t < 0.5 ? backgroundImageBlur : other.backgroundImageBlur,
      fontFamily: t < 0.5 ? fontFamily : other.fontFamily,
      player: NoraPlayerTokens.lerp(player, other.player, t),
    );
  }

  /// 序列化为主题包 JSON,与 [fromJson] 的格式一一对应。
  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'id': id,
    'name': name,
    'brightness': brightness.name,
    'colors': colors.toJson(),
    'typo': typo.toJson(),
    'space': space.toJson(),
    'shape': shape.toJson(),
    'heights': heights.toJson(),
    'motion': motion.toJson(),
    'components': components.toJson(),
    'glass': glass.toJson(),
    if (backgroundImage != null) 'backgroundImage': backgroundImage,
    if (backgroundImageOpacity != 0.3) 'backgroundImageOpacity': backgroundImageOpacity,
    if (backgroundImageBlur != 0.0) 'backgroundImageBlur': backgroundImageBlur,
    if (fontFamily != null) 'fontFamily': fontFamily,
    'player': player.toJson(),
  };

  /// 从主题包 JSON 构造,缺失部分回退到 [fallback]。
  ///
  /// **内置主题也走这条路径**,保证「内置 = 可安装」同构:任何能被内置主题
  /// 表达的外观,第三方主题包都能表达。
  factory NoraThemeTokens.fromJson(
    Map<String, dynamic> json, {
    NoraThemeTokens? fallback,
  }) {
    final base = fallback ?? lightFallback;

    Map<String, dynamic>? asMap(Object? raw) => raw is Map
        ? raw.map((k, v) => MapEntry(k.toString(), v))
        : null;

    // 读取 schemaVersion，默认为 1
    final jsonSchemaVersion = json['schemaVersion'] is int
        ? json['schemaVersion'] as int
        : 1;

    final colorsRaw = asMap(json['colors']);
    final colors = colorsRaw == null
        ? base.colors
        : NoraColorTokens.fromJson(colorsRaw, fallback: base.colors);

    final typoRaw = asMap(json['typo']);
    final spaceRaw = asMap(json['space']);
    final shapeRaw = asMap(json['shape']);
    final heightsRaw = asMap(json['heights']);

    final space = spaceRaw == null
        ? base.space
        : NoraSpace.fromJson(spaceRaw, fallback: base.space);
    final shape = shapeRaw == null
        ? base.shape
        : NoraShape.fromJson(shapeRaw, fallback: base.shape);

    // 背景图片相关字段
    final backgroundImage = json['backgroundImage'] is String
        ? json['backgroundImage'] as String
        : null;
    final backgroundImageOpacity = json['backgroundImageOpacity'] is num
        ? (json['backgroundImageOpacity'] as num).toDouble()
        : 0.3;
    final backgroundImageBlur = json['backgroundImageBlur'] is num
        ? (json['backgroundImageBlur'] as num).toDouble()
        : 0.0;

    // 自定义字体
    final fontFamily = json['fontFamily'] is String
        ? json['fontFamily'] as String
        : null;

    // 应用字体到排版系统
    final typo = typoRaw == null
        ? base.typo
        : NoraTypeTokens.fromJson(typoRaw, fallback: base.typo);
    final typoWithFont = fontFamily != null ? typo.withFontFamily(fontFamily) : typo;

    // 解析播放器配置
    final playerRaw = asMap(json['player']);
    final player = playerRaw == null
        ? base.player
        : NoraPlayerTokens.fromJson(playerRaw, fallback: base.player);

    // === Schema v1/v2 分支处理 ===
    final NoraMotion motion;
    final NoraComponentTokens components;
    final NoraGlassTokens glass;

    if (jsonSchemaVersion >= 2) {
      // v2: 从 JSON 读取 motion/components/glass
      final motionRaw = asMap(json['motion']);
      motion = motionRaw == null
          ? base.motion
          : NoraMotion.fromJson(motionRaw, fallback: base.motion);

      final componentsRaw = asMap(json['components']);
      components = componentsRaw == null
          ? NoraComponentTokens.derived(space: space, shape: shape)
          : NoraComponentTokens.fromJson(componentsRaw, space: space, shape: shape);

      final glassRaw = asMap(json['glass']);
      glass = glassRaw == null
          ? NoraGlassTokens.standard
          : NoraGlassTokens.fromJson(glassRaw);
    } else {
      // v1: 使用 fallback
      motion = base.motion;
      components = NoraComponentTokens.derived(space: space, shape: shape);
      glass = NoraGlassTokens.standard;
    }

    // 解析 brightness，支持 light 和 dark
    Brightness parsedBrightness = Brightness.light;
    if (json['brightness'] is String) {
      final brightnessStr = json['brightness'] as String;
      if (brightnessStr == 'dark') {
        parsedBrightness = Brightness.dark;
      }
    }

    return NoraThemeTokens(
      id: json['id'] is String ? json['id'] as String : base.id,
      name: json['name'] is String ? json['name'] as String : base.name,
      brightness: parsedBrightness,
      colors: colors,
      typo: typoWithFont,
      space: space,
      shape: shape,
      heights: heightsRaw == null
          ? base.heights
          : NoraHeights.fromJson(heightsRaw, fallback: base.heights),
      elevation: NoraElevation.standard(colors.shadow),
      motion: motion,
      components: components,
      glass: glass,
      backgroundImage: backgroundImage,
      backgroundImageOpacity: backgroundImageOpacity,
      backgroundImageBlur: backgroundImageBlur,
      fontFamily: fontFamily,
      player: player,
    );
  }
}

/// 主题包解析 / 校验失败的可读原因。用于「从本地安装」的错误提示 ——
/// 校验失败绝不半应用,只回一条可展示的原因。
class NoraThemeBundleException implements Exception {
  /// [message] 必须是可直接展示给用户的中文原因,[detail] 仅供调试。
  const NoraThemeBundleException(this.message, {this.detail});

  /// 可展示的错误摘要。
  final String message;
  /// 可选的技术细节,用于日志与调试提示。
  final String? detail;

  /// 组合摘要与细节的可读文本。
  @override
  String toString() => detail == null
      ? 'NoraThemeBundleException: $message'
      : 'NoraThemeBundleException: $message ($detail)';
}

/// 取值入口的**短名别名**。
///
/// 页面里写 `NoraTokens.of(context)` 而不是 `NoraThemeTokens.of(context)`:
/// 这个表达式会在几乎每个 widget 的 `build()` 里出现一次,名字短一半的
/// 收益是可读性上的,而不是审美上的。
///
/// 用 `typedef` 而不是新建子类 —— 子类会成为一个**不同的类型**,导致
/// `Theme.of(context).extension<NoraThemeTokens>()` 查不到用别名构造的扩展。
/// 别名则在类型系统里完全等价,两者可以互相赋值、互相传给泛型参数。
typedef NoraTokens = NoraThemeTokens;
