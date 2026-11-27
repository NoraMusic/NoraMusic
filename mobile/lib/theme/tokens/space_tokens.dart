import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:noramusic/theme/tokens/motion_tokens.dart';

/// 间距 token。取值为 4 的倍数,页面水平内边距固定 [pageH]。
///
/// 这些是**抽象值**而不是 `EdgeInsets`:组件按语义组合
/// (`EdgeInsets.symmetric(horizontal: space.pageH, vertical: space.md)`),
/// 主题只需换数值,不必换 Widget 结构。
@immutable
class NoraSpace {
  /// 按档位构造间距;默认即标准 4 的倍数刻度。
  const NoraSpace({
    this.xxs = 2,
    this.xs = 4,
    this.sm = 8,
    this.md = 12,
    this.lg = 16,
    this.xl = 20,
    this.xxl = 24,
    this.huge = 32,
    this.pageH = 20,
  });

  /// 2 —— 极小间距，用于紧密相邻的细微元素。
  final double xxs;

  /// 4 —— 图标与文字之间。
  final double xs;

  /// 8 —— 紧密相关元素。
  final double sm;

  /// 12 —— 列表行内垂直间距。
  final double md;

  /// 16 —— 分组内元素。
  final double lg;

  /// 20 —— 分组之间。
  final double xl;

  /// 24 —— 区块之间。
  final double xxl;

  /// 32 —— 大区块之间。
  final double huge;

  /// 页面水平内边距。整个应用统一,不逐页调整。
  final double pageH;

  /// 标准间距刻度。
  static const NoraSpace standard = NoraSpace();

  /// 页面水平内边距的 `EdgeInsets`。
  EdgeInsets get pageInsets => EdgeInsets.symmetric(horizontal: pageH);

  /// 页面内容的标准水平内边距(左右 [pageH])。
  EdgeInsets get contentPadding =>
      EdgeInsets.fromLTRB(pageH, sm, pageH, 0);

  /// 列表行水平内边距。与 [pageH] 一致,保证列表与标题对齐。
  EdgeInsets get rowInsets => EdgeInsets.symmetric(horizontal: pageH);

  /// 复制并覆写部分间距值。
  NoraSpace copyWith({
    double? xxs,
    double? xs,
    double? sm,
    double? md,
    double? lg,
    double? xl,
    double? xxl,
    double? huge,
    double? pageH,
  }) => NoraSpace(
    xxs: xxs ?? this.xxs,
    xs: xs ?? this.xs,
    sm: sm ?? this.sm,
    md: md ?? this.md,
    lg: lg ?? this.lg,
    xl: xl ?? this.xl,
    xxl: xxl ?? this.xxl,
    huge: huge ?? this.huge,
    pageH: pageH ?? this.pageH,
  );

  /// 在两套间距之间逐值插值,用于主题切换过渡。
  static NoraSpace lerp(NoraSpace a, NoraSpace b, double t) => NoraSpace(
    xxs: _lerpD(a.xxs, b.xxs, t),
    xs: _lerpD(a.xs, b.xs, t),
    sm: _lerpD(a.sm, b.sm, t),
    md: _lerpD(a.md, b.md, t),
    lg: _lerpD(a.lg, b.lg, t),
    xl: _lerpD(a.xl, b.xl, t),
    xxl: _lerpD(a.xxl, b.xxl, t),
    huge: _lerpD(a.huge, b.huge, t),
    pageH: _lerpD(a.pageH, b.pageH, t),
  );

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
    'xxs': xxs,
    'xs': xs,
    'sm': sm,
    'md': md,
    'lg': lg,
    'xl': xl,
    'xxl': xxl,
    'huge': huge,
    'pageH': pageH,
  };

  /// 从映射构造,缺失字段回退到 [fallback]。
  factory NoraSpace.fromJson(
    Map<String, dynamic> json, {
    required NoraSpace fallback,
  }) => NoraSpace(
    xxs: _d(json['xxs']) ?? fallback.xxs,
    xs: _d(json['xs']) ?? fallback.xs,
    sm: _d(json['sm']) ?? fallback.sm,
    md: _d(json['md']) ?? fallback.md,
    lg: _d(json['lg']) ?? fallback.lg,
    xl: _d(json['xl']) ?? fallback.xl,
    xxl: _d(json['xxl']) ?? fallback.xxl,
    huge: _d(json['huge']) ?? fallback.huge,
    pageH: _d(json['pageH']) ?? fallback.pageH,
  );

  /// 宽松解析数值字段;非数值输入返回 null。供其他 token 类复用。
  static double? _d(Object? raw) => raw is num ? raw.toDouble() : null;
}

