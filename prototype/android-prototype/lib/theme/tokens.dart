import 'package:flutter/material.dart';

// 原型 easing
const kEase = Cubic(0.32, 0.72, 0.24, 1.0);
const kEaseSpring = Cubic(0.34, 1.4, 0.4, 1.0);

// 圆角
const kRadiusS = 10.0;
const kRadiusM = 16.0;
const kRadiusL = 22.0;

class AppColors {
  final bool isDark;
  final Color bg;
  final Color bg2;
  final Color surface;
  final Color surface2;
  final Color surfaceBorder;
  final Color text;
  final Color text2;
  final Color accent;
  final Color accent2;
  final Color glass;
  final Color glassBorder;
  final Color danger;
  final Color warn;
  final Color ok;
  final List<BoxShadow> shadow;

  const AppColors._({
    required this.isDark,
    required this.bg,
    required this.bg2,
    required this.surface,
    required this.surface2,
    required this.surfaceBorder,
    required this.text,
    required this.text2,
    required this.accent,
    required this.accent2,
    required this.glass,
    required this.glassBorder,
    required this.danger,
    required this.warn,
    required this.ok,
    required this.shadow,
  });

  static const dark = AppColors._(
    isDark: true,
    bg: Color(0xFF0B0E13),
    bg2: Color(0xFF12161D),
    surface: Color(0x0AFFFFFF),
    surface2: Color(0x12FFFFFF),
    surfaceBorder: Color(0x0FFFFFFF),
    text: Color(0xFFE8ECF1),
    text2: Color(0xFF8A94A6),
    accent: Color(0xFF3B82F6),
    accent2: Color(0xFF22D3EE),
    glass: Color(0xB812161D),
    glassBorder: Color(0x14FFFFFF),
    danger: Color(0xFFF87171),
    warn: Color(0xFFFBBF24),
    ok: Color(0xFF34D399),
    shadow: [
      BoxShadow(color: Color(0x47000000), blurRadius: 28, offset: Offset(0, 8)),
    ],
  );

  static const light = AppColors._(
    isDark: false,
    bg: Color(0xFFF7F6F3),
    bg2: Color(0xFFEFF1F5),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEFF1F5),
    surfaceBorder: Color(0x0D000000),
    text: Color(0xFF1A2230),
    text2: Color(0xFF5B6575),
    accent: Color(0xFF2563EB),
    accent2: Color(0xFF0891B2),
    glass: Color(0xB8FFFFFF),
    glassBorder: Color(0x1F000000),
    danger: Color(0xFFF87171),
    warn: Color(0xFFFBBF24),
    ok: Color(0xFF34D399),
    shadow: [
      BoxShadow(color: Color(0x1A1E283C), blurRadius: 24, offset: Offset(0, 8)),
    ],
  );

  LinearGradient get bgGrad => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [bg, bg2],
  );

  LinearGradient get accentGrad => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accent2],
  );

  // 收藏粉 / 排名色 / 奖牌渐变(与原型一致,两种主题相同)
  static const favPink = Color(0xFFF43F5E);
  static const rank1 = Color(0xFFF6C453);
  static const rank2 = Color(0xFFC0CBDB);
  static const rank3 = Color(0xFFD89A6B);
  static const medalGold = [Color(0xFFF6C453), Color(0xFFE8940A)];
  static const medalSilver = [Color(0xFFD7DEE8), Color(0xFF96A3B5)];
  static const medalBronze = [Color(0xFFE0A377), Color(0xFFB06A3B)];
  static const hotDot = [Color(0xFFF59E0B), Color(0xFFEF4444)];

  // 徽章配色
  Color get planBadgeBg => accent.withValues(alpha: 0.14);
  Color get planBadgeBorder => accent.withValues(alpha: 0.3);
  Color get planBadgeText => isDark ? const Color(0xFF7FB3FF) : accent;
  Color get warnBadgeBg => warn.withValues(alpha: 0.12);
  Color get warnBadgeBorder => warn.withValues(alpha: 0.3);
  Color get dangerBadgeBg => danger.withValues(alpha: 0.12);
  Color get dangerBadgeBorder => danger.withValues(alpha: 0.3);
  Color get okBadgeBg => ok.withValues(alpha: 0.12);
  Color get okBadgeBorder => ok.withValues(alpha: 0.3);
}

// 全局访问:由 AppState 驱动,main.dart 中赋值
AppColors C = AppColors.dark;

TextStyle ts(
  double size, {
  FontWeight w = FontWeight.w400,
  Color? color,
  double? height,
  double? ls,
}) => TextStyle(
  fontSize: size,
  fontWeight: w,
  color: color ?? C.text,
  height: height,
  letterSpacing: ls,
  decoration: TextDecoration.none,
);

// 数字等宽(tabular-nums)
TextStyle numTs(double size, {FontWeight w = FontWeight.w400, Color? color}) =>
    TextStyle(
      fontSize: size,
      fontWeight: w,
      color: color ?? C.text,
      decoration: TextDecoration.none,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

// 等宽字体(日志/路径)
TextStyle monoTs(double size, {FontWeight w = FontWeight.w400, Color? color}) =>
    TextStyle(
      fontSize: size,
      fontWeight: w,
      color: color ?? C.text,
      fontFamily: 'monospace',
      decoration: TextDecoration.none,
    );
