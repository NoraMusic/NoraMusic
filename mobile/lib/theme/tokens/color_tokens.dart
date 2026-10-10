import 'package:flutter/painting.dart';

/// 语义色彩 token。
///
/// 页面与组件**不得**直接写 `Color(0x…)` / `Colors.*`;一律经
/// `NoraTokens.of(context).colors` 取值。这样一套主题只需替换本对象的数据,
/// 组件代码零改动(见 docs 中的主题架构说明)。
///
/// 命名遵循「角色」而非「外观」:`accent` 而不是 `blue`,`danger` 而不是 `red`。
/// 第三方主题可以给出完全不同的色相而不影响语义。
class NoraColorTokens {
  /// 构造完整语义色板;除 [favorite] 外全部字段必填。
  const NoraColorTokens({
    required this.canvas,
    required this.canvasElevated,
    required this.surface,
    required this.surfaceVariant,
    required this.surfaceSunken,
    required this.hairline,
    required this.hairlineStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textOnAccent,
    required this.accent,
    required this.accentPress,
    required this.accentSubtle,
    required this.success,
    required this.successSubtle,
    required this.warning,
    required this.warningSubtle,
    required this.danger,
    required this.dangerSubtle,
    required this.scrim,
    required this.shadow,
    required this.currentPlaying,
    required this.rankFirst,
    required this.rankSecond,
    required this.rankThird,
    this.favorite = defaultFavorite,
  });

  /// 页面底色。整个应用只有这一层背景,不使用整页渐变。
  final Color canvas;

  /// 需要「浮起」的表面(悬浮导航、迷你播放器、弹层)。
  final Color canvasElevated;

  /// 卡片/输入框底。
  final Color surface;

  /// 表面变体色，用于需要与 surface 区分的次要表面元素。
  final Color surfaceVariant;

  /// 内嵌区域(搜索框底、chip 底、封面占位)。
  final Color surfaceSunken;

  /// 1px 分隔线(低噪)。
  final Color hairline;

  /// 输入框/选中态描边,比 [hairline] 稍强。
  final Color hairlineStrong;

  /// 主要文字。
  final Color textPrimary;

  /// 副信息文字。
  final Color textSecondary;

  /// 时间戳、禁用态。
  final Color textTertiary;

  /// 强调色实底之上的文字色。
  final Color textOnAccent;

  /// 唯一强调色。只用于当前播放项 / 主操作 / 选中态。
  final Color accent;

  /// 强调色按下态。
  final Color accentPress;

  /// 强调色的低饱和底(选中行底、chip 选中底)。
  final Color accentSubtle;

  /// 状态色及其低饱和底:成功 / 警告 / 危险,用于反馈类着色。
  final Color success;
  final Color successSubtle;
  final Color warning;
  final Color warningSubtle;
  final Color danger;
  final Color dangerSubtle;

  /// 弹层遮罩。
  final Color scrim;

  /// 阴影基色(配合 `NoraElevation` 的 alpha 使用)。
  final Color shadow;

  /// 当前播放态的强调(可与 [accent] 不同,便于主题单独控制)。
  final Color currentPlaying;

  /// 排行榜前三名的名次色。
  final Color rankFirst;
  final Color rankSecond;
  final Color rankThird;

  /// 收藏 / 喜欢态(红心)。未覆写时用 [defaultFavorite]。
  final Color favorite;

  /// 主题未覆写 [favorite] 时使用的默认红心色。
  static const Color defaultFavorite = Color(0xFFFF4081);

  /// 成员色板。房间成员按索引取色,取代原先写死在 application 层的
  /// `memberPalette`。第三方主题可覆写,未覆写时用这组中性色。
  static const List<Color> memberPalette = [
    Color(0xFF2F6BFF),
    Color(0xFF1F9D5B),
    Color(0xFFC77A16),
    Color(0xFFD64545),
    Color(0xFF7A4DD6),
    Color(0xFF0E8FA8),
  ];

