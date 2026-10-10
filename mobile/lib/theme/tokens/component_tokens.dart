import 'dart:ui';
import 'package:flutter/foundation.dart';

import 'color_tokens.dart';
import 'player_scene_tokens.dart';
import 'space_tokens.dart';

export 'player_scene_tokens.dart';

/// 单个组件族的样式 token。
///
/// 每个族只声明**能被主题影响**的属性:形态(圆角/高度/内边距/描边/阴影)。
/// 颜色与文字样式不在这里 —— 它们分别从 [NoraColorTokens] 与
/// `NoraTypeTokens` 取,组件在构建时组合。这样主题包不必重复声明颜色。
@immutable
class NoraButtonTokens {
  /// 构造按钮形态;默认即 [standard]。
  const NoraButtonTokens({
    this.height = 48,
    this.tonalHeight = 44,
    this.ghostHeight = 44,
    this.paddingH = 20,
    this.iconGap = 8,
    this.iconSize = 20,
    this.borderWidth = 0,
  });

  /// 主按钮高度。
  final double height;

  /// 次按钮(tonal)高度。
  final double tonalHeight;

  /// 幽灵按钮高度。
  final double ghostHeight;

  /// 按钮水平内边距、图标与文字的间隙及图标尺寸。
  final double paddingH;
  final double iconGap;
  final double iconSize;

  /// 描边宽度。默认浅色主题的主/次按钮为 0(实底/低饱和底,不描边);
  /// 幽灵按钮若需要描边由主题单独给出。
  final double borderWidth;

  /// 标准按钮形态。
  static const NoraButtonTokens standard = NoraButtonTokens();

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
        'height': height,
        'tonalHeight': tonalHeight,
        'ghostHeight': ghostHeight,
        'paddingH': paddingH,
        'iconGap': iconGap,
        'iconSize': iconSize,
        'borderWidth': borderWidth,
      };

  /// 从映射构造,缺失字段使用默认值。
  factory NoraButtonTokens.fromJson(Map<String, dynamic> json) =>
      NoraButtonTokens(
        height: (json['height'] as num?)?.toDouble() ?? 48,
        tonalHeight: (json['tonalHeight'] as num?)?.toDouble() ?? 44,
        ghostHeight: (json['ghostHeight'] as num?)?.toDouble() ?? 44,
        paddingH: (json['paddingH'] as num?)?.toDouble() ?? 20,
        iconGap: (json['iconGap'] as num?)?.toDouble() ?? 8,
        iconSize: (json['iconSize'] as num?)?.toDouble() ?? 20,
        borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0,
      );
}

/// chip 形态 token:高度、内边距、图标与描边。
@immutable
class NoraChipTokens {
  /// 构造 chip 形态;默认即 [standard]。
  const NoraChipTokens({
    this.height = 34,
    this.paddingH = 14,
    this.gap = 6,
    this.iconSize = 16,
    this.borderWidth = 0,
    this.selectedBorderWidth = 1,
    this.radiusFactor = 1.0,
  });

  /// chip 的高度、水平内边距、元素间隙与图标尺寸。
  final double height;
  final double paddingH;
  final double gap;
  final double iconSize;
  final double borderWidth;
  final double selectedBorderWidth;

  /// 圆角倍率:1.0 = pill。允许主题给出更方的 chip。
  final double radiusFactor;

  /// 标准 chip 形态。
  static const NoraChipTokens standard = NoraChipTokens();

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
        'height': height,
        'paddingH': paddingH,
        'gap': gap,
        'iconSize': iconSize,
        'borderWidth': borderWidth,
        'selectedBorderWidth': selectedBorderWidth,
        'radiusFactor': radiusFactor,
      };

  /// 从映射构造,缺失字段使用默认值。
  factory NoraChipTokens.fromJson(Map<String, dynamic> json) => NoraChipTokens(
        height: (json['height'] as num?)?.toDouble() ?? 34,
        paddingH: (json['paddingH'] as num?)?.toDouble() ?? 14,
        gap: (json['gap'] as num?)?.toDouble() ?? 6,
        iconSize: (json['iconSize'] as num?)?.toDouble() ?? 16,
        borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0,
        selectedBorderWidth: (json['selectedBorderWidth'] as num?)?.toDouble() ?? 1,
        radiusFactor: (json['radiusFactor'] as num?)?.toDouble() ?? 1.0,
      );
}

/// 输入框形态 token:高度、内边距与描边。
@immutable
class NoraInputTokens {
  /// 构造输入框形态;默认即 [standard]。
  const NoraInputTokens({
    this.height = 48,
    this.paddingH = 16,
    this.borderWidth = 0,
    this.focusedBorderWidth = 1,
    this.iconSize = 20,
    this.gap = 10,
  });

  /// 输入框高度、水平内边距、常态/聚焦描边宽度与前后缀图标参数。
  final double height;
  final double paddingH;
  final double borderWidth;
  final double focusedBorderWidth;
  final double iconSize;
  final double gap;

  /// 标准输入框形态。
  static const NoraInputTokens standard = NoraInputTokens();

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
        'height': height,
        'paddingH': paddingH,
        'borderWidth': borderWidth,
        'focusedBorderWidth': focusedBorderWidth,
        'iconSize': iconSize,
        'gap': gap,
      };

  /// 从映射构造,缺失字段使用默认值。
  factory NoraInputTokens.fromJson(Map<String, dynamic> json) => NoraInputTokens(
        height: (json['height'] as num?)?.toDouble() ?? 48,
        paddingH: (json['paddingH'] as num?)?.toDouble() ?? 16,
        borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0,
        focusedBorderWidth: (json['focusedBorderWidth'] as num?)?.toDouble() ?? 1,
        iconSize: (json['iconSize'] as num?)?.toDouble() ?? 20,
        gap: (json['gap'] as num?)?.toDouble() ?? 10,
      );
}

/// 列表行形态 token:分隔线、封面与播放指示条。
@immutable
class NoraListTokens {
  /// 构造列表形态;默认即 [standard]。
  const NoraListTokens({
    this.showDividers = true,
    this.dividerIndent = 0,
    this.dividerThickness = 1,
    this.coverSize = 48,
    this.coverRadius = 10,
    this.gap = 12,
    this.leadingBarWidth = 3,
    this.leadingBarRadius = 2,
  });

  /// 行间是否画 1px hairline。首行与末行不画。
  final bool showDividers;

  /// 分隔线左侧缩进(0 = 与页面内边距对齐开始)。
  final double dividerIndent;

  /// 分隔线粗细。
  final double dividerThickness;

  /// 列表行封面边长。
  final double coverSize;

  /// 列表行封面圆角。
  final double coverRadius;

  /// 封面与文字之间的间距。
  final double gap;

  /// 当前播放行左侧竖条宽度。0 = 不画竖条。
  final double leadingBarWidth;
  /// 播放指示条的圆角半径。
  final double leadingBarRadius;

