import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/theme/tokens/color_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 一套主题 = 一个 [AppTheme] 实现。
///
/// 主题只产出两样东西:**token 数据**(`NoraThemeTokens`)与**由 token 反向
/// 填充的 `ThemeData`**。页面与组件永远不读 `Theme.of(context).colorScheme`
/// 做视觉决策 —— 那样 Material 默认值会从缝里漏进来,换主题时就会看到
/// 「一半新一半旧」。Material 内建组件(`Switch` / `Slider` / `AlertDialog` /
/// `showLicensePage`)的一致性由 [buildThemeData] 统一保证。
///
/// 内置主题与第三方主题包走**完全相同**的构建路径(见 `NoraThemeTokens.fromJson`),
/// 因此「内置主题能表达的,主题包都能表达」是一个结构性事实,而不是约定。
abstract interface class AppTheme {
  /// 稳定 id。持久化与「已安装主题」索引的键。
  String get id;

  /// 展示名。
  String get name;

  /// 一句话描述,用于主题商店列表。
  String get description;

  /// 主题来源。决定它能否被卸载。
  AppThemeSource get source;

  /// 该主题的完整 token。
  NoraThemeTokens get tokens;

  /// 产出可直接交给 `MaterialApp.theme` 的 `ThemeData`。
  ///
  /// [onChanged] 留给主题内部需要触发重建的场景(例如系统字体缩放变化),
  /// 常规主题传 null 即可。
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

/// 主题来源。
enum AppThemeSource {
  /// 随应用内置,不可卸载。
  builtin,

  /// 用户从本地文件安装。
  local,

  /// 从在线主题商店下载。
  remote,