  /// 按索引取成员色,越界自动回绕。
  static Color memberColor(int index) =>
      memberPalette[index % memberPalette.length];

  /// 在 [base] 上取 [alpha] 透明度版本。用于把语义色转成「低饱和底」
  /// (例如 `accentSubtle`)而不必为每个语义色再定义一个 token。
  static Color tint(Color base, double alpha) =>
      base.withValues(alpha: alpha.clamp(0.0, 1.0));

  /// 复制并覆写部分颜色字段,未传字段保持原值。
  NoraColorTokens copyWith({
    Color? canvas,
    Color? canvasElevated,
    Color? surface,
    Color? surfaceVariant,
    Color? surfaceSunken,
    Color? hairline,
    Color? hairlineStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? textOnAccent,
    Color? accent,
    Color? accentPress,
    Color? accentSubtle,
    Color? success,
    Color? successSubtle,
    Color? warning,
    Color? warningSubtle,
    Color? danger,
    Color? dangerSubtle,
    Color? scrim,
    Color? shadow,
    Color? currentPlaying,
    Color? rankFirst,
    Color? rankSecond,
    Color? rankThird,
    Color? favorite,
  }) => NoraColorTokens(
    canvas: canvas ?? this.canvas,
    canvasElevated: canvasElevated ?? this.canvasElevated,
    surface: surface ?? this.surface,
    surfaceVariant: surfaceVariant ?? this.surfaceVariant,
    surfaceSunken: surfaceSunken ?? this.surfaceSunken,
    hairline: hairline ?? this.hairline,
    hairlineStrong: hairlineStrong ?? this.hairlineStrong,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    textTertiary: textTertiary ?? this.textTertiary,
    textOnAccent: textOnAccent ?? this.textOnAccent,
    accent: accent ?? this.accent,
    accentPress: accentPress ?? this.accentPress,
    accentSubtle: accentSubtle ?? this.accentSubtle,
    success: success ?? this.success,
    successSubtle: successSubtle ?? this.successSubtle,
    warning: warning ?? this.warning,
    warningSubtle: warningSubtle ?? this.warningSubtle,
    danger: danger ?? this.danger,
    dangerSubtle: dangerSubtle ?? this.dangerSubtle,
    scrim: scrim ?? this.scrim,
    shadow: shadow ?? this.shadow,
    currentPlaying: currentPlaying ?? this.currentPlaying,
    rankFirst: rankFirst ?? this.rankFirst,
    rankSecond: rankSecond ?? this.rankSecond,
    rankThird: rankThird ?? this.rankThird,
    favorite: favorite ?? this.favorite,
  );