  /// 标准列表形态。
  static const NoraListTokens standard = NoraListTokens();

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
        'showDividers': showDividers,
        'dividerIndent': dividerIndent,
        'dividerThickness': dividerThickness,
        'coverSize': coverSize,
        'coverRadius': coverRadius,
        'gap': gap,
        'leadingBarWidth': leadingBarWidth,
        'leadingBarRadius': leadingBarRadius,
      };

  /// 从映射构造,缺失字段使用默认值。
  factory NoraListTokens.fromJson(Map<String, dynamic> json) => NoraListTokens(
        showDividers: json['showDividers'] as bool? ?? true,
        dividerIndent: (json['dividerIndent'] as num?)?.toDouble() ?? 0,
        dividerThickness: (json['dividerThickness'] as num?)?.toDouble() ?? 1,
        coverSize: (json['coverSize'] as num?)?.toDouble() ?? 48,
        coverRadius: (json['coverRadius'] as num?)?.toDouble() ?? 10,
        gap: (json['gap'] as num?)?.toDouble() ?? 12,
        leadingBarWidth: (json['leadingBarWidth'] as num?)?.toDouble() ?? 3,
        leadingBarRadius: (json['leadingBarRadius'] as num?)?.toDouble() ?? 2,
      );
}

/// 底部导航栏形态 token:图标、指示器与磨砂参数。
@immutable
class NoraNavTokens {
  /// 构造导航栏形态;默认即 [standard]。
  const NoraNavTokens({
    this.iconSize = 24,
    this.selectedIconSize = 24,
    this.labelGap = 3,
    this.indicatorHeight = 32,
    this.indicatorWidth = 64,
    this.blurSigma = 12,
    this.surfaceOpacity = 0.92,
    this.hairlineWidth = 1,
  });

  /// 常态/选中图标尺寸与图标和标签的间隙。
  final double iconSize;
  final double selectedIconSize;
  final double labelGap;

  /// 选中态胶囊指示器尺寸。
  final double indicatorHeight;
  /// 指示器宽度。
  final double indicatorWidth;

  /// 磨砂模糊强度。
  final double blurSigma;

  /// 磨砂面不透明度。≥0.92 保证文字始终清晰。
  final double surfaceOpacity;

  /// 导航栏顶部分隔线宽度。
  final double hairlineWidth;

  /// 标准导航栏形态。
  static const NoraNavTokens standard = NoraNavTokens();

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
        'iconSize': iconSize,
        'selectedIconSize': selectedIconSize,
        'labelGap': labelGap,
        'indicatorHeight': indicatorHeight,
        'indicatorWidth': indicatorWidth,
        'blurSigma': blurSigma,
        'surfaceOpacity': surfaceOpacity,
        'hairlineWidth': hairlineWidth,
      };

  /// 从映射构造,缺失字段使用默认值。
  factory NoraNavTokens.fromJson(Map<String, dynamic> json) => NoraNavTokens(
        iconSize: (json['iconSize'] as num?)?.toDouble() ?? 24,
        selectedIconSize: (json['selectedIconSize'] as num?)?.toDouble() ?? 24,
        labelGap: (json['labelGap'] as num?)?.toDouble() ?? 3,
        indicatorHeight: (json['indicatorHeight'] as num?)?.toDouble() ?? 32,
        indicatorWidth: (json['indicatorWidth'] as num?)?.toDouble() ?? 64,
        blurSigma: (json['blurSigma'] as num?)?.toDouble() ?? 12,
        surfaceOpacity: (json['surfaceOpacity'] as num?)?.toDouble() ?? 0.92,
        hairlineWidth: (json['hairlineWidth'] as num?)?.toDouble() ?? 1,
      );
}

/// 迷你播放器形态 token:横条与悬浮圆形两种形态。
@immutable
class NoraMiniPlayerTokens {
  /// 构造迷你播放器形态;默认即 [standard]。
  const NoraMiniPlayerTokens({
    this.coverSize = 40,
    this.coverRadius = 8,
    this.gap = 12,
    this.buttonSize = 40,
    this.iconSize = 24,
    this.progressThickness = 2,
    this.orbSize = 64,
    this.orbProgressThickness = 2,
    this.orbBottomGap = 12,
    this.orbShadowBlur = 20,
  });

  /// 横条形态的封面尺寸/圆角、间隙与控制按钮参数。
  final double coverSize;
  final double coverRadius;
  final double gap;
  final double buttonSize;
  final double iconSize;

  /// 迷你播放器底部 2px 进度线。
  final double progressThickness;

  /// 悬浮圆形迷你播放器尺寸。
  final double orbSize;

  /// 悬浮圆形迷你播放器进度环宽度。
  final double orbProgressThickness;

  /// 圆形播放器与底部导航或系统安全区的间距。
  final double orbBottomGap;

  /// 圆形播放器的柔和阴影半径。
  final double orbShadowBlur;

  /// 标准迷你播放器形态。
  static const NoraMiniPlayerTokens standard = NoraMiniPlayerTokens();

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
        'coverSize': coverSize,
        'coverRadius': coverRadius,
        'gap': gap,
        'buttonSize': buttonSize,
        'iconSize': iconSize,
        'progressThickness': progressThickness,
        'orbSize': orbSize,
        'orbProgressThickness': orbProgressThickness,
        'orbBottomGap': orbBottomGap,
        'orbShadowBlur': orbShadowBlur,
      };

  /// 从映射构造,缺失字段使用默认值。
  factory NoraMiniPlayerTokens.fromJson(Map<String, dynamic> json) =>
      NoraMiniPlayerTokens(
        coverSize: (json['coverSize'] as num?)?.toDouble() ?? 40,
        coverRadius: (json['coverRadius'] as num?)?.toDouble() ?? 8,
        gap: (json['gap'] as num?)?.toDouble() ?? 12,
        buttonSize: (json['buttonSize'] as num?)?.toDouble() ?? 40,
        iconSize: (json['iconSize'] as num?)?.toDouble() ?? 24,
        progressThickness: (json['progressThickness'] as num?)?.toDouble() ?? 2,
        orbSize: (json['orbSize'] as num?)?.toDouble() ?? 64,
        orbProgressThickness:
            (json['orbProgressThickness'] as num?)?.toDouble() ?? 2,
        orbBottomGap: (json['orbBottomGap'] as num?)?.toDouble() ?? 12,
        orbShadowBlur: (json['orbShadowBlur'] as num?)?.toDouble() ?? 20,
      );
}

