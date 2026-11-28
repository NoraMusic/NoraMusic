import 'package:flutter/painting.dart';

/// 排版角色。页面按**角色**取样式,不写 `fontSize:` 字面量。
///
/// 用枚举而非散落的 getter,是为了让主题包可以只覆写其中几项,
/// 也让静态检查能枚举「必须覆盖的排版角色」集合。
enum NoraTypeRole {
  /// 28 / w700 / -0.5 —— Tab 根页大标题。
  display,

  /// 22 / w700 / -0.2 —— 播放器歌名、详情页标题。
  title,

  /// 17 / w600 —— 区块标题。
  heading,

  /// 15 / w500 / 1.4 —— 列表主行、按钮。
  body,

  /// 15 / w600 —— 当前播放行、强调文本。
  bodyStrong,

  /// 13 / w400 / 1.4 —— 列表副行、描述。
  caption,

  /// 11 / w500 / +0.3 / tabular —— 导航标签、徽标。
  label,

  /// 13 / w600 / tabular —— 时长、进度、计数。
  numeric,
}

/// 排版 token。全部字号 **必须** 集中在此,禁止在 `lib/features/**` 与
/// `lib/designsystem/**` 内出现 `fontSize: <数字>`。
///
/// 字体族留空 = 使用系统字体(不引入 `assets/fonts/`);层级完全由
/// 字号 / 字重 / 字距 / 行高建立。
class NoraTypeTokens {
  /// 构造全部排版角色的样式;八个角色均必填。
  const NoraTypeTokens({
    required this.display,
    required this.title,
    required this.heading,
    required this.body,
    required this.bodyStrong,
    required this.caption,
    required this.label,
    required this.numeric,
  });

  /// 八个排版角色的样式,与 [NoraTypeRole] 一一对应。
  final TextStyle display;
  final TextStyle title;
  final TextStyle heading;
  final TextStyle body;
  final TextStyle bodyStrong;
  final TextStyle caption;
  final TextStyle label;
  final TextStyle numeric;

  /// 紧凑工具栏的居中标题，沿用区块标题的字体与行高。
  TextStyle get toolbarTitle =>
      heading.copyWith(fontSize: 18, fontWeight: FontWeight.w600);