  /// 在两套色板之间逐字段插值,用于主题切换过渡。
  static NoraColorTokens lerp(NoraColorTokens a, NoraColorTokens b, double t) =>
      NoraColorTokens(
        canvas: Color.lerp(a.canvas, b.canvas, t)!,
        canvasElevated: Color.lerp(a.canvasElevated, b.canvasElevated, t)!,
        surface: Color.lerp(a.surface, b.surface, t)!,
        surfaceVariant: Color.lerp(a.surfaceVariant, b.surfaceVariant, t)!,
        surfaceSunken: Color.lerp(a.surfaceSunken, b.surfaceSunken, t)!,
        hairline: Color.lerp(a.hairline, b.hairline, t)!,
        hairlineStrong: Color.lerp(a.hairlineStrong, b.hairlineStrong, t)!,
        textPrimary: Color.lerp(a.textPrimary, b.textPrimary, t)!,
        textSecondary: Color.lerp(a.textSecondary, b.textSecondary, t)!,
        textTertiary: Color.lerp(a.textTertiary, b.textTertiary, t)!,
        textOnAccent: Color.lerp(a.textOnAccent, b.textOnAccent, t)!,
        accent: Color.lerp(a.accent, b.accent, t)!,
        accentPress: Color.lerp(a.accentPress, b.accentPress, t)!,
        accentSubtle: Color.lerp(a.accentSubtle, b.accentSubtle, t)!,
        success: Color.lerp(a.success, b.success, t)!,
        successSubtle: Color.lerp(a.successSubtle, b.successSubtle, t)!,
        warning: Color.lerp(a.warning, b.warning, t)!,
        warningSubtle: Color.lerp(a.warningSubtle, b.warningSubtle, t)!,
        danger: Color.lerp(a.danger, b.danger, t)!,
        dangerSubtle: Color.lerp(a.dangerSubtle, b.dangerSubtle, t)!,
        scrim: Color.lerp(a.scrim, b.scrim, t)!,
        shadow: Color.lerp(a.shadow, b.shadow, t)!,
        currentPlaying: Color.lerp(a.currentPlaying, b.currentPlaying, t)!,
        rankFirst: Color.lerp(a.rankFirst, b.rankFirst, t)!,
        rankSecond: Color.lerp(a.rankSecond, b.rankSecond, t)!,
        rankThird: Color.lerp(a.rankThird, b.rankThird, t)!,
        favorite: Color.lerp(a.favorite, b.favorite, t)!,
      );

  /// 序列化为主题包用的映射(颜色为 hex 字符串)。
  Map<String, dynamic> toJson() => {
    'canvas': _hex(canvas),
    'canvasElevated': _hex(canvasElevated),
    'surface': _hex(surface),
    'surfaceVariant': _hex(surfaceVariant),
    'surfaceSunken': _hex(surfaceSunken),
    'hairline': _hex(hairline),
    'hairlineStrong': _hex(hairlineStrong),
    'textPrimary': _hex(textPrimary),
    'textSecondary': _hex(textSecondary),
    'textTertiary': _hex(textTertiary),
    'textOnAccent': _hex(textOnAccent),
    'accent': _hex(accent),
    'accentPress': _hex(accentPress),
    'accentSubtle': _hex(accentSubtle),
    'success': _hex(success),
    'successSubtle': _hex(successSubtle),
    'warning': _hex(warning),
    'warningSubtle': _hex(warningSubtle),
    'danger': _hex(danger),
    'dangerSubtle': _hex(dangerSubtle),
    'scrim': _hex(scrim),
    'shadow': _hex(shadow),
    'currentPlaying': _hex(currentPlaying),
    'rankFirst': _hex(rankFirst),
    'rankSecond': _hex(rankSecond),
    'rankThird': _hex(rankThird),
    'favorite': _hex(favorite),
  };

  /// 从主题包 JSON 构造。缺失字段回退到 [fallback](通常是内置主题),
  /// 保证第三方主题包不必写全所有键即可生效。
  factory NoraColorTokens.fromJson(
    Map<String, dynamic> json, {
    required NoraColorTokens fallback,
  }) => NoraColorTokens(
    canvas: _color(json['canvas']) ?? fallback.canvas,
    canvasElevated: _color(json['canvasElevated']) ?? fallback.canvasElevated,
    surface: _color(json['surface']) ?? fallback.surface,
    surfaceVariant: _color(json['surfaceVariant']) ?? fallback.surfaceVariant,
    surfaceSunken: _color(json['surfaceSunken']) ?? fallback.surfaceSunken,
    hairline: _color(json['hairline']) ?? fallback.hairline,
    hairlineStrong: _color(json['hairlineStrong']) ?? fallback.hairlineStrong,
    textPrimary: _color(json['textPrimary']) ?? fallback.textPrimary,
    textSecondary: _color(json['textSecondary']) ?? fallback.textSecondary,
    textTertiary: _color(json['textTertiary']) ?? fallback.textTertiary,
    textOnAccent: _color(json['textOnAccent']) ?? fallback.textOnAccent,
    accent: _color(json['accent']) ?? fallback.accent,
    accentPress: _color(json['accentPress']) ?? fallback.accentPress,
    accentSubtle: _color(json['accentSubtle']) ?? fallback.accentSubtle,
    success: _color(json['success']) ?? fallback.success,
    successSubtle: _color(json['successSubtle']) ?? fallback.successSubtle,
    warning: _color(json['warning']) ?? fallback.warning,
    warningSubtle: _color(json['warningSubtle']) ?? fallback.warningSubtle,
    danger: _color(json['danger']) ?? fallback.danger,
    dangerSubtle: _color(json['dangerSubtle']) ?? fallback.dangerSubtle,
    scrim: _color(json['scrim']) ?? fallback.scrim,
    shadow: _color(json['shadow']) ?? fallback.shadow,
    currentPlaying: _color(json['currentPlaying']) ?? fallback.currentPlaying,
    rankFirst: _color(json['rankFirst']) ?? fallback.rankFirst,
    rankSecond: _color(json['rankSecond']) ?? fallback.rankSecond,
    rankThird: _color(json['rankThird']) ?? fallback.rankThird,
    favorite: _color(json['favorite']) ?? fallback.favorite,
  );