  /// 从公开 HTTPS 链接下载并保存在本地。
  onlineLink,
}

/// 把一套 token 反向填充成 `ThemeData`。
///
/// **这是 token → Material 的唯一映射点。** 所有 Material 内建组件的观感都
/// 由这里决定,所以新主题不需要逐个组件去补样式。
ThemeData buildThemeData(NoraThemeTokens t) {
  final c = t.colors;
  final textTheme = _textTheme(t);
  final transitions = NoraPageTransitionsBuilder(
    pageEnterDuration: t.motion.pageTransition,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: t.brightness,
    colorScheme: _colorScheme(t),
    scaffoldBackgroundColor: c.canvas,
    canvasColor: c.canvas,
    cardColor: c.surface,
    dividerColor: c.hairline,
    shadowColor: c.shadow,
    // 统一去除 Android 亮斑火花涟漪，采用克制的 iOS 风格微弱高亮。
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: c.textPrimary.withValues(
      alpha: t.brightness == Brightness.dark ? 0.045 : 0.03,
    ),
    hoverColor: c.textPrimary.withValues(
      alpha: t.brightness == Brightness.dark ? 0.03 : 0.02,
    ),
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    extensions: [t],
    visualDensity: VisualDensity.standard,

    // 触控目标:全站不小于 48,配合单手操作。
    materialTapTargetSize: MaterialTapTargetSize.padded,

    appBarTheme: AppBarThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: t.heights.appBarCompact,
      iconTheme: IconThemeData(color: c.textPrimary, size: t.heights.iconLg),
      titleTextStyle: t.typo.heading.copyWith(color: c.textPrimary),
    ),

    // Material 页面共用 GoRouter 的转场，并读取当前主题的入场时长。
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: transitions,
        TargetPlatform.iOS: transitions,
        TargetPlatform.macOS: transitions,
        TargetPlatform.windows: transitions,
        TargetPlatform.linux: transitions,
      },
    ),

    // 底部弹层:顶部圆角 + 纯色面(不做玻璃)。
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.canvasElevated,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: c.canvasElevated,
      modalBarrierColor: t.brightness == Brightness.dark
          ? Colors.black.withValues(alpha: 0.34)
          : Colors.black.withValues(alpha: 0.10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(t.components.sheet.radius),
        ),
      ),
    ),

    dialogTheme: DialogThemeData(
      backgroundColor: c.canvasElevated,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.components.dialog.radius),
      ),
      titleTextStyle: t.typo.heading.copyWith(color: c.textPrimary),
      contentTextStyle: t.typo.caption.copyWith(color: c.textSecondary),
    ),

    cardTheme: CardThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: t.shape.rMd),
    ),

    dividerTheme: DividerThemeData(
      color: c.hairline,
      thickness: t.components.list.dividerThickness,
      space: t.components.list.dividerThickness,
    ),

    // 按钮:主按钮走 accent 实底、胶囊形、48 高。
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.accent,
        foregroundColor: c.textOnAccent,
        disabledBackgroundColor: c.surfaceSunken,
        disabledForegroundColor: c.textTertiary,
        minimumSize: Size(0, t.components.button.height),
        padding: EdgeInsets.symmetric(horizontal: t.components.button.paddingH),
        textStyle: t.typo.bodyStrong,
        shape: RoundedRectangleBorder(borderRadius: t.shape.rPill),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.textPrimary,
        backgroundColor: c.surface.withValues(
          alpha: t.brightness == Brightness.dark ? 0.55 : 0.72,
        ),
        minimumSize: Size(0, t.components.button.tonalHeight),
        padding: EdgeInsets.symmetric(horizontal: t.components.button.paddingH),
        textStyle: t.typo.bodyStrong,
        side: BorderSide(color: c.hairlineStrong),
        shape: RoundedRectangleBorder(borderRadius: t.shape.rPill),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accent,
        minimumSize: Size(0, t.components.button.ghostHeight),
        padding: EdgeInsets.symmetric(horizontal: t.components.button.paddingH),
        textStyle: t.typo.bodyStrong,
        shape: RoundedRectangleBorder(borderRadius: t.shape.rPill),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: c.textPrimary,
        minimumSize: Size.square(t.heights.touchTarget),
        // 图标按钮的可见背景由组件自己决定;这里只保证触控目标与色。
        highlightColor: c.accentSubtle,
      ),
    ),

    // 开关:激活态用 accent,拇指恒为白;禁用态柔化色彩避免仍呈高亮状态。
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        final disabled = states.contains(WidgetState.disabled);
        final selected = states.contains(WidgetState.selected);
        if (disabled) {
          if (selected) {
            return Colors.white.withValues(
              alpha: t.brightness == Brightness.dark ? 0.48 : 0.88,
            );
          }
          return c.surface.withValues(alpha: 0.80);
        }
        return selected ? Colors.white : c.surface;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        final disabled = states.contains(WidgetState.disabled);
        final selected = states.contains(WidgetState.selected);
        if (disabled) {
          return selected
              ? c.accent.withValues(alpha: 0.28)
              : c.surfaceSunken.withValues(alpha: 0.65);
        }
        return selected ? c.accent : c.surfaceSunken;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        final disabled = states.contains(WidgetState.disabled);
        final selected = states.contains(WidgetState.selected);
        if (selected) return Colors.transparent;
        return disabled ? c.hairline : c.hairlineStrong;
      }),
      trackOutlineWidth: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? 0 : 1,
      ),
    ),

    sliderTheme: SliderThemeData(
      trackHeight: t.components.player.progressThickness,
      activeTrackColor: c.accent,
      inactiveTrackColor: c.surfaceSunken,
      thumbColor: Colors.white,
      overlayColor: c.accentSubtle,
      thumbShape: RoundSliderThumbShape(
        enabledThumbRadius: t.components.player.thumbSize / 2,
        elevation: 0,
        pressedElevation: 0,
      ),
      overlayShape: RoundSliderOverlayShape(
        overlayRadius: t.components.player.thumbSize,
      ),
      trackShape: const RoundedRectSliderTrackShape(),
    ),

    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.accent,
      linearTrackColor: c.surfaceSunken,
      circularTrackColor: c.surfaceSunken,
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.07)
          : c.surface.withValues(alpha: 0.62),
      isDense: true,
      contentPadding: EdgeInsets.symmetric(
        horizontal: t.components.input.paddingH,
        vertical: t.space.md,
      ),
      hintStyle: t.typo.body.copyWith(color: c.textTertiary),
      border: OutlineInputBorder(
        borderRadius: t.shape.rSm,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: t.shape.rSm,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: t.shape.rSm,
        borderSide: BorderSide(
          color: c.accent.withValues(alpha: 0.55),
          width: 1.0,
        ),
      ),
    ),

    chipTheme: ChipThemeData(
      backgroundColor: c.surfaceSunken,
      selectedColor: c.accentSubtle,
      side: BorderSide.none,
      labelStyle: t.typo.caption.copyWith(color: c.textPrimary),
      secondaryLabelStyle: t.typo.caption.copyWith(color: c.textSecondary),
      shape: RoundedRectangleBorder(borderRadius: t.shape.rPill),
      elevation: 0,
      pressElevation: 0,
    ),

    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.textPrimary,
      contentTextStyle: t.typo.body.copyWith(color: c.canvas),
      actionTextColor: c.accent,
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: t.shape.rMd),
    ),

    listTileTheme: ListTileThemeData(
      iconColor: c.textSecondary,
      textColor: c.textPrimary,
      titleTextStyle: t.typo.body.copyWith(color: c.textPrimary),
      subtitleTextStyle: t.typo.caption.copyWith(color: c.textSecondary),
      minVerticalPadding: t.space.md,
    ),

    popupMenuTheme: PopupMenuThemeData(
      color: c.canvasElevated.withValues(
        alpha: t.brightness == Brightness.dark ? 0.90 : 0.88,
      ),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: t.shape.rMd,
        side: BorderSide(color: c.hairline, width: 0.8),
      ),
      textStyle: t.typo.body.copyWith(color: c.textPrimary),
    ),

    tabBarTheme: TabBarThemeData(
      labelColor: c.accent,
      unselectedLabelColor: c.textSecondary,
      indicatorColor: c.accent,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: c.hairline,
      labelStyle: t.typo.bodyStrong,
      unselectedLabelStyle: t.typo.body,
    ),

    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.accentSubtle
              : c.surfaceSunken,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.accent
              : c.textSecondary,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? BorderSide(color: NoraColorTokens.tint(c.accent, 0.25))
              : BorderSide.none,
        ),
        textStyle: WidgetStatePropertyAll(t.typo.body),
        minimumSize: WidgetStatePropertyAll(Size(0, t.heights.touchTarget)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: t.shape.rPill),
        ),
      ),
    ),

    // 细滚动条;列表本身默认不显示滚动条。
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(c.hairlineStrong),
      thickness: const WidgetStatePropertyAll(3),
      radius: const Radius.circular(2),
      interactive: false,
    ),
  );
}