/// 全屏播放页形态 token:布局、阴影、顶部栏、主题化效果、歌词页、
/// 场景配置、黑胶装饰、标题下划线与底部操作栏。
@immutable
class NoraPlayerTokens {
  /// 构造播放页 token;全部字段可省略,省略即取默认值。
  const NoraPlayerTokens({
    // 布局参数
    this.coverRadius = 20,
    this.coverMaxInset = 24,
    this.coverSize = 262,
    this.titleGap = 6,
    this.controlGap = 24,
    this.playButtonSize = 70,
    this.sideButtonSize = 46,
    this.playIconSize = 28,
    this.sideIconSize = 22,
    this.progressThickness = 3,
    this.thumbSize = 12,
    this.backdropOpacity = 0.08,
    this.backdropBlurSigma = 40,

    // 阴影参数
    this.playButtonShadowBlur = 26,
    this.playButtonShadowOffsetY = 10,
    this.playButtonShadowOpacity = 0.45,

    // 顶部栏参数
    this.topBarHeight = 40,
    this.topBarPaddingH = 22,
    this.topBarPaddingTop = 10,
    this.topBarPaddingBottom = 20,

    // 主题化参数（新增）
    this.backgroundBlurIntensity = 70.0,
    this.backgroundOverlayOpacity = 0.4,
    this.darkBackgroundBase = 0xFF06090E,
    this.lightBackgroundBase = 0xFFF7F7F5,
    this.haloEnabled = true,
    this.haloDuration = 16000,
    this.haloBlur = 120.0,
    this.haloOpacity = 0.3,
    this.haloSize = 1.8,
    this.breathEnabled = true,
    this.breathDuration = 4500,
    this.breathScale = 1.02,
    this.coverBorderRadius = 34.0,
    this.coverShadowBlur = 80.0,
    this.coverShadowOpacity = 0.5,

    // 歌词页面参数
    this.lyricsBackgroundBlur = 70.0,
    this.lyricsDarkOverlayStart = 0xBD06090E,
    this.lyricsDarkOverlayEnd = 0xEB06090E,
    this.lyricsLightOverlayStart = 0x8CF7F6F3,
    this.lyricsLightOverlayEnd = 0xDBF7F6F3,
    this.lyricsTopBarHeight = 40.0,
    this.lyricsTopButtonSize = 38.0,
    this.lyricsTopButtonMargin = 12.0,
    this.lyricsTopButtonIconSize = 20.0,
    this.lyricsTitleFontSize = 14.0,
    this.lyricsFontSizeSmall = 12.0,
    this.lyricsFontSizeMedium = 15.0,
    this.lyricsFontSizeLarge = 19.0,
    this.scene = NoraPlayerSceneTokens.standard,

    // 黑胶唱片装饰参数
    this.vinylEnabled = true,
    this.vinylSize = 290.0,
    this.vinylRotationDuration = 20000,
    this.tonearmEnabled = true,
    this.tonearmRotationAngle = 20,

    // 标题下划线参数
    this.titleUnderlineEnabled = true,
    this.titleUnderlineWidth = 32.0,
    this.titleUnderlineHeight = 3.0,
    this.titleUnderlineColor,

    // 底部操作栏参数
    this.actionBarEnabled = true,
    this.actionBarSpacing = 20.0,
    this.actionBarIconSize = 28.0,
    this.actionBarLabelSize = 13.0,
  });

  /// 播放页基础布局参数:封面尺寸/圆角、按钮与图标大小、
  /// 进度条粗细、滑块尺寸与背景背板透明度/模糊。
  // 原有布局参数
  final double coverRadius;
  final double coverMaxInset;
  final double coverSize;
  final double titleGap;
  final double controlGap;
  final double playButtonSize;
  final double sideButtonSize;
  final double playIconSize;
  final double sideIconSize;
  final double progressThickness;
  final double thumbSize;
  final double backdropOpacity;
  final double backdropBlurSigma;

  /// 播放按钮阴影的模糊、纵向偏移与不透明度。
  // 阴影参数
  final double playButtonShadowBlur;
  final double playButtonShadowOffsetY;
  final double playButtonShadowOpacity;

  /// 播放页顶部栏的高度与四周内边距。
  // 顶部栏参数
  final double topBarHeight;
  final double topBarPaddingH;
  final double topBarPaddingTop;
  final double topBarPaddingBottom;

  // 新增主题化参数

  /// 背景模糊强度 (0-100+)
  final double backgroundBlurIntensity;

  /// 背景叠加层不透明度 (0.0-1.0)
  final double backgroundOverlayOpacity;

  /// 暗色模式基础背景颜色值（ARGB 整数）
  final int darkBackgroundBase;

  /// 亮色模式基础背景颜色值（ARGB 整数）
  final int lightBackgroundBase;

  /// 是否启用光晕效果
  final bool haloEnabled;

  /// 光晕旋转周期（毫秒）
  final int haloDuration;

  /// 光晕模糊半径
  final double haloBlur;

  /// 光晕不透明度 (0.0-1.0)
  final double haloOpacity;

  /// 光晕相对封面的尺寸倍数
  final double haloSize;

  /// 是否启用呼吸动画
  final bool breathEnabled;

  /// 呼吸动画周期（毫秒）
  final int breathDuration;

  /// 呼吸缩放比例 (1.0+)
  final double breathScale;

  /// 封面圆角半径
  final double coverBorderRadius;

  /// 封面阴影模糊半径
  final double coverShadowBlur;

  /// 封面阴影不透明度 (0.0-1.0)
  final double coverShadowOpacity;

  // 歌词页面参数
  /// 歌词页面背景模糊强度
  final double lyricsBackgroundBlur;

  /// 歌词页面暗色模式遮罩起始颜色（ARGB 整数）
  final int lyricsDarkOverlayStart;

  /// 歌词页面暗色模式遮罩结束颜色（ARGB 整数）
  final int lyricsDarkOverlayEnd;

  /// 歌词页面亮色模式遮罩起始颜色（ARGB 整数）
  final int lyricsLightOverlayStart;

  /// 歌词页面亮色模式遮罩结束颜色（ARGB 整数）
  final int lyricsLightOverlayEnd;

  /// 歌词页面顶部栏高度
  final double lyricsTopBarHeight;

  /// 歌词页面顶部按钮尺寸
  final double lyricsTopButtonSize;

  /// 歌词页面顶部按钮边距
  final double lyricsTopButtonMargin;

  /// 歌词页面顶部按钮图标尺寸
  final double lyricsTopButtonIconSize;

  /// 歌词页面标题字号
  final double lyricsTitleFontSize;

  /// 歌词字号 - 小
  final double lyricsFontSizeSmall;

  /// 歌词字号 - 中
  final double lyricsFontSizeMedium;

  /// 歌词字号 - 大
  final double lyricsFontSizeLarge;

  /// 场景配置:背景模式、封面形态、歌词样式,见 [NoraPlayerSceneTokens]。
  final NoraPlayerSceneTokens scene;

  // 黑胶唱片装饰参数

  /// 是否启用黑胶唱片装饰
  final bool vinylEnabled;

  /// 黑胶唱片尺寸
  final double vinylSize;

  /// 黑胶唱片旋转周期（毫秒）
  final int vinylRotationDuration;

  /// 是否显示唱臂装饰
  final bool tonearmEnabled;

  /// 唱臂旋转角度（度）
  final double tonearmRotationAngle;

  // 标题下划线参数

  /// 是否显示标题下划线
  final bool titleUnderlineEnabled;

  /// 标题下划线宽度
  final double titleUnderlineWidth;

  /// 标题下划线高度
  final double titleUnderlineHeight;

  /// 标题下划线颜色（null 则使用 accent 颜色）
  final int? titleUnderlineColor;

  // 底部操作栏参数

  /// 是否显示底部操作栏
  final bool actionBarEnabled;

  /// 操作栏按钮间距
  final double actionBarSpacing;

  /// 操作栏图标尺寸
  final double actionBarIconSize;

