import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';

/// NoraMusic design tokens matching the prototype visual style.
abstract final class NoraColors {
  // Background gradient(对齐原型的近中性底色,蓝色氛围由光斑层提供)
  static const bgGradientLight = [Color(0xFFF7F6F3), Color(0xFFEFF1F5)];
  static const bgGradientDark = [Color(0xFF0B0E13), Color(0xFF12161D)];

  // Surface colors
  static const surfaceLight = Color(0xFFFFFFFF);
  static const surfaceDark = Color(0x0AFFFFFF);
  static const surfaceVariantLight = Color(0xFFEFF1F5);
  static const surfaceVariantDark = Color(0x12FFFFFF);

  // Border
  static const borderLight = Color(0x0D000000);
  static const borderDark = Color(0x0FFFFFFF);

  // Text
  static const textPrimaryLight = Color(0xFF1A2230);
  static const textPrimaryDark = Color(0xFFE8ECF1);
  static const textSecondaryLight = Color(0xFF5B6575);
  static const textSecondaryDark = Color(0xFF8A94A6);

  // Accent gradient
  static const accentLight = Color(0xFF2563EB);
  static const accentDark = Color(0xFF3B82F6);
  static const accentSecondaryLight = Color(0xFF0891B2);
  static const accentSecondaryDark = Color(0xFF22D3EE);

  // Semantic
  static const success = Color(0xFF34D399);
  static const warning = Color(0xFFFBBF24);
  static const error = Color(0xFFF87171);

  // Medal colors
  static const medalGold = [Color(0xFFF6C453), Color(0xFFE8940A)];
  static const medalSilver = [Color(0xFFD7DEE8), Color(0xFF96A3B5)];
  static const medalBronze = [Color(0xFFE0A377), Color(0xFFB06A3B)];

  // Favorite pink
  static const favPink = Color(0xFFF43F5E);

  // Rank colors (top 3)
  static const rank1 = Color(0xFFF6C453);
  static const rank2 = Color(0xFFC0CBDB);
  static const rank3 = Color(0xFFD89A6B);

  // Floating bars (mini player / bottom nav)
  static const glassLight = Color(0xE6FFFFFF);
  static const glassDark = Color(0xE612161D);

  static List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.08),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];
}

abstract final class NoraSpacing {
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
}

abstract final class NoraRadii {
  static const small = BorderRadius.all(Radius.circular(8));
  static const medium = BorderRadius.all(Radius.circular(16));
  static const large = BorderRadius.all(Radius.circular(22));
  static const full = BorderRadius.all(Radius.circular(999));
}

abstract final class NoraTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  /// 根据自定义主题配置构建ThemeData
  static ThemeData buildFromConfig(
    Brightness brightness, {
    List<Color>? accentColors,
    List<Color>? backgroundGradient,
  }) {
    final isDark = brightness == Brightness.dark;

    // 使用自定义颜色或默认颜色
    final effectiveAccent = accentColors ??
        (isDark
            ? [NoraColors.accentDark, NoraColors.accentSecondaryDark]
            : [NoraColors.accentLight, NoraColors.accentSecondaryLight]);

    final effectiveBackground = backgroundGradient ??
        (isDark ? NoraColors.bgGradientDark : NoraColors.bgGradientLight);

    return _build(
      brightness,
      accentPrimary: effectiveAccent[0],
      accentSecondary: effectiveAccent.length > 1
          ? effectiveAccent[1]
          : effectiveAccent[0],
      backgroundGradient: effectiveBackground,
    );
  }

  static ThemeData _build(
    Brightness brightness, {
    Color? accentPrimary,
    Color? accentSecondary,
    List<Color>? backgroundGradient,
  }) {
    final isDark = brightness == Brightness.dark;

    final effectiveAccentPrimary = accentPrimary ??
        (isDark ? NoraColors.accentDark : NoraColors.accentLight);
    final effectiveAccentSecondary = accentSecondary ??
        (isDark ? NoraColors.accentSecondaryDark : NoraColors.accentSecondaryLight);
    final effectiveBackground = backgroundGradient ??
        (isDark ? NoraColors.bgGradientDark : NoraColors.bgGradientLight);

    final scheme = ColorScheme.fromSeed(
      seedColor: effectiveAccentPrimary,
      brightness: brightness,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme.copyWith(
        surface: isDark ? NoraColors.surfaceDark : NoraColors.surfaceLight,
        onSurface: isDark
            ? NoraColors.textPrimaryDark
            : NoraColors.textPrimaryLight,
      ),
      scaffoldBackgroundColor: effectiveBackground[0],
      extensions: [
        NoraThemeExtension(
          backgroundGradient: effectiveBackground,
          surface: isDark ? NoraColors.surfaceDark : NoraColors.surfaceLight,
          surfaceVariant: isDark
              ? NoraColors.surfaceVariantDark
              : NoraColors.surfaceVariantLight,
          border: isDark ? NoraColors.borderDark : NoraColors.borderLight,
          textPrimary: isDark
              ? NoraColors.textPrimaryDark
              : NoraColors.textPrimaryLight,
          textSecondary: isDark
              ? NoraColors.textSecondaryDark
              : NoraColors.textSecondaryLight,
          accent: effectiveAccentPrimary,
          accentSecondary: effectiveAccentSecondary,
          success: NoraColors.success,
          warning: NoraColors.warning,
          error: NoraColors.error,
        ),
      ],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: isDark
            ? NoraColors.textPrimaryDark
            : NoraColors.textPrimaryLight,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: isDark ? NoraColors.surfaceDark : NoraColors.surfaceLight,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: NoraRadii.medium),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: const RoundedRectangleBorder(borderRadius: NoraRadii.medium),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}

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

  /// Source management keeps the header neutral and reserves blue/cyan for controls.
  List<Color> get sourceBackgroundGradient => [
    backgroundGradient.last,
    Color.alphaBlend(accent.withValues(alpha: 0.16), backgroundGradient.last),
    Color.alphaBlend(
      accentSecondary.withValues(alpha: 0.12),
      backgroundGradient.last,
    ),
    backgroundGradient.last,
  ];

  List<Color> get sourceActionGradient => [
    Color.alphaBlend(
      NoraColors.textPrimaryLight.withValues(alpha: 0.18),
      accent,
    ),
    Color.alphaBlend(
      NoraColors.textPrimaryLight.withValues(alpha: 0.5),
      accentSecondary,
    ),
  ];

  static NoraThemeExtension of(BuildContext context) =>
      Theme.of(context).extension<NoraThemeExtension>()!;

  Color sourceStatusForeground(Color color) =>
      backgroundGradient.last.computeLuminance() > 0.5
      ? Color.alphaBlend(
          NoraColors.textPrimaryLight.withValues(alpha: 0.6),
          color,
        )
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
