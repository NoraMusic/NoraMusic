import 'package:flutter/material.dart';

import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 旧主题符号的**兼容薄壳**。
///
/// 真正的主题在 `lib/theme/` —— 本文件只做一件事:把新 token 适配成
/// 仍在被 50 个文件读取的 [NoraThemeExtension],让页面可以按相位逐个
/// 迁移到 `NoraTokens.of(context)`,而不是一次性改完 214 个文件。
///
/// **新代码不要用这里的任何东西。** 相位 D 会连同 [NoraColors] /
/// [NoraSpacing] / [NoraRadii] 一起删除;`NoraTheme.light` 符号本身
/// 需要保留到测试断言全部改写完毕。
abstract final class NoraTheme {
  /// 当前唯一主题。委托给 `lib/theme/builtin/nora_light_theme.dart`。
  static ThemeData get light => _lightThemeData;

  /// **已废弃**:本期只实现浅色一套,系统深色模式不在范围内。
  ///
  /// 仍然返回可用的浅色 `ThemeData`(而不是抛异常),因为若干既有测试
  /// 会传 `NoraTheme.dark` 验证「同一页面在不同主题下都能渲染」。返回
  /// 浅色让这些测试继续有效,只是不再有意义地覆盖深色分支。
  @Deprecated('深色主题已下线,本期只有浅色一套。改用 NoraTheme.light')
  static ThemeData get dark => _lightThemeData;

  static final ThemeData _lightThemeData = const NoraLightTheme().build();
}

/// 旧调色板常量。**仅供尚未迁移的页面读取**,值已改为新浅色主题的语义色。
///
/// 保留这些名字而不是直接删掉,是为了让「换了主题系统」这件事不表现为
/// 编译失败的雪崩。每个常量的注释里标了它在 `NoraColorTokens` 里的对应项。
@Deprecated('用 NoraTokens.of(context).colors —— 见 lib/theme/tokens/')
abstract final class NoraColors {
  // 背景:新系统用单层纯色底,不再有整页渐变。两个渐变常量保留为
  // 「同一个 canvas 色的两段」,让仍读 backgroundGradient 的页面
  // 渲染成平色而不是崩掉。
  @Deprecated('新主题不使用整页渐变')
  static const bgGradientLight = [_canvas, _canvas];

  @Deprecated('深色主题已下线')
  static const bgGradientDark = [_canvas, _canvas];

  static const _canvas = Color(0xFFFAF9F7);

  /// → `NoraColorTokens.surface`
  static const surfaceLight = Color(0xFFFFFFFF);

  @Deprecated('深色主题已下线')
  static const surfaceDark = Color(0xFFFFFFFF);

  /// → `NoraColorTokens.surfaceSunken`
  static const surfaceVariantLight = Color(0xFFF2F0EC);

  @Deprecated('深色主题已下线')
  static const surfaceVariantDark = Color(0xFFF2F0EC);

  /// → `NoraColorTokens.hairline`
  static const borderLight = Color(0x12000000);

  @Deprecated('深色主题已下线')
  static const borderDark = Color(0x12000000);

  /// → `NoraColorTokens.textPrimary`
  static const textPrimaryLight = Color(0xFF17181A);

  @Deprecated('深色主题已下线')
  static const textPrimaryDark = Color(0xFF17181A);

  /// → `NoraColorTokens.textSecondary`
  static const textSecondaryLight = Color(0xFF6B6E76);

  @Deprecated('深色主题已下线')
  static const textSecondaryDark = Color(0xFF6B6E76);

  /// → `NoraColorTokens.accent`
  static const accentLight = Color(0xFF2F6BFF);

  @Deprecated('深色主题已下线')
  static const accentDark = Color(0xFF2F6BFF);

  /// **已取消**:新主题只有单点强调色,不再有第二个强调色。
  /// 保留为 accent 本身,让旧页面的双色渐变退化成单色。
  @Deprecated('新主题只有单点强调色')
  static const accentSecondaryLight = Color(0xFF2F6BFF);

  @Deprecated('新主题只有单点强调色')
  static const accentSecondaryDark = Color(0xFF2F6BFF);

  /// → `NoraColorTokens.success`
  static const success = Color(0xFF1F9D5B);

  /// → `NoraColorTokens.warning`
  static const warning = Color(0xFFC77A16);

  /// → `NoraColorTokens.danger`
  static const error = Color(0xFFD64545);

  /// → `NoraColorTokens.rankFirst`
  static const rank1 = Color(0xFFE0A32E);

  /// → `NoraColorTokens.rankSecond`
  static const rank2 = Color(0xFF9AA3AF);

  /// → `NoraColorTokens.rankThird`
  static const rank3 = Color(0xFFC08457);

  /// **已取消**:新主题不做多色奖牌渐变,统一用 rank 单色。
  @Deprecated('用 rank1/rank2/rank3 单色')
  static const medalGold = [rank1, rank1];

  @Deprecated('用 rank1/rank2/rank3 单色')
  static const medalSilver = [rank2, rank2];

  @Deprecated('用 rank1/rank2/rank3 单色')
  static const medalBronze = [rank3, rank3];

  /// → `NoraColorTokens.rankFirst`
  static const favPink = Color(0xFFFF4081); // Material Pink A200

  /// → `NoraColorTokens.canvasElevated`(导航 / 迷你播放器磨砂面)
  static const glassLight = Color(0xEBFFFFFF);

  @Deprecated('深色主题已下线')
  static const glassDark = Color(0xEBFFFFFF);