  /// 操作栏标签字号
  final double actionBarLabelSize;

  /// 标准播放页 token。
  static const NoraPlayerTokens standard = NoraPlayerTokens();

  /// 复制并覆写任意子集参数,未传字段保持原值。
  NoraPlayerTokens copyWith({
    double? coverRadius,
    double? coverMaxInset,
    double? coverSize,
    double? titleGap,
    double? controlGap,
    double? playButtonSize,
    double? sideButtonSize,
    double? playIconSize,
    double? sideIconSize,
    double? progressThickness,
    double? thumbSize,
    double? backdropOpacity,
    double? backdropBlurSigma,
    double? playButtonShadowBlur,
    double? playButtonShadowOffsetY,
    double? playButtonShadowOpacity,
    double? topBarHeight,
    double? topBarPaddingH,
    double? topBarPaddingTop,
    double? topBarPaddingBottom,
    double? backgroundBlurIntensity,
    double? backgroundOverlayOpacity,
    int? darkBackgroundBase,
    int? lightBackgroundBase,
    bool? haloEnabled,
    int? haloDuration,
    double? haloBlur,
    double? haloOpacity,
    double? haloSize,
    bool? breathEnabled,
    int? breathDuration,
    double? breathScale,
    double? coverBorderRadius,
    double? coverShadowBlur,
    double? coverShadowOpacity,
    double? lyricsBackgroundBlur,
    int? lyricsDarkOverlayStart,
    int? lyricsDarkOverlayEnd,
    int? lyricsLightOverlayStart,
    int? lyricsLightOverlayEnd,
    double? lyricsTopBarHeight,
    double? lyricsTopButtonSize,
    double? lyricsTopButtonMargin,
    double? lyricsTopButtonIconSize,
    double? lyricsTitleFontSize,
    double? lyricsFontSizeSmall,
    double? lyricsFontSizeMedium,
    double? lyricsFontSizeLarge,
    NoraPlayerSceneTokens? scene,
    bool? vinylEnabled,
    double? vinylSize,
    int? vinylRotationDuration,
    bool? tonearmEnabled,
    double? tonearmRotationAngle,
    bool? titleUnderlineEnabled,
    double? titleUnderlineWidth,
    double? titleUnderlineHeight,
    int? titleUnderlineColor,
    bool? actionBarEnabled,
    double? actionBarSpacing,
    double? actionBarIconSize,
    double? actionBarLabelSize,
  }) {
    return NoraPlayerTokens(
      coverRadius: coverRadius ?? this.coverRadius,
      coverMaxInset: coverMaxInset ?? this.coverMaxInset,
      coverSize: coverSize ?? this.coverSize,
      titleGap: titleGap ?? this.titleGap,
      controlGap: controlGap ?? this.controlGap,
      playButtonSize: playButtonSize ?? this.playButtonSize,
      sideButtonSize: sideButtonSize ?? this.sideButtonSize,
      playIconSize: playIconSize ?? this.playIconSize,
      sideIconSize: sideIconSize ?? this.sideIconSize,
      progressThickness: progressThickness ?? this.progressThickness,
      thumbSize: thumbSize ?? this.thumbSize,
      backdropOpacity: backdropOpacity ?? this.backdropOpacity,
      backdropBlurSigma: backdropBlurSigma ?? this.backdropBlurSigma,
      playButtonShadowBlur: playButtonShadowBlur ?? this.playButtonShadowBlur,
      playButtonShadowOffsetY: playButtonShadowOffsetY ?? this.playButtonShadowOffsetY,
      playButtonShadowOpacity: playButtonShadowOpacity ?? this.playButtonShadowOpacity,
      topBarHeight: topBarHeight ?? this.topBarHeight,
      topBarPaddingH: topBarPaddingH ?? this.topBarPaddingH,
      topBarPaddingTop: topBarPaddingTop ?? this.topBarPaddingTop,
      topBarPaddingBottom: topBarPaddingBottom ?? this.topBarPaddingBottom,
      backgroundBlurIntensity: backgroundBlurIntensity ?? this.backgroundBlurIntensity,
      backgroundOverlayOpacity: backgroundOverlayOpacity ?? this.backgroundOverlayOpacity,
      darkBackgroundBase: darkBackgroundBase ?? this.darkBackgroundBase,
      lightBackgroundBase: lightBackgroundBase ?? this.lightBackgroundBase,
      haloEnabled: haloEnabled ?? this.haloEnabled,
      haloDuration: haloDuration ?? this.haloDuration,
      haloBlur: haloBlur ?? this.haloBlur,
      haloOpacity: haloOpacity ?? this.haloOpacity,
      haloSize: haloSize ?? this.haloSize,
      breathEnabled: breathEnabled ?? this.breathEnabled,
      breathDuration: breathDuration ?? this.breathDuration,
      breathScale: breathScale ?? this.breathScale,
      coverBorderRadius: coverBorderRadius ?? this.coverBorderRadius,
      coverShadowBlur: coverShadowBlur ?? this.coverShadowBlur,
      coverShadowOpacity: coverShadowOpacity ?? this.coverShadowOpacity,
      lyricsBackgroundBlur: lyricsBackgroundBlur ?? this.lyricsBackgroundBlur,
      lyricsDarkOverlayStart: lyricsDarkOverlayStart ?? this.lyricsDarkOverlayStart,
      lyricsDarkOverlayEnd: lyricsDarkOverlayEnd ?? this.lyricsDarkOverlayEnd,
      lyricsLightOverlayStart: lyricsLightOverlayStart ?? this.lyricsLightOverlayStart,
      lyricsLightOverlayEnd: lyricsLightOverlayEnd ?? this.lyricsLightOverlayEnd,
      lyricsTopBarHeight: lyricsTopBarHeight ?? this.lyricsTopBarHeight,
      lyricsTopButtonSize: lyricsTopButtonSize ?? this.lyricsTopButtonSize,
      lyricsTopButtonMargin: lyricsTopButtonMargin ?? this.lyricsTopButtonMargin,
      lyricsTopButtonIconSize: lyricsTopButtonIconSize ?? this.lyricsTopButtonIconSize,
      lyricsTitleFontSize: lyricsTitleFontSize ?? this.lyricsTitleFontSize,
      lyricsFontSizeSmall: lyricsFontSizeSmall ?? this.lyricsFontSizeSmall,
      lyricsFontSizeMedium: lyricsFontSizeMedium ?? this.lyricsFontSizeMedium,
      lyricsFontSizeLarge: lyricsFontSizeLarge ?? this.lyricsFontSizeLarge,
      scene: scene ?? this.scene,
      vinylEnabled: vinylEnabled ?? this.vinylEnabled,
      vinylSize: vinylSize ?? this.vinylSize,
      vinylRotationDuration: vinylRotationDuration ?? this.vinylRotationDuration,
      tonearmEnabled: tonearmEnabled ?? this.tonearmEnabled,
      tonearmRotationAngle: tonearmRotationAngle ?? this.tonearmRotationAngle,
      titleUnderlineEnabled: titleUnderlineEnabled ?? this.titleUnderlineEnabled,
      titleUnderlineWidth: titleUnderlineWidth ?? this.titleUnderlineWidth,
      titleUnderlineHeight: titleUnderlineHeight ?? this.titleUnderlineHeight,
      titleUnderlineColor: titleUnderlineColor ?? this.titleUnderlineColor,
      actionBarEnabled: actionBarEnabled ?? this.actionBarEnabled,
      actionBarSpacing: actionBarSpacing ?? this.actionBarSpacing,
      actionBarIconSize: actionBarIconSize ?? this.actionBarIconSize,
      actionBarLabelSize: actionBarLabelSize ?? this.actionBarLabelSize,
    );
  }