/// 圆角 token。全站只有这一个圆角词汇表;
/// 封面圆角独立在 [NoraComponentTokens.cover] 里,因为主题可能需要单独控制。
@immutable
class NoraShape {
  /// 按档位构造圆角;默认即标准圆角刻度。
  const NoraShape({
    this.xs = 6,
    this.sm = 10,
    this.md = 14,
    this.lg = 20,
    this.pill = 999,
  });

  /// 6 —— 小 chip、徽标。
  final double xs;

  /// 10 —— 列表封面、输入框。
  final double sm;

  /// 14 —— 卡片、弹层。
  final double md;

  /// 20 —— 大容器、底部面板。
  final double lg;

  /// 999 —— 胶囊(主按钮、导航指示器)。
  final double pill;

  /// 标准圆角刻度。
  static const NoraShape standard = NoraShape();

  /// 圆角数值到 `BorderRadius` 的便捷换算,按档位命名。
  BorderRadius get rXs => BorderRadius.circular(xs);
  BorderRadius get rSm => BorderRadius.circular(sm);
  BorderRadius get rMd => BorderRadius.circular(md);
  BorderRadius get rLg => BorderRadius.circular(lg);
  BorderRadius get rPill => BorderRadius.circular(pill);

  /// 复制并覆写部分圆角值。
  NoraShape copyWith({
    double? xs,
    double? sm,
    double? md,
    double? lg,
    double? pill,
  }) => NoraShape(
    xs: xs ?? this.xs,
    sm: sm ?? this.sm,
    md: md ?? this.md,
    lg: lg ?? this.lg,
    pill: pill ?? this.pill,
  );

  /// 在两套圆角之间逐值插值。
  static NoraShape lerp(NoraShape a, NoraShape b, double t) => NoraShape(
    xs: _lerpD(a.xs, b.xs, t),
    sm: _lerpD(a.sm, b.sm, t),
    md: _lerpD(a.md, b.md, t),
    lg: _lerpD(a.lg, b.lg, t),
    pill: _lerpD(a.pill, b.pill, t),
  );

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
    'xs': xs,
    'sm': sm,
    'md': md,
    'lg': lg,
    'pill': pill,
  };

  /// 从映射构造,缺失字段回退到 [fallback]。
  factory NoraShape.fromJson(
    Map<String, dynamic> json, {
    required NoraShape fallback,
  }) => NoraShape(
    xs: NoraSpace._d(json['xs']) ?? fallback.xs,
    sm: NoraSpace._d(json['sm']) ?? fallback.sm,
    md: NoraSpace._d(json['md']) ?? fallback.md,
    lg: NoraSpace._d(json['lg']) ?? fallback.lg,
    pill: NoraSpace._d(json['pill']) ?? fallback.pill,
  );
}

/// 关键高度 token。所有固定高度都从这里取,避免 `SizedBox(height: 56)`
/// 这类字面量散落。
@immutable
class NoraHeights {
  /// 按语义构造关键高度;默认即标准高度体系。
  const NoraHeights({
    this.navBar = 56,
    this.miniPlayer = 60,
    this.rowCompact = 56,
    this.rowComfortable = 68,
    this.appBarCompact = 44,
    this.touchTarget = 48,
    this.coverLarge = 0.62,
    this.iconSm = 16,
    this.iconMd = 20,
    this.iconLg = 24,
  });

  /// 底部导航栏高度(不含系统安全区)。
  final double navBar;

  /// 迷你播放器高度。
  final double miniPlayer;

  /// 紧凑列表行高度(单行标题)。
  final double rowCompact;

  /// 舒适列表行高度(标题 + 副标题)。
  final double rowComfortable;

  /// 详情页紧凑返回栏高度。
  final double appBarCompact;

  /// 最小触控目标。遵循 Material 无障碍下限。
  final double touchTarget;