  /// 默认浅色主题的排版规格(§6.3)。
  static const NoraTypeTokens light = NoraTypeTokens(
    display: TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
      height: 1.2,
    ),
    title: TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.2,
      height: 1.25,
    ),
    heading: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.3),
    body: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, height: 1.4),
    bodyStrong: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.4,
    ),
    caption: TextStyle(fontSize: 13, fontWeight: FontWeight.w400, height: 1.4),
    label: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.3,
      height: 1.2,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
    numeric: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 1.2,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
  );

  /// 按角色取样式。组件内部写 `tokens.type.of(NoraTypeRole.body)`。
  TextStyle of(NoraTypeRole role) => switch (role) {
    NoraTypeRole.display => display,
    NoraTypeRole.title => title,
    NoraTypeRole.heading => heading,
    NoraTypeRole.body => body,
    NoraTypeRole.bodyStrong => bodyStrong,
    NoraTypeRole.caption => caption,
    NoraTypeRole.label => label,
    NoraTypeRole.numeric => numeric,
  };

  /// 角色 → 样式的完整映射,序列化与遍历都以它为准。
  Map<NoraTypeRole, TextStyle> get byRole => {
    NoraTypeRole.display: display,
    NoraTypeRole.title: title,
    NoraTypeRole.heading: heading,
    NoraTypeRole.body: body,
    NoraTypeRole.bodyStrong: bodyStrong,
    NoraTypeRole.caption: caption,
    NoraTypeRole.label: label,
    NoraTypeRole.numeric: numeric,
  };

  /// 用 [fontFamily] 覆写全部角色的字体族。第三方主题若自带字体资源,
  /// 走这一处即可整体换字体。
  NoraTypeTokens withFontFamily(String? fontFamily) {
    TextStyle apply(TextStyle s) => s.copyWith(fontFamily: fontFamily);
    return NoraTypeTokens(
      display: apply(display),
      title: apply(title),
      heading: apply(heading),
      body: apply(body),
      bodyStrong: apply(bodyStrong),
      caption: apply(caption),
      label: apply(label),
      numeric: apply(numeric),
    );
  }

  /// 用单一颜色覆写全部角色。整体性场景用(如沉浸页全白文字);
  /// 常规页面不要用 —— 颜色应由 `NoraColorTokens` 在使用处显式给出,
  /// 否则主题切换时颜色会散落在 typography 里不可追踪。
  NoraTypeTokens withColor(Color color) {
    TextStyle apply(TextStyle s) => s.copyWith(color: color);
    return NoraTypeTokens(
      display: apply(display),
      title: apply(title),
      heading: apply(heading),
      body: apply(body),
      bodyStrong: apply(bodyStrong),
      caption: apply(caption),
      label: apply(label),
      numeric: apply(numeric),
    );
  }

  /// 复制并覆写部分角色样式。
  NoraTypeTokens copyWith({
    TextStyle? display,
    TextStyle? title,
    TextStyle? heading,
    TextStyle? body,
    TextStyle? bodyStrong,
    TextStyle? caption,
    TextStyle? label,
    TextStyle? numeric,
  }) => NoraTypeTokens(
    display: display ?? this.display,
    title: title ?? this.title,
    heading: heading ?? this.heading,
    body: body ?? this.body,
    bodyStrong: bodyStrong ?? this.bodyStrong,
    caption: caption ?? this.caption,
    label: label ?? this.label,
    numeric: numeric ?? this.numeric,
  );

  /// 在两套排版之间逐角色插值,用于主题切换过渡。
  static NoraTypeTokens lerp(NoraTypeTokens a, NoraTypeTokens b, double t) =>
      NoraTypeTokens(
        display: TextStyle.lerp(a.display, b.display, t)!,
        title: TextStyle.lerp(a.title, b.title, t)!,
        heading: TextStyle.lerp(a.heading, b.heading, t)!,
        body: TextStyle.lerp(a.body, b.body, t)!,
        bodyStrong: TextStyle.lerp(a.bodyStrong, b.bodyStrong, t)!,
        caption: TextStyle.lerp(a.caption, b.caption, t)!,
        label: TextStyle.lerp(a.label, b.label, t)!,
        numeric: TextStyle.lerp(a.numeric, b.numeric, t)!,
      );

  /// 按角色名序列化,输出与主题包 JSON 的 `typo` 段一致。
  Map<String, dynamic> toJson() => {
    for (final entry in byRole.entries)
      entry.key.name: _textStyleToJson(entry.value),
  };

  /// 从主题包 JSON 构造。未给出的角色回退到 [fallback]。
  factory NoraTypeTokens.fromJson(
    Map<String, dynamic> json, {
    required NoraTypeTokens fallback,
  }) {
    TextStyle read(String key, TextStyle fb) {
      final raw = json[key];
      return raw is Map ? _textStyleFromJson(raw, fb) : fb;
    }

    return NoraTypeTokens(
      display: read('display', fallback.display),
      title: read('title', fallback.title),
      heading: read('heading', fallback.heading),
      body: read('body', fallback.body),
      bodyStrong: read('bodyStrong', fallback.bodyStrong),
      caption: read('caption', fallback.caption),
      label: read('label', fallback.label),
      numeric: read('numeric', fallback.numeric),
    );
  }

  /// 只序列化主题包关心的样式字段,避免输出冗余键。
  static Map<String, dynamic> _textStyleToJson(TextStyle s) => {
    if (s.fontFamily != null) 'fontFamily': s.fontFamily,
    if (s.fontSize != null) 'fontSize': s.fontSize,
    if (s.fontWeight != null) 'fontWeight': s.fontWeight!.value,
    if (s.letterSpacing != null) 'letterSpacing': s.letterSpacing,
    if (s.height != null) 'height': s.height,
  };

  /// 在 [fallback] 基础上叠加 JSON 中给出的字段;未提供的字段保持回退值。
  static TextStyle _textStyleFromJson(
    Map raw,
    TextStyle fallback,
  ) => fallback.copyWith(
    fontFamily: raw['fontFamily'] is String ? raw['fontFamily'] as String : null,
    fontSize: raw['fontSize'] is num
        ? (raw['fontSize'] as num).toDouble()
        : null,
    fontWeight: raw['fontWeight'] is num
        ? FontWeight.values.firstWhere(
            (w) => w.value == (raw['fontWeight'] as num).toInt(),
            orElse: () => fallback.fontWeight ?? FontWeight.w400,
          )
        : null,
    letterSpacing: raw['letterSpacing'] is num
        ? (raw['letterSpacing'] as num).toDouble()
        : null,
    height: raw['height'] is num ? (raw['height'] as num).toDouble() : null,
  );
}
