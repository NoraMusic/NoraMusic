import 'package:flutter/foundation.dart';

import 'color_tokens.dart';
import 'space_tokens.dart';

/// 单个组件族的样式 token。
///
/// 每个族只声明**能被主题影响**的属性:形态(圆角/高度/内边距/描边/阴影)。
/// 颜色与文字样式不在这里 —— 它们分别从 [NoraColorTokens] 与
/// `NoraTypeTokens` 取,组件在构建时组合。这样主题包不必重复声明颜色。
@immutable
class NoraButtonTokens {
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

  final double paddingH;
  final double iconGap;
  final double iconSize;

  /// 描边宽度。Default Light Theme 的主/次按钮为 0(实底/低饱和底,不描边);
  /// 幽灵按钮若需要描边由主题单独给出。
  final double borderWidth;

  static const NoraButtonTokens standard = NoraButtonTokens();
}

@immutable
class NoraChipTokens {
  const NoraChipTokens({
    this.height = 34,
    this.paddingH = 14,
    this.gap = 6,
    this.iconSize = 16,
    this.borderWidth = 0,
    this.selectedBorderWidth = 1,
    this.radiusFactor = 1.0,
  });

  final double height;
  final double paddingH;
  final double gap;
  final double iconSize;
  final double borderWidth;
  final double selectedBorderWidth;

  /// 圆角倍率:1.0 = pill。允许主题给出更方的 chip。
  final double radiusFactor;

  static const NoraChipTokens standard = NoraChipTokens();
}

@immutable
class NoraInputTokens {
  const NoraInputTokens({
    this.height = 48,
    this.paddingH = 16,
    this.borderWidth = 0,
    this.focusedBorderWidth = 1,
    this.iconSize = 20,
    this.gap = 10,
  });

  final double height;
  final double paddingH;
  final double borderWidth;
  final double focusedBorderWidth;
  final double iconSize;
  final double gap;

  static const NoraInputTokens standard = NoraInputTokens();
}

@immutable
class NoraListTokens {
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

  final double dividerThickness;

  /// 列表行封面边长。
  final double coverSize;

  /// 列表行封面圆角。
  final double coverRadius;

  /// 封面与文字之间的间距。
  final double gap;

  /// 当前播放行左侧竖条宽度。0 = 不画竖条。
  final double leadingBarWidth;
  final double leadingBarRadius;

  static const NoraListTokens standard = NoraListTokens();
}

@immutable
class NoraNavTokens {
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

  final double iconSize;
  final double selectedIconSize;
  final double labelGap;

  /// 选中态胶囊指示器尺寸。
  final double indicatorHeight;
  final double indicatorWidth;

  /// 磨砂模糊强度。
  final double blurSigma;

  /// 磨砂面不透明度。≥0.92 保证文字始终清晰。
  final double surfaceOpacity;

  final double hairlineWidth;

  static const NoraNavTokens standard = NoraNavTokens();
}

@immutable
class NoraMiniPlayerTokens {
  const NoraMiniPlayerTokens({
    this.coverSize = 40,
    this.coverRadius = 8,
    this.gap = 12,
    this.buttonSize = 40,
    this.iconSize = 24,
    this.progressThickness = 2,
  });

  final double coverSize;
  final double coverRadius;
  final double gap;
  final double buttonSize;
  final double iconSize;

  /// 迷你播放器底部 2px 进度线。
  final double progressThickness;

  static const NoraMiniPlayerTokens standard = NoraMiniPlayerTokens();
}

@immutable
class NoraPlayerTokens {
  const NoraPlayerTokens({
    this.coverRadius = 20,
    this.coverMaxInset = 24,
    this.titleGap = 6,
    this.controlGap = 24,
    this.playButtonSize = 72,
    this.sideButtonSize = 56,
    this.playIconSize = 36,
    this.sideIconSize = 28,
    this.progressThickness = 3,
    this.thumbSize = 12,
    this.backdropOpacity = 0.08,
    this.backdropBlurSigma = 40,
  });

  final double coverRadius;

  /// 封面距屏幕两侧的最小边距。
  final double coverMaxInset;

  final double titleGap;
  final double controlGap;
  final double playButtonSize;
  final double sideButtonSize;
  final double playIconSize;
  final double sideIconSize;
  final double progressThickness;
  final double thumbSize;

  /// 封面主色扩散底的强度(不做整页模糊图)。
  final double backdropOpacity;
  final double backdropBlurSigma;

  static const NoraPlayerTokens standard = NoraPlayerTokens();
}

@immutable
class NoraSheetTokens {
  const NoraSheetTokens({
    this.radius = 20,
    this.handleWidth = 36,
    this.handleHeight = 4,
    this.handleGap = 12,
    this.maxHeightFactor = 0.9,
    this.dragDownClose = true,
  });

  final double radius;
  final double handleWidth;
  final double handleHeight;
  final double handleGap;

  /// 弹层最高占视口高度的比例。
  final double maxHeightFactor;
  final bool dragDownClose;

  static const NoraSheetTokens standard = NoraSheetTokens();
}

@immutable
class NoraDialogTokens {
  const NoraDialogTokens({
    this.radius = 20,
    this.padding = 24,
    this.actionGap = 12,
  });

  final double radius;
  final double padding;
  final double actionGap;

  static const NoraDialogTokens standard = NoraDialogTokens();
}

/// 封面形态。独立成族,因为主题常需要单独控制它。
@immutable
class NoraCoverTokens {
  const NoraCoverTokens({
    this.radius = 14,
    this.placeholderStyle = CoverPlaceholderStyle.initial,
    this.showRingWhenPlaying = true,
  });

  final double radius;

  /// 无封面时的占位样式。默认为「单色底 + 首字」,不再使用 mock 渐变。
  final CoverPlaceholderStyle placeholderStyle;

  /// 当前播放时是否在封面外画一圈 accent。
  final bool showRingWhenPlaying;

  static const NoraCoverTokens standard = NoraCoverTokens();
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
  });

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
  );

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
  );
}