  /// 大封面占视口宽度的比例。
  final double coverLarge;

  /// 图标尺寸的三档大小。
  final double iconSm;
  final double iconMd;
  final double iconLg;

  /// 标准高度体系。
  static const NoraHeights standard = NoraHeights();

  /// Tab 根页底部需要预留的滚动留白:导航栏 + 迷你播放器 + 间距。
  double bottomInset({required bool hasMiniPlayer}) =>
      navBar + (hasMiniPlayer ? miniPlayer : 0) + 24;

  /// 复制并覆写部分高度值。
  NoraHeights copyWith({
    double? navBar,
    double? miniPlayer,
    double? rowCompact,
    double? rowComfortable,
    double? appBarCompact,
    double? touchTarget,
    double? coverLarge,
    double? iconSm,
    double? iconMd,
    double? iconLg,
  }) => NoraHeights(
    navBar: navBar ?? this.navBar,
    miniPlayer: miniPlayer ?? this.miniPlayer,
    rowCompact: rowCompact ?? this.rowCompact,
    rowComfortable: rowComfortable ?? this.rowComfortable,
    appBarCompact: appBarCompact ?? this.appBarCompact,
    touchTarget: touchTarget ?? this.touchTarget,
    coverLarge: coverLarge ?? this.coverLarge,
    iconSm: iconSm ?? this.iconSm,
    iconMd: iconMd ?? this.iconMd,
    iconLg: iconLg ?? this.iconLg,
  );

  /// 在两套高度之间逐值插值。
  static NoraHeights lerp(NoraHeights a, NoraHeights b, double t) => NoraHeights(
    navBar: _lerpD(a.navBar, b.navBar, t),
    miniPlayer: _lerpD(a.miniPlayer, b.miniPlayer, t),
    rowCompact: _lerpD(a.rowCompact, b.rowCompact, t),
    rowComfortable: _lerpD(a.rowComfortable, b.rowComfortable, t),
    appBarCompact: _lerpD(a.appBarCompact, b.appBarCompact, t),
    touchTarget: _lerpD(a.touchTarget, b.touchTarget, t),
    coverLarge: _lerpD(a.coverLarge, b.coverLarge, t),
    iconSm: _lerpD(a.iconSm, b.iconSm, t),
    iconMd: _lerpD(a.iconMd, b.iconMd, t),
    iconLg: _lerpD(a.iconLg, b.iconLg, t),
  );

  /// 序列化为主题包用的映射。
  Map<String, dynamic> toJson() => {
    'navBar': navBar,
    'miniPlayer': miniPlayer,
    'rowCompact': rowCompact,
    'rowComfortable': rowComfortable,
    'appBarCompact': appBarCompact,
    'touchTarget': touchTarget,
    'coverLarge': coverLarge,
    'iconSm': iconSm,
    'iconMd': iconMd,
    'iconLg': iconLg,
  };

  /// 从映射构造,缺失字段回退到 [fallback]。
  factory NoraHeights.fromJson(
    Map<String, dynamic> json, {
    required NoraHeights fallback,
  }) => NoraHeights(
    navBar: NoraSpace._d(json['navBar']) ?? fallback.navBar,
    miniPlayer: NoraSpace._d(json['miniPlayer']) ?? fallback.miniPlayer,
    rowCompact: NoraSpace._d(json['rowCompact']) ?? fallback.rowCompact,
    rowComfortable:
        NoraSpace._d(json['rowComfortable']) ?? fallback.rowComfortable,
    appBarCompact: NoraSpace._d(json['appBarCompact']) ?? fallback.appBarCompact,
    touchTarget: NoraSpace._d(json['touchTarget']) ?? fallback.touchTarget,
    coverLarge: NoraSpace._d(json['coverLarge']) ?? fallback.coverLarge,
    iconSm: NoraSpace._d(json['iconSm']) ?? fallback.iconSm,
    iconMd: NoraSpace._d(json['iconMd']) ?? fallback.iconMd,
    iconLg: NoraSpace._d(json['iconLg']) ?? fallback.iconLg,
  );
}