  /// 序列化为主题包 JSON 的 `player` 段(场景字段展平并入)。
  Map<String, dynamic> toJson() => {
    'coverRadius': coverRadius,
    'coverMaxInset': coverMaxInset,
    'coverSize': coverSize,
    'titleGap': titleGap,
    'controlGap': controlGap,
    'playButtonSize': playButtonSize,
    'sideButtonSize': sideButtonSize,
    'playIconSize': playIconSize,
    'sideIconSize': sideIconSize,
    'progressThickness': progressThickness,
    'thumbSize': thumbSize,
    'backdropOpacity': backdropOpacity,
    'backdropBlurSigma': backdropBlurSigma,
    'playButtonShadowBlur': playButtonShadowBlur,
    'playButtonShadowOffsetY': playButtonShadowOffsetY,
    'playButtonShadowOpacity': playButtonShadowOpacity,
    'topBarHeight': topBarHeight,
    'topBarPaddingH': topBarPaddingH,
    'topBarPaddingTop': topBarPaddingTop,
    'topBarPaddingBottom': topBarPaddingBottom,
    'backgroundBlurIntensity': backgroundBlurIntensity,
    'backgroundOverlayOpacity': backgroundOverlayOpacity,
    'darkBackgroundBase': darkBackgroundBase,
    'lightBackgroundBase': lightBackgroundBase,
    'haloEnabled': haloEnabled,
    'haloDuration': haloDuration,
    'haloBlur': haloBlur,
    'haloOpacity': haloOpacity,
    'haloSize': haloSize,
    'breathEnabled': breathEnabled,
    'breathDuration': breathDuration,
    'breathScale': breathScale,
    'coverBorderRadius': coverBorderRadius,
    'coverShadowBlur': coverShadowBlur,
    'coverShadowOpacity': coverShadowOpacity,
    'lyricsBackgroundBlur': lyricsBackgroundBlur,
    'lyricsDarkOverlayStart': lyricsDarkOverlayStart,
    'lyricsDarkOverlayEnd': lyricsDarkOverlayEnd,
    'lyricsLightOverlayStart': lyricsLightOverlayStart,
    'lyricsLightOverlayEnd': lyricsLightOverlayEnd,
    'lyricsTopBarHeight': lyricsTopBarHeight,
    'lyricsTopButtonSize': lyricsTopButtonSize,
    'lyricsTopButtonMargin': lyricsTopButtonMargin,
    'lyricsTopButtonIconSize': lyricsTopButtonIconSize,
    'lyricsTitleFontSize': lyricsTitleFontSize,
    'lyricsFontSizeSmall': lyricsFontSizeSmall,
    'lyricsFontSizeMedium': lyricsFontSizeMedium,
    'lyricsFontSizeLarge': lyricsFontSizeLarge,
    'vinylEnabled': vinylEnabled,
    'vinylSize': vinylSize,
    'vinylRotationDuration': vinylRotationDuration,
    'tonearmEnabled': tonearmEnabled,
    'tonearmRotationAngle': tonearmRotationAngle,
    'titleUnderlineEnabled': titleUnderlineEnabled,
    'titleUnderlineWidth': titleUnderlineWidth,
    'titleUnderlineHeight': titleUnderlineHeight,
    if (titleUnderlineColor != null) 'titleUnderlineColor': titleUnderlineColor,
    'actionBarEnabled': actionBarEnabled,
    'actionBarSpacing': actionBarSpacing,
    'actionBarIconSize': actionBarIconSize,
    'actionBarLabelSize': actionBarLabelSize,
    ...scene.toJson(),
  };