  /// **已取消**:新主题只用两级 elevation,不用旧的多层大阴影。
  @Deprecated('用 NoraTokens.of(context).elevation')
  static List<BoxShadow> get cardShadow => const [];
}

/// 旧间距常量。→ `NoraTokens.of(context).space`
@Deprecated('用 NoraTokens.of(context).space')
abstract final class NoraSpacing {
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
}

/// 旧圆角常量。→ `NoraTokens.of(context).shape`
@Deprecated('用 NoraTokens.of(context).shape')
abstract final class NoraRadii {
  @Deprecated('用 shape.sm')
  static const small = BorderRadius.all(Radius.circular(10));
  @Deprecated('用 shape.md')
  static const medium = BorderRadius.all(Radius.circular(14));
  @Deprecated('用 shape.lg')
  static const large = BorderRadius.all(Radius.circular(20));
  @Deprecated('用 shape.rPill')
  static const full = BorderRadius.all(Radius.circular(999));
}

/// 旧扩展。**值全部来自新 token**,所以换主题时这些页面也会跟着变 ——
/// 这是刻意的:兼容层不该冻结出一套「只有老页面看得到」的视觉。
///
/// 尚未迁移的页面在相位 B/C 逐批改为直接读 `NoraTokens.of(context)`,
/// 届时本类删除。
@Deprecated('用 NoraTokens.of(context) —— 见 lib/theme/tokens/')
@immutable
class NoraThemeExtension extends ThemeExtension<NoraThemeExtension> {
  const NoraThemeExtension({
    required this.backgroundGradient,
    required this.surface,
    required this.surfaceVariant,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.accentSecondary,
    required this.success,
    required this.warning,
    required this.error,
  });

  /// 从新 token 适配一份旧扩展。
  factory NoraThemeExtension.fromTokens(NoraThemeTokens t) {
    final c = t.colors;
    return NoraThemeExtension(
      // 单层纯色底的两段 —— 旧页面的渐变因此退化为平色。
      backgroundGradient: [c.canvas, c.canvas],
      surface: c.surface,
      surfaceVariant: c.surfaceSunken,
      border: c.hairline,
      textPrimary: c.textPrimary,
      textSecondary: c.textSecondary,
      accent: c.accent,
      // 新主题无第二强调色,退化为同一个值(旧页面的双色渐变随之单色化)。
      accentSecondary: c.accent,
      success: c.success,
      warning: c.warning,
      error: c.danger,
    );
  }

  final List<Color> backgroundGradient;
  final Color surface;
  final Color surfaceVariant;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;
  final Color accentSecondary;
  final Color success;
  final Color warning;
  final Color error;

  /// **已简化**:新主题不做整页氛围渐变,返回纯色底的四段。
  List<Color> get sourceBackgroundGradient => [
    backgroundGradient.last,
    backgroundGradient.last,
    backgroundGradient.last,
    backgroundGradient.last,
  ];

  /// **已简化**:双色动作渐变取消,返回 accent 的单色两段。
  List<Color> get sourceActionGradient => [accent, accent];

  /// 读旧扩展。**缺失时不再抛异常**,改用默认浅色 token 适配 ——
  /// 裸 `MaterialApp`(部分测试)下页面也应能渲染。
  static NoraThemeExtension of(BuildContext context) {
    final ext = Theme.of(context).extension<NoraThemeExtension>();
    if (ext != null) return ext;
    return NoraThemeExtension.fromTokens(NoraThemeTokens.of(context));
  }

  Color sourceStatusForeground(Color color) =>
      backgroundGradient.last.computeLuminance() > 0.5
      ? Color.alphaBlend(textPrimary.withValues(alpha: 0.6), color)
      : color;

  @override
  NoraThemeExtension copyWith({
    List<Color>? backgroundGradient,
    Color? surface,
    Color? surfaceVariant,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? accent,
    Color? accentSecondary,
    Color? success,
    Color? warning,
    Color? error,
  }) => NoraThemeExtension(
    backgroundGradient: backgroundGradient ?? this.backgroundGradient,
    surface: surface ?? this.surface,
    surfaceVariant: surfaceVariant ?? this.surfaceVariant,
    border: border ?? this.border,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    accent: accent ?? this.accent,
    accentSecondary: accentSecondary ?? this.accentSecondary,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    error: error ?? this.error,
  );

  @override
  NoraThemeExtension lerp(ThemeExtension<NoraThemeExtension>? other, double t) {
    if (other is! NoraThemeExtension) return this;
    return NoraThemeExtension(
      backgroundGradient: _lerpGradient(
        backgroundGradient,
        other.backgroundGradient,
        t,
      ),
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSecondary: Color.lerp(accentSecondary, other.accentSecondary, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
    );
  }
}

/// 主题切换时背景渐变逐色平滑过渡;长度不一致时退回阶梯切换
List<Color> _lerpGradient(List<Color> a, List<Color> b, double t) {
  if (a.length != b.length) return t < 0.5 ? a : b;
  return [for (var i = 0; i < a.length; i++) Color.lerp(a[i], b[i], t)!];
}

/// 把新 token 挂上 [NoraThemeExtension] 旧扩展。
///
/// 新 `ThemeData` 里没有旧扩展,而旧页面 `NoraThemeExtension.of` 会去
/// 读它。[NoraThemeExtension.of] 已经带了兜底,这个函数供需要显式构造
/// 旧扩展的场景(测试、`device_preview`)使用。
NoraThemeExtension legacyExtensionFor(NoraThemeTokens tokens) =>
    NoraThemeExtension.fromTokens(tokens);
