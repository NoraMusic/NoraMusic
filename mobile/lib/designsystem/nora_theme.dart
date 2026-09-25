import 'package:flutter/material.dart';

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
  static const small = BorderRadius.all(Radius.circular(4));
  static const item = BorderRadius.all(Radius.circular(8));
  static const overlay = BorderRadius.all(Radius.circular(16));
}

@immutable
class NoraColors extends ThemeExtension<NoraColors> {
  const NoraColors({
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.textPrimary,
    required this.textSecondary,
    required this.textDisabled,
    required this.accent,
    required this.accentContainer,
    required this.success,
    required this.warning,
    required this.error,
    required this.onError,
    required this.divider,
    required this.scrim,
  });

  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color textPrimary;
  final Color textSecondary;
  final Color textDisabled;
  final Color accent;
  final Color accentContainer;
  final Color success;
  final Color warning;
  final Color error;
  final Color onError;
  final Color divider;
  final Color scrim;

  static NoraColors of(BuildContext context) =>
      Theme.of(context).extension<NoraColors>()!;

  @override
  NoraColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceVariant,
    Color? textPrimary,
    Color? textSecondary,
    Color? textDisabled,
    Color? accent,
    Color? accentContainer,
    Color? success,
    Color? warning,
    Color? error,
    Color? onError,
    Color? divider,
    Color? scrim,
  }) => NoraColors(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceVariant: surfaceVariant ?? this.surfaceVariant,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    textDisabled: textDisabled ?? this.textDisabled,
    accent: accent ?? this.accent,
    accentContainer: accentContainer ?? this.accentContainer,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    error: error ?? this.error,
    onError: onError ?? this.onError,
    divider: divider ?? this.divider,
    scrim: scrim ?? this.scrim,
  );

  @override
  NoraColors lerp(ThemeExtension<NoraColors>? other, double t) {
    if (other is! NoraColors) return this;
    return NoraColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textDisabled: Color.lerp(textDisabled, other.textDisabled, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentContainer: Color.lerp(accentContainer, other.accentContainer, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      onError: Color.lerp(onError, other.onError, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
    );
  }
}

abstract final class NoraTheme {
  static final light = _build(Brightness.light);
  static final dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF14737B),
      brightness: brightness,
      surface: dark ? const Color(0xFF171D1D) : const Color(0xFFF7F8F6),
      error: dark ? const Color(0xFFFFB4AB) : const Color(0xFFBA1A1A),
    );
    final colors = NoraColors(
      background: scheme.surface,
      surface: dark ? const Color(0xFF232B2A) : Colors.white,
      surfaceVariant: dark ? const Color(0xFF303936) : const Color(0xFFEBEFEC),
      textPrimary: scheme.onSurface,
      textSecondary: dark ? const Color(0xFFB5C4BE) : const Color(0xFF4B5B55),
      textDisabled: dark ? const Color(0xFF899791) : const Color(0xFF68766F),
      accent: scheme.primary,
      accentContainer: scheme.primaryContainer,
      success: dark ? const Color(0xFF81D6AA) : const Color(0xFF146B3C),
      warning: dark ? const Color(0xFFFFD27B) : const Color(0xFF805500),
      error: scheme.error,
      onError: scheme.onError,
      divider: scheme.outlineVariant,
      scrim: scheme.scrim,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.background,
      extensions: [colors],
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.textPrimary,
        surfaceTintColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(color: colors.divider, thickness: 1),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: NoraRadii.item),
      ),
      dialogTheme: const DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: NoraRadii.overlay),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: const RoundedRectangleBorder(borderRadius: NoraRadii.item),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
    );
  }
}