  /// 从主题包 JSON 构造,缺失字段回退到 [fallback](默认 [standard])。
  factory NoraPlayerTokens.fromJson(
    Map<String, dynamic> json, {
    NoraPlayerTokens fallback = standard,
  }) {
    final f = fallback;
    double d(String key, double fb) =>
        json[key] is num ? (json[key] as num).toDouble() : fb;
    int i(String key, int fb) =>
        json[key] is num ? (json[key] as num).toInt() : fb;
    bool b(String key, bool fb) => json[key] is bool ? json[key] as bool : fb;
    return NoraPlayerTokens(
      coverRadius: d('coverRadius', f.coverRadius),
      coverMaxInset: d('coverMaxInset', f.coverMaxInset),
      coverSize: d('coverSize', f.coverSize),
      titleGap: d('titleGap', f.titleGap),
      controlGap: d('controlGap', f.controlGap),
      playButtonSize: d('playButtonSize', f.playButtonSize),
      sideButtonSize: d('sideButtonSize', f.sideButtonSize),
      playIconSize: d('playIconSize', f.playIconSize),
      sideIconSize: d('sideIconSize', f.sideIconSize),
      progressThickness: d('progressThickness', f.progressThickness),
      thumbSize: d('thumbSize', f.thumbSize),
      backdropOpacity: d('backdropOpacity', f.backdropOpacity),
      backdropBlurSigma: d('backdropBlurSigma', f.backdropBlurSigma),
      playButtonShadowBlur: d('playButtonShadowBlur', f.playButtonShadowBlur),
      playButtonShadowOffsetY: d('playButtonShadowOffsetY', f.playButtonShadowOffsetY),
      playButtonShadowOpacity: d('playButtonShadowOpacity', f.playButtonShadowOpacity),
      topBarHeight: d('topBarHeight', f.topBarHeight),
      topBarPaddingH: d('topBarPaddingH', f.topBarPaddingH),
      topBarPaddingTop: d('topBarPaddingTop', f.topBarPaddingTop),
      topBarPaddingBottom: d('topBarPaddingBottom', f.topBarPaddingBottom),
      backgroundBlurIntensity: d('backgroundBlurIntensity', f.backgroundBlurIntensity),
      backgroundOverlayOpacity: d('backgroundOverlayOpacity', f.backgroundOverlayOpacity),
      darkBackgroundBase: i('darkBackgroundBase', f.darkBackgroundBase),
      lightBackgroundBase: i('lightBackgroundBase', f.lightBackgroundBase),
      haloEnabled: b('haloEnabled', f.haloEnabled),
      haloDuration: i('haloDuration', f.haloDuration),
      haloBlur: d('haloBlur', f.haloBlur),
      haloOpacity: d('haloOpacity', f.haloOpacity),
      haloSize: d('haloSize', f.haloSize),
      breathEnabled: b('breathEnabled', f.breathEnabled),
      breathDuration: i('breathDuration', f.breathDuration),
      breathScale: d('breathScale', f.breathScale),
      coverBorderRadius: d('coverBorderRadius', f.coverBorderRadius),
      coverShadowBlur: d('coverShadowBlur', f.coverShadowBlur),
      coverShadowOpacity: d('coverShadowOpacity', f.coverShadowOpacity),
      lyricsBackgroundBlur: d('lyricsBackgroundBlur', f.lyricsBackgroundBlur),
      lyricsDarkOverlayStart: i('lyricsDarkOverlayStart', f.lyricsDarkOverlayStart),
      lyricsDarkOverlayEnd: i('lyricsDarkOverlayEnd', f.lyricsDarkOverlayEnd),
      lyricsLightOverlayStart: i('lyricsLightOverlayStart', f.lyricsLightOverlayStart),
      lyricsLightOverlayEnd: i('lyricsLightOverlayEnd', f.lyricsLightOverlayEnd),
      lyricsTopBarHeight: d('lyricsTopBarHeight', f.lyricsTopBarHeight),
      lyricsTopButtonSize: d('lyricsTopButtonSize', f.lyricsTopButtonSize),
      lyricsTopButtonMargin: d('lyricsTopButtonMargin', f.lyricsTopButtonMargin),
      lyricsTopButtonIconSize: d('lyricsTopButtonIconSize', f.lyricsTopButtonIconSize),
      lyricsTitleFontSize: d('lyricsTitleFontSize', f.lyricsTitleFontSize),
      lyricsFontSizeSmall: d('lyricsFontSizeSmall', f.lyricsFontSizeSmall),
      lyricsFontSizeMedium: d('lyricsFontSizeMedium', f.lyricsFontSizeMedium),
      lyricsFontSizeLarge: d('lyricsFontSizeLarge', f.lyricsFontSizeLarge),
      scene: NoraPlayerSceneTokens.fromPlayerJson(json, fallback: f.scene),
      vinylEnabled: b('vinylEnabled', f.vinylEnabled),
      vinylSize: d('vinylSize', f.vinylSize),
      vinylRotationDuration: i('vinylRotationDuration', f.vinylRotationDuration),
      tonearmEnabled: b('tonearmEnabled', f.tonearmEnabled),
      tonearmRotationAngle: d('tonearmRotationAngle', f.tonearmRotationAngle),
      titleUnderlineEnabled: b('titleUnderlineEnabled', f.titleUnderlineEnabled),
      titleUnderlineWidth: d('titleUnderlineWidth', f.titleUnderlineWidth),
      titleUnderlineHeight: d('titleUnderlineHeight', f.titleUnderlineHeight),
      titleUnderlineColor: json['titleUnderlineColor'] is num ? (json['titleUnderlineColor'] as num).toInt() : f.titleUnderlineColor,
      actionBarEnabled: b('actionBarEnabled', f.actionBarEnabled),
      actionBarSpacing: d('actionBarSpacing', f.actionBarSpacing),
      actionBarIconSize: d('actionBarIconSize', f.actionBarIconSize),
      actionBarLabelSize: d('actionBarLabelSize', f.actionBarLabelSize),
    );
  }

  /// 在两套播放页 token 之间插值;布尔开关等离散项在中点直接切换。
  static NoraPlayerTokens lerp(NoraPlayerTokens a, NoraPlayerTokens b, double t) {
    return NoraPlayerTokens(
      coverRadius: lerpDouble(a.coverRadius, b.coverRadius, t)!,
      coverMaxInset: lerpDouble(a.coverMaxInset, b.coverMaxInset, t)!,
      titleGap: lerpDouble(a.titleGap, b.titleGap, t)!,
      controlGap: lerpDouble(a.controlGap, b.controlGap, t)!,
      playButtonSize: lerpDouble(a.playButtonSize, b.playButtonSize, t)!,
      sideButtonSize: lerpDouble(a.sideButtonSize, b.sideButtonSize, t)!,
      playIconSize: lerpDouble(a.playIconSize, b.playIconSize, t)!,
      sideIconSize: lerpDouble(a.sideIconSize, b.sideIconSize, t)!,
      progressThickness: lerpDouble(a.progressThickness, b.progressThickness, t)!,
      thumbSize: lerpDouble(a.thumbSize, b.thumbSize, t)!,
      backdropOpacity: lerpDouble(a.backdropOpacity, b.backdropOpacity, t)!,
      backdropBlurSigma: lerpDouble(a.backdropBlurSigma, b.backdropBlurSigma, t)!,
      playButtonShadowBlur: lerpDouble(a.playButtonShadowBlur, b.playButtonShadowBlur, t)!,
      playButtonShadowOffsetY: lerpDouble(a.playButtonShadowOffsetY, b.playButtonShadowOffsetY, t)!,
      playButtonShadowOpacity: lerpDouble(a.playButtonShadowOpacity, b.playButtonShadowOpacity, t)!,
      topBarHeight: lerpDouble(a.topBarHeight, b.topBarHeight, t)!,
      topBarPaddingH: lerpDouble(a.topBarPaddingH, b.topBarPaddingH, t)!,
      topBarPaddingTop: lerpDouble(a.topBarPaddingTop, b.topBarPaddingTop, t)!,
      topBarPaddingBottom: lerpDouble(a.topBarPaddingBottom, b.topBarPaddingBottom, t)!,
      backgroundBlurIntensity: lerpDouble(a.backgroundBlurIntensity, b.backgroundBlurIntensity, t)!,
      backgroundOverlayOpacity: lerpDouble(a.backgroundOverlayOpacity, b.backgroundOverlayOpacity, t)!,
      darkBackgroundBase: _lerpArgb(a.darkBackgroundBase, b.darkBackgroundBase, t),
      lightBackgroundBase: _lerpArgb(a.lightBackgroundBase, b.lightBackgroundBase, t),
      haloEnabled: t < 0.5 ? a.haloEnabled : b.haloEnabled,
      haloDuration: lerpDouble(a.haloDuration.toDouble(), b.haloDuration.toDouble(), t)!.round(),
      haloBlur: lerpDouble(a.haloBlur, b.haloBlur, t)!,
      haloOpacity: lerpDouble(a.haloOpacity, b.haloOpacity, t)!,
      haloSize: lerpDouble(a.haloSize, b.haloSize, t)!,
      breathEnabled: t < 0.5 ? a.breathEnabled : b.breathEnabled,
      breathDuration: lerpDouble(a.breathDuration.toDouble(), b.breathDuration.toDouble(), t)!.round(),
      breathScale: lerpDouble(a.breathScale, b.breathScale, t)!,
      coverBorderRadius: lerpDouble(a.coverBorderRadius, b.coverBorderRadius, t)!,
      coverShadowBlur: lerpDouble(a.coverShadowBlur, b.coverShadowBlur, t)!,
      coverShadowOpacity: lerpDouble(a.coverShadowOpacity, b.coverShadowOpacity, t)!,
      coverSize: lerpDouble(a.coverSize, b.coverSize, t)!,
      lyricsBackgroundBlur: lerpDouble(a.lyricsBackgroundBlur, b.lyricsBackgroundBlur, t)!,
      lyricsDarkOverlayStart: _lerpArgb(a.lyricsDarkOverlayStart, b.lyricsDarkOverlayStart, t),
      lyricsDarkOverlayEnd: _lerpArgb(a.lyricsDarkOverlayEnd, b.lyricsDarkOverlayEnd, t),
      lyricsLightOverlayStart: _lerpArgb(a.lyricsLightOverlayStart, b.lyricsLightOverlayStart, t),
      lyricsLightOverlayEnd: _lerpArgb(a.lyricsLightOverlayEnd, b.lyricsLightOverlayEnd, t),
      lyricsTopBarHeight: lerpDouble(a.lyricsTopBarHeight, b.lyricsTopBarHeight, t)!,
      lyricsTopButtonSize: lerpDouble(a.lyricsTopButtonSize, b.lyricsTopButtonSize, t)!,
      lyricsTopButtonMargin: lerpDouble(a.lyricsTopButtonMargin, b.lyricsTopButtonMargin, t)!,
      lyricsTopButtonIconSize: lerpDouble(a.lyricsTopButtonIconSize, b.lyricsTopButtonIconSize, t)!,
      lyricsTitleFontSize: lerpDouble(a.lyricsTitleFontSize, b.lyricsTitleFontSize, t)!,
      lyricsFontSizeSmall: lerpDouble(a.lyricsFontSizeSmall, b.lyricsFontSizeSmall, t)!,
      lyricsFontSizeMedium: lerpDouble(a.lyricsFontSizeMedium, b.lyricsFontSizeMedium, t)!,
      lyricsFontSizeLarge: lerpDouble(a.lyricsFontSizeLarge, b.lyricsFontSizeLarge, t)!,
      // 场景是离散的模式组合,不插值。
      scene: t < 0.5 ? a.scene : b.scene,
    );
  }