/// token → `ColorScheme`。
///
/// 只填 Material 会用到的角色;`surfaceContainer*` 系列映射到 canvas/surface
/// 的三级明度,保证 `Dialog` / `Menu` / `NavigationBar` 等内建组件的底色
/// 与本设计系统的层次一致。
ColorScheme _colorScheme(NoraThemeTokens t) {
  final c = t.colors;
  return ColorScheme(
    brightness: t.brightness,
    primary: c.accent,
    onPrimary: c.textOnAccent,
    primaryContainer: c.accentSubtle,
    onPrimaryContainer: c.accent,
    secondary: c.textSecondary,
    onSecondary: c.textOnAccent,
    secondaryContainer: c.surfaceSunken,
    onSecondaryContainer: c.textPrimary,
    tertiary: c.accent,
    onTertiary: c.textOnAccent,
    tertiaryContainer: c.accentSubtle,
    onTertiaryContainer: c.accent,
    error: c.danger,
    onError: c.textOnAccent,
    errorContainer: c.dangerSubtle,
    onErrorContainer: c.danger,
    surface: c.canvas,
    onSurface: c.textPrimary,
    surfaceDim: c.canvas,
    surfaceBright: c.canvasElevated,
    surfaceContainerLowest: c.canvasElevated,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surfaceSunken,
    surfaceContainerHighest: c.surfaceSunken,
    onSurfaceVariant: c.textSecondary,
    outline: c.hairlineStrong,
    outlineVariant: c.hairline,
    shadow: c.shadow,
    scrim: c.scrim,
    inverseSurface: c.textPrimary,
    onInverseSurface: c.canvas,
    inversePrimary: c.accent,
    surfaceTint: Colors.transparent,
  );
}

/// token → `TextTheme`。补上当前完全缺失的排版层。
///
/// `bodySmall` / `labelSmall` 等 Material 槽位映射到最近的设计角色,
/// 这样内建组件(如 `SnackBar`、`InputDecoration` 默认值)不会漏出
/// Material 的 14/16px 默认字号。
TextTheme _textTheme(NoraThemeTokens t) {
  final c = t.colors;
  final ty = t.typo;
  final fontFamily = t.fontFamily;

  return TextTheme(
    displayLarge: ty.display.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    displayMedium: ty.display.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    displaySmall: ty.title.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    headlineLarge: ty.title.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    headlineMedium: ty.title.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    headlineSmall: ty.heading.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    titleLarge: ty.heading.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    titleMedium: ty.bodyStrong.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    titleSmall: ty.body.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    bodyLarge: ty.body.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    bodyMedium: ty.body.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    bodySmall: ty.caption.copyWith(color: c.textSecondary, fontFamily: fontFamily),
    labelLarge: ty.bodyStrong.copyWith(color: c.textPrimary, fontFamily: fontFamily),
    labelMedium: ty.label.copyWith(color: c.textSecondary, fontFamily: fontFamily),
    labelSmall: ty.label.copyWith(color: c.textTertiary, fontFamily: fontFamily),
  );
}

/// 由 token 直接构造一个 [AppTheme]。内置主题用它,避免为每套主题写一个类。
class TokenAppTheme implements AppTheme {
  /// 直接以 token 数据构成一套主题;可选覆盖描述与来源。
  const TokenAppTheme({
    required this.tokens,
    this.source = AppThemeSource.builtin,
    this.customDescription,
  });

  /// 该主题的完整 token,构造时给定。
  @override
  final NoraThemeTokens tokens;

  /// 主题来源,默认内置。
  @override
  final AppThemeSource source;

  /// 覆盖默认描述。为空时 [description] 返回空串。
  final String? customDescription;

  /// 稳定 id,透传自 token。
  @override
  String get id => tokens.id;

  /// 展示名,透传自 token。
  @override
  String get name => tokens.name;

  /// 一句话描述,未提供自定义描述时为空串。
  @override
  String get description => customDescription ?? '';

  /// 由 token 构建 `ThemeData`。
  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

/// 供调试与测试使用:一行摘要,便于确认当前生效的是哪一套主题。
extension AppThemeSummary on AppTheme {
  /// 一行摘要文本,包含名称、id 与 canvas/accent 的 hex。
  String get summary =>
      '$name($id) canvas=${tokens.colors.canvas.toARGB32().toRadixString(16)} '
      'accent=${tokens.colors.accent.toARGB32().toRadixString(16)}';
}