  /// 按全部颜色字段逐一比较相等。
  @override
  bool operator ==(Object other) =>
      other is NoraColorTokens &&
      other.canvas == canvas &&
      other.canvasElevated == canvasElevated &&
      other.surface == surface &&
      other.surfaceSunken == surfaceSunken &&
      other.hairline == hairline &&
      other.hairlineStrong == hairlineStrong &&
      other.textPrimary == textPrimary &&
      other.textSecondary == textSecondary &&
      other.textTertiary == textTertiary &&
      other.textOnAccent == textOnAccent &&
      other.accent == accent &&
      other.accentPress == accentPress &&
      other.accentSubtle == accentSubtle &&
      other.success == success &&
      other.successSubtle == successSubtle &&
      other.warning == warning &&
      other.warningSubtle == warningSubtle &&
      other.danger == danger &&
      other.dangerSubtle == dangerSubtle &&
      other.scrim == scrim &&
      other.shadow == shadow &&
      other.currentPlaying == currentPlaying &&
      other.rankFirst == rankFirst &&
      other.rankSecond == rankSecond &&
      other.rankThird == rankThird &&
      other.favorite == favorite;

  /// 与 == 保持一致的全字段哈希。
  @override
  int get hashCode => Object.hashAll([
    canvas,
    canvasElevated,
    surface,
    surfaceSunken,
    hairline,
    hairlineStrong,
    textPrimary,
    textSecondary,
    textTertiary,
    textOnAccent,
    accent,
    accentPress,
    accentSubtle,
    success,
    successSubtle,
    warning,
    warningSubtle,
    danger,
    dangerSubtle,
    scrim,
    shadow,
    currentPlaying,
    rankFirst,
    rankSecond,
    rankThird,
    favorite,
  ]);

  /// 序列化为 `#AARRGGBB`。
  static String _hex(Color c) {
    final v =
        ((c.a * 255).round() << 24) |
        ((c.r * 255).round() << 16) |
        ((c.g * 255).round() << 8) |
        (c.b * 255).round();
    return '#${v.toRadixString(16).padLeft(8, '0').toUpperCase()}';
  }

  /// 解析 `#RGB` / `#RRGGBB` / `#AARRGGBB`(可带前导 `#`)。非法输入返回 null。
  static Color? _color(Object? raw) {
    if (raw is! String) return null;
    var hex = raw.trim();
    if (hex.startsWith('#')) hex = hex.substring(1);
    if (hex.length == 3) {
      hex = hex.split('').map((c) => '$c$c').join();
    }
    if (hex.length == 6) hex = 'FF$hex';
    if (hex.length != 8) return null;
    final value = int.tryParse(hex, radix: 16);
    return value == null ? null : Color(value);
  }
}