  /// 插值两个 ARGB 整数颜色。
  static int _lerpArgb(int a, int b, double t) =>
      Color.lerp(Color(a), Color(b), t)!.toARGB32();
}

/// 底部弹层形态 token:圆角、拖拽把手与最大高度。
@immutable
class NoraSheetTokens {
  /// 构造弹层形态;默认即 [standard]。
  const NoraSheetTokens({
    this.radius = 20,
    this.handleWidth = 36,
    this.handleHeight = 4,
    this.handleGap = 12,
    this.maxHeightFactor = 0.9,
    this.dragDownClose = true,
  });

  /// 弹层顶部圆角与拖拽把手的宽度/高度/上边距。
  final double radius;
  final double handleWidth;
  final double handleHeight;
  final double handleGap;

  /// 弹层最高占视口高度的比例。
  final double maxHeightFactor;
  /// 是否允许向下拖拽关闭。
  final bool dragDownClose;

  /// 标准弹层形态。
  static const NoraSheetTokens standard = NoraSheetTokens();

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
        'radius': radius,
        'handleWidth': handleWidth,
        'handleHeight': handleHeight,
        'handleGap': handleGap,
        'maxHeightFactor': maxHeightFactor,
        'dragDownClose': dragDownClose,
      };

  /// 从映射构造,缺失字段使用默认值。
  factory NoraSheetTokens.fromJson(Map<String, dynamic> json) => NoraSheetTokens(
        radius: (json['radius'] as num?)?.toDouble() ?? 20,
        handleWidth: (json['handleWidth'] as num?)?.toDouble() ?? 36,
        handleHeight: (json['handleHeight'] as num?)?.toDouble() ?? 4,
        handleGap: (json['handleGap'] as num?)?.toDouble() ?? 12,
        maxHeightFactor: (json['maxHeightFactor'] as num?)?.toDouble() ?? 0.9,
        dragDownClose: json['dragDownClose'] as bool? ?? true,
      );
}

/// 对话框形态 token:圆角、内边距与按钮间隙。
@immutable
class NoraDialogTokens {
  /// 构造对话框形态;默认即 [standard]。
  const NoraDialogTokens({
    this.radius = 20,
    this.padding = 24,
    this.actionGap = 12,
  });

  /// 对话框圆角、内边距与操作按钮间隙。
  final double radius;
  final double padding;
  final double actionGap;

  /// 标准对话框形态。
  static const NoraDialogTokens standard = NoraDialogTokens();

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
        'radius': radius,
        'padding': padding,
        'actionGap': actionGap,
      };

  /// 从映射构造,缺失字段使用默认值。
  factory NoraDialogTokens.fromJson(Map<String, dynamic> json) =>
      NoraDialogTokens(
        radius: (json['radius'] as num?)?.toDouble() ?? 20,
        padding: (json['padding'] as num?)?.toDouble() ?? 24,
        actionGap: (json['actionGap'] as num?)?.toDouble() ?? 12,
      );
}

/// 封面形态。独立成族,因为主题常需要单独控制它。
@immutable
class NoraCoverTokens {
  /// 构造封面形态;默认即 [standard]。
  const NoraCoverTokens({
    this.radius = 14,
    this.placeholderStyle = CoverPlaceholderStyle.initial,
    this.showRingWhenPlaying = true,
  });

  /// 封面圆角半径。
  final double radius;

  /// 无封面时的占位样式。默认为「单色底 + 首字」,不再使用 mock 渐变。
  final CoverPlaceholderStyle placeholderStyle;

  /// 当前播放时是否在封面外画一圈 accent。
  final bool showRingWhenPlaying;

  /// 标准封面形态。
  static const NoraCoverTokens standard = NoraCoverTokens();

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
        'radius': radius,
        'placeholderStyle': placeholderStyle.name,
        'showRingWhenPlaying': showRingWhenPlaying,
      };

  /// 从映射构造,缺失字段使用默认值。
  factory NoraCoverTokens.fromJson(Map<String, dynamic> json) => NoraCoverTokens(
        radius: (json['radius'] as num?)?.toDouble() ?? 14,
        placeholderStyle: _parsePlaceholderStyle(json['placeholderStyle'] as String?),
        showRingWhenPlaying: json['showRingWhenPlaying'] as bool? ?? true,
      );

  /// 宽松解析占位样式名;未知或缺失时回退到 initial。
  static CoverPlaceholderStyle _parsePlaceholderStyle(String? name) {
    switch (name) {
      case 'initial':
        return CoverPlaceholderStyle.initial;
      case 'icon':
        return CoverPlaceholderStyle.icon;
      case 'plain':
        return CoverPlaceholderStyle.plain;
      default:
        return CoverPlaceholderStyle.initial;
    }
  }
}

/// 卡片形态 token。统一管理页面卡片的圆角、内边距和样式。
@immutable
class NoraCardTokens {
  /// 构造卡片形态;默认即 [standard]。
  const NoraCardTokens({
    this.radius = 18,
    this.padding = 18,
    this.useFrostedByDefault = true,
  });

  /// 卡片圆角半径。
  final double radius;

  /// 卡片默认内边距。
  final double padding;

  /// 是否默认使用磨砂玻璃效果。
  final bool useFrostedByDefault;