/// 阴影层级。整个应用只有两级 —— [none] 与 [raised]。
/// 需要靠阴影制造纵深的地方一律先问「能不能改用间距与底色」。
@immutable
class NoraElevation {
  /// 以两级阴影列表构造阴影层级。
  const NoraElevation({required this.none, required this.raised});

  /// 无阴影层级(空列表)。
  final List<BoxShadow> none;

  /// 弹层 / 悬浮导航用。`offset(0,4) blur 16 @ 6%`。
  final List<BoxShadow> raised;

  /// 默认浅色主题:只有 raised 有实际内容,且极轻。
  static NoraElevation standard(Color shadow) => NoraElevation(
    none: const [],
    raised: [
      BoxShadow(
        color: shadow,
        offset: const Offset(0, 4),
        blurRadius: 16,
      ),
    ],
  );

  /// 复制并替换阴影列表。
  NoraElevation copyWith({
    List<BoxShadow>? none,
    List<BoxShadow>? raised,
  }) => NoraElevation(none: none ?? this.none, raised: raised ?? this.raised);
}

/// 动效 token。保留原 `NoraCurves` / `NoraDurations` 的位置,值重设。
@immutable
class NoraMotion {
  /// 构造动效参数;默认即 [standard]。
  const NoraMotion({
    this.fast = MotionDurations.micro,
    this.normal = MotionDurations.contentFade,
    this.slow = MotionDurations.modalEnter,
    this.pageTransition = MotionDurations.pageEnter,
    this.stagger = MotionDurations.stagger,
    this.enter = MotionCurves.pageEnter,
    this.exit = MotionCurves.pageExit,
    this.emphasis = MotionCurves.modalEnter,
    this.pressScale = 0.98,
    this.enterOffset = 6,
  });

  /// 时长的四档:快速 / 常规 / 慢速 / 页面转场。
  final Duration fast;
  final Duration normal;
  final Duration slow;
  final Duration pageTransition;

  /// 列表错峰间隔。
  final Duration stagger;

  /// 缓动曲线的三个角色:进入 / 退出 / 强调。
  final Curve enter;
  final Curve exit;
  final Curve emphasis;

  /// 按下时的缩放。
  final double pressScale;

  /// 进入动画的上浮距离(逻辑像素)。
  final double enterOffset;

  /// 默认动效配置。
  static const NoraMotion standard = NoraMotion();

  /// 复制并覆写部分动效参数。
  NoraMotion copyWith({
    Duration? fast,
    Duration? normal,
    Duration? slow,
    Duration? pageTransition,
    Duration? stagger,
    Curve? enter,
    Curve? exit,
    Curve? emphasis,
    double? pressScale,
    double? enterOffset,
  }) => NoraMotion(
    fast: fast ?? this.fast,
    normal: normal ?? this.normal,
    slow: slow ?? this.slow,
    pageTransition: pageTransition ?? this.pageTransition,
    stagger: stagger ?? this.stagger,
    enter: enter ?? this.enter,
    exit: exit ?? this.exit,
    emphasis: emphasis ?? this.emphasis,
    pressScale: pressScale ?? this.pressScale,
    enterOffset: enterOffset ?? this.enterOffset,
  );

  /// 序列化为主题包用的映射(时长为毫秒数,曲线为名称)。
  Map<String, dynamic> toJson() => {
    'fast': fast.inMilliseconds,
    'normal': normal.inMilliseconds,
    'slow': slow.inMilliseconds,
    'pageTransition': pageTransition.inMilliseconds,
    'stagger': stagger.inMilliseconds,
    'enter': _CurveCodec.encode(enter),
    'exit': _CurveCodec.encode(exit),
    'emphasis': _CurveCodec.encode(emphasis),
    'pressScale': pressScale,
    'enterOffset': enterOffset,
  };

  /// 从映射构造,缺失或无法识别的字段回退到 [fallback]。
  factory NoraMotion.fromJson(
    Map<String, dynamic> json, {
    required NoraMotion fallback,
  }) => NoraMotion(
    fast: Duration(milliseconds: json['fast'] as int? ?? fallback.fast.inMilliseconds),
    normal: Duration(milliseconds: json['normal'] as int? ?? fallback.normal.inMilliseconds),
    slow: Duration(milliseconds: json['slow'] as int? ?? fallback.slow.inMilliseconds),
    pageTransition: Duration(milliseconds: json['pageTransition'] as int? ?? fallback.pageTransition.inMilliseconds),
    stagger: Duration(milliseconds: json['stagger'] as int? ?? fallback.stagger.inMilliseconds),
    enter: _CurveCodec.decode(json['enter'] as String?) ?? fallback.enter,
    exit: _CurveCodec.decode(json['exit'] as String?) ?? fallback.exit,
    emphasis: _CurveCodec.decode(json['emphasis'] as String?) ?? fallback.emphasis,
    pressScale: NoraSpace._d(json['pressScale']) ?? fallback.pressScale,
    enterOffset: NoraSpace._d(json['enterOffset']) ?? fallback.enterOffset,
  );
}

/// double 值的线性插值工具。
double _lerpD(double a, double b, double t) => a + (b - a) * t;

/// Curve 序列化/反序列化工具。
///
/// 只支持 Flutter 内置的常用 Curve，自定义 Curve 会回退到 fallback。
class _CurveCodec {
  /// 把曲线编码为名称;无法识别的曲线回退为 'easeOut'。
  static String encode(Curve curve) {
    if (curve == Curves.linear) return 'linear';
    if (curve == Curves.easeIn) return 'easeIn';
    if (curve == Curves.easeOut) return 'easeOut';
    if (curve == Curves.easeInOut) return 'easeInOut';
    if (curve == Curves.easeInCubic) return 'easeInCubic';
    if (curve == Curves.easeOutCubic) return 'easeOutCubic';
    if (curve == Curves.easeInOutCubic) return 'easeInOutCubic';
    if (curve == Curves.easeInQuad) return 'easeInQuad';
    if (curve == Curves.easeOutQuad) return 'easeOutQuad';
    if (curve == Curves.easeInOutQuad) return 'easeInOutQuad';
    if (curve == Curves.easeInQuart) return 'easeInQuart';
    if (curve == Curves.easeOutQuart) return 'easeOutQuart';
    if (curve == Curves.easeInOutQuart) return 'easeInOutQuart';
    if (curve == Curves.fastOutSlowIn) return 'fastOutSlowIn';
    if (curve == Curves.slowMiddle) return 'slowMiddle';
    if (curve == Curves.bounceIn) return 'bounceIn';
    if (curve == Curves.bounceOut) return 'bounceOut';
    if (curve == Curves.bounceInOut) return 'bounceInOut';
    if (curve == Curves.elasticIn) return 'elasticIn';
    if (curve == Curves.elasticOut) return 'elasticOut';
    if (curve == Curves.elasticInOut) return 'elasticInOut';
    // 无法识别的 Curve 默认为 easeOut
    return 'easeOut';
  }

  /// 按名称解码曲线;未知名称返回 null,由调用方回退。
  static Curve? decode(String? name) {
    if (name == null) return null;
    switch (name) {
      case 'linear':
        return Curves.linear;
      case 'easeIn':
        return Curves.easeIn;
      case 'easeOut':
        return Curves.easeOut;
      case 'easeInOut':
        return Curves.easeInOut;
      case 'easeInCubic':
        return Curves.easeInCubic;
      case 'easeOutCubic':
        return Curves.easeOutCubic;
      case 'easeInOutCubic':
        return Curves.easeInOutCubic;
      case 'easeInQuad':
        return Curves.easeInQuad;
      case 'easeOutQuad':
        return Curves.easeOutQuad;
      case 'easeInOutQuad':
        return Curves.easeInOutQuad;
      case 'easeInQuart':
        return Curves.easeInQuart;
      case 'easeOutQuart':
        return Curves.easeOutQuart;
      case 'easeInOutQuart':
        return Curves.easeInOutQuart;
      case 'fastOutSlowIn':
        return Curves.fastOutSlowIn;
      case 'slowMiddle':
        return Curves.slowMiddle;
      case 'bounceIn':
        return Curves.bounceIn;
      case 'bounceOut':
        return Curves.bounceOut;
      case 'bounceInOut':
        return Curves.bounceInOut;
      case 'elasticIn':
        return Curves.elasticIn;
      case 'elasticOut':
        return Curves.elasticOut;
      case 'elasticInOut':
        return Curves.elasticInOut;
      default:
        return null;
    }
  }
}