  /// 标准卡片形态。
  static const NoraCardTokens standard = NoraCardTokens();

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
        'radius': radius,
        'padding': padding,
        'useFrostedByDefault': useFrostedByDefault,
      };

  /// 从映射构造,缺失字段使用默认值。
  factory NoraCardTokens.fromJson(Map<String, dynamic> json) => NoraCardTokens(
        radius: (json['radius'] as num?)?.toDouble() ?? 18,
        padding: (json['padding'] as num?)?.toDouble() ?? 18,
        useFrostedByDefault: json['useFrostedByDefault'] as bool? ?? true,
      );
}

/// 无封面时的占位呈现方式。第三方主题可切换风格而不改组件。
enum CoverPlaceholderStyle {
  /// 单色 `surfaceSunken` 底 + 内容首字。
  initial,

  /// 单色底 + 音符图标。
  icon,

  /// 仅单色底,不加任何前景。
  plain,
}

/// 聚合全部组件族 token。
@immutable
class NoraComponentTokens {
  /// 聚合各组件族 token;不传即取该族的 [standard]。
  const NoraComponentTokens({
    this.button = NoraButtonTokens.standard,
    this.chip = NoraChipTokens.standard,
    this.input = NoraInputTokens.standard,
    this.list = NoraListTokens.standard,
    this.nav = NoraNavTokens.standard,
    this.miniPlayer = NoraMiniPlayerTokens.standard,
    this.player = NoraPlayerTokens.standard,
    this.sheet = NoraSheetTokens.standard,
    this.dialog = NoraDialogTokens.standard,
    this.cover = NoraCoverTokens.standard,
    this.card = NoraCardTokens.standard,
  });

  /// 十一个组件族的形态 token:按钮 / chip / 输入框 / 列表 / 导航 /
  /// 迷你播放器 / 播放页 / 弹层 / 对话框 / 封面 / 卡片。
  final NoraButtonTokens button;
  final NoraChipTokens chip;
  final NoraInputTokens input;
  final NoraListTokens list;
  final NoraNavTokens nav;
  final NoraMiniPlayerTokens miniPlayer;
  final NoraPlayerTokens player;
  final NoraSheetTokens sheet;
  final NoraDialogTokens dialog;
  final NoraCoverTokens cover;
  final NoraCardTokens card;

  /// 全族取默认值的聚合。
  static const NoraComponentTokens standard = NoraComponentTokens();

  /// 把 [space] 与 [shape] 应用到默认值上,得到与主题尺度一致的组件 token。
  ///
  /// 主题只给出间距 / 圆角尺度时,组件通过这里自动跟随,不必逐族重写。
  ///
  /// 只吃形态尺度,**不吃颜色** —— 组件族 token 里本来就没有颜色字段
  /// (颜色一律在构建时从 [NoraColorTokens] 取)。留一个用不上的 colors
  /// 参数会让人以为改它有效果。
  static NoraComponentTokens derived({
    required NoraSpace space,
    required NoraShape shape,
  }) => NoraComponentTokens(
    button: NoraButtonTokens.standard,
    chip: NoraChipTokens.standard,
    input: NoraInputTokens.standard,
    list: NoraListTokens(coverRadius: shape.sm, gap: space.md),
    nav: NoraNavTokens.standard,
    miniPlayer: NoraMiniPlayerTokens.standard,
    player: NoraPlayerTokens(coverRadius: shape.lg),
    sheet: NoraSheetTokens(radius: shape.lg),
    dialog: NoraDialogTokens(
      radius: shape.lg,
      padding: space.xxl,
      actionGap: space.md,
    ),
    cover: NoraCoverTokens(radius: shape.md),
    card: NoraCardTokens(radius: shape.lg, padding: space.lg),
  );

  /// 复制并替换部分组件族。
  NoraComponentTokens copyWith({
    NoraButtonTokens? button,
    NoraChipTokens? chip,
    NoraInputTokens? input,
    NoraListTokens? list,
    NoraNavTokens? nav,
    NoraMiniPlayerTokens? miniPlayer,
    NoraPlayerTokens? player,
    NoraSheetTokens? sheet,
    NoraDialogTokens? dialog,
    NoraCoverTokens? cover,
    NoraCardTokens? card,
  }) => NoraComponentTokens(
    button: button ?? this.button,
    chip: chip ?? this.chip,
    input: input ?? this.input,
    list: list ?? this.list,
    nav: nav ?? this.nav,
    miniPlayer: miniPlayer ?? this.miniPlayer,
    player: player ?? this.player,
    sheet: sheet ?? this.sheet,
    dialog: dialog ?? this.dialog,
    cover: cover ?? this.cover,
    card: card ?? this.card,
  );

  /// 序列化为主题包用的映射,各族嵌套输出。
  Map<String, dynamic> toJson() => {
        'button': button.toJson(),
        'chip': chip.toJson(),
        'input': input.toJson(),
        'list': list.toJson(),
        'nav': nav.toJson(),
        'miniPlayer': miniPlayer.toJson(),
        'player': player.toJson(),
        'sheet': sheet.toJson(),
        'dialog': dialog.toJson(),
        'cover': cover.toJson(),
        'card': card.toJson(),
      };

  /// 从主题包 JSON 的 `components` 段构造;缺失的族回退到
  /// 由 [space]/[shape] 派生的默认值。
  factory NoraComponentTokens.fromJson(
    Map<String, dynamic> json, {
    required NoraSpace space,
    required NoraShape shape,
  }) {
    // 使用 derived 作为 fallback，确保即使字段缺失也有合理默认值
    final fallback = NoraComponentTokens.derived(space: space, shape: shape);

    return NoraComponentTokens(
      button: json['button'] != null
          ? NoraButtonTokens.fromJson(json['button'] as Map<String, dynamic>)
          : fallback.button,
      chip: json['chip'] != null
          ? NoraChipTokens.fromJson(json['chip'] as Map<String, dynamic>)
          : fallback.chip,
      input: json['input'] != null
          ? NoraInputTokens.fromJson(json['input'] as Map<String, dynamic>)
          : fallback.input,
      list: json['list'] != null
          ? NoraListTokens.fromJson(json['list'] as Map<String, dynamic>)
          : fallback.list,
      nav: json['nav'] != null
          ? NoraNavTokens.fromJson(json['nav'] as Map<String, dynamic>)
          : fallback.nav,
      miniPlayer: json['miniPlayer'] != null
          ? NoraMiniPlayerTokens.fromJson(json['miniPlayer'] as Map<String, dynamic>)
          : fallback.miniPlayer,
      player: json['player'] != null
          ? NoraPlayerTokens.fromJson(json['player'] as Map<String, dynamic>)
          : fallback.player,
      sheet: json['sheet'] != null
          ? NoraSheetTokens.fromJson(json['sheet'] as Map<String, dynamic>)
          : fallback.sheet,
      dialog: json['dialog'] != null
          ? NoraDialogTokens.fromJson(json['dialog'] as Map<String, dynamic>)
          : fallback.dialog,
      cover: json['cover'] != null
          ? NoraCoverTokens.fromJson(json['cover'] as Map<String, dynamic>)
          : fallback.cover,
      card: json['card'] != null
          ? NoraCardTokens.fromJson(json['card'] as Map<String, dynamic>)
          : fallback.card,
    );
  }
}
