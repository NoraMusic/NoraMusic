import 'package:flutter/foundation.dart';

/// 播放页「场景」配置:背景模式、封面形态、歌词样式、页面布局与前景明暗。
///
/// 写在主题 JSON 的 `player.preset / player.background / player.cover /
/// player.lyrics / player.lyricsBackground / player.layout /
/// player.foreground` 下,全部可选。解析顺序是 预设 → 显式字段,显式字段优先。
/// `lyricsBackground` 是歌词页独立背景,以主背景为底做增量覆盖;缺省时
/// 歌词页沿用主背景。旧主题包没有这些键时,结果与改造前的播放页一致
/// (即 [standard])。

enum PlayerBackgroundMode {
  /// 封面整体模糊铺满背景。
  coverBlur,
  /// 封面提取色做渐变背景。
  coverGradient,
  /// 主题自带的渐变色背景。
  themeGradient,
  /// 主题提供的图片背景。
  image,
  /// 纯色背景。
  solid,

  /// 封面中心清晰、向边缘渐隐模糊(类似 Apple Music 全屏播放页):
  /// 底层是放大的模糊封面,上层用径向渐隐遮罩叠一张清晰封面。
  coverFocus,

  /// 仅使用清晰封面铺满背景,不做模糊或渐隐处理。
  coverOnly,
}

/// 播放页封面形态。
enum PlayerCoverShape { rounded, square, circle, vinyl }

/// 封面光晕样式。
enum PlayerHaloStyle { sweep, glow, none }

/// 歌词对齐方式。
enum PlayerLyricsAlign { center, left }

/// 当前歌词行的高亮方式。
enum PlayerLyricsHighlight { gradient, solid, glow }

/// 场景预设:一组背景/封面/歌词/布局的默认组合,主题显式字段可逐项覆盖。
enum PlayerPreset {
  standard,
  immersive,
  vinyl,
  aurora,
  minimal,
  coverFocus,
  coverOnly,
}

/// 播放页布局:`standard` 为封面大部件布局,`immersive` 为封面铺满背景、
/// 无封面部件、当前歌词浮动的沉浸布局。
enum PlayerPageLayout { standard, immersive }

/// 播放页前景(文字/图标)明暗:`auto` 跟随主题亮度,`light` 强制浅色前景
/// (用于深色遮罩上的白字),`dark` 强制深色前景。
enum PlayerForeground { auto, light, dark }

/// 按枚举 name 宽松查找;非字符串或未知名称返回 null,由调用方回退。
T? _enumByName<T extends Enum>(List<T> values, Object? raw) {
  if (raw is! String) return null;
  for (final value in values) {
    if (value.name == raw) return value;
  }
  return null;
}

/// 主题里的颜色可以写 ARGB 整数,也可以写 `#RRGGBB` / `#AARRGGBB`。
int? _parseColor(Object? raw) {
  if (raw is int) return raw;
  if (raw is! String || !raw.startsWith('#')) return null;
  final hex = raw.substring(1);
  final value = int.tryParse(hex, radix: 16);
  if (value == null) return null;
  return switch (hex.length) {
    6 => 0xFF000000 | value,
    8 => value,
    _ => null,
  };
}

/// 把数值夹到 [min, max] 区间;非数值输入返回 [fallback]。
double _clamp(Object? raw, double fallback, double min, double max) =>
    raw is num ? raw.toDouble().clamp(min, max) : fallback;

/// 播放页/歌词页背景规格:模式、渐变漂移与颜色/图片资源。
@immutable
class PlayerBackgroundSpec {
  /// 构造背景规格;默认封面模糊。
  const PlayerBackgroundSpec({
    this.mode = PlayerBackgroundMode.coverBlur,
    this.flow = false,
    this.flowDuration = 18000,
    this.colors = const [],
    this.backgroundImage,
    this.imageBlur = 0,
  });

  /// 背景渲染模式。
  final PlayerBackgroundMode mode;

  /// 渐变类背景是否缓慢漂移。
  final bool flow;

  /// 漂移一个周期的毫秒数。
  final int flowDuration;

  /// `themeGradient` 使用的颜色(ARGB);`solid` 取第一个。
  final List<int> colors;

  /// `image` 模式的图片。安装后会被解析成主题目录下的 `file://` 绝对路径。
  final String? backgroundImage;

  /// `image` 模式的模糊强度。封面模糊用的是 `backgroundBlurIntensity`。
  final double imageBlur;

  /// 用 JSON 中的显式字段覆盖当前规格;未写出的字段保持原值。
  PlayerBackgroundSpec merge(Map<String, dynamic> json) {
    final rawColors = json['colors'];
    final parsedColors = rawColors is List
        ? rawColors.map(_parseColor).whereType<int>().toList()
        : null;
    return PlayerBackgroundSpec(
      mode: _enumByName(PlayerBackgroundMode.values, json['mode']) ?? mode,
      flow: json['flow'] is bool ? json['flow'] as bool : flow,
      flowDuration: json['flowDuration'] is num
          ? (json['flowDuration'] as num).toInt().clamp(4000, 120000)
          : flowDuration,
      colors: parsedColors == null || parsedColors.isEmpty
          ? colors
          : List.unmodifiable(parsedColors),
      backgroundImage: json['backgroundImage'] is String
          ? json['backgroundImage'] as String
          : backgroundImage,
      imageBlur: _clamp(json['imageBlur'], imageBlur, 0, 60),
    );
  }

  /// 序列化为主题包 JSON 的 `background` 段。
  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'flow': flow,
    'flowDuration': flowDuration,
    if (colors.isNotEmpty) 'colors': colors,
    if (backgroundImage != null) 'backgroundImage': backgroundImage,
    'imageBlur': imageBlur,
  };

  /// 逐字段比较相等。
  @override
  bool operator ==(Object other) =>
      other is PlayerBackgroundSpec &&
      other.mode == mode &&
      other.flow == flow &&
      other.flowDuration == flowDuration &&
      listEquals(other.colors, colors) &&
      other.backgroundImage == backgroundImage &&
      other.imageBlur == imageBlur;

  /// 与 == 一致的全字段哈希。
  @override
  int get hashCode => Object.hash(
    mode,
    flow,
    flowDuration,
    Object.hashAll(colors),
    backgroundImage,
    imageBlur,
  );
}

/// 播放页封面形态规格:形状、光晕与旋转。
@immutable
class PlayerCoverSpec {
  /// 构造封面规格;默认圆角矩形 + 扫光光晕。
  const PlayerCoverSpec({
    this.shape = PlayerCoverShape.rounded,
    this.halo = PlayerHaloStyle.sweep,
    this.spin = false,
    this.spinDuration = 24000,
  });

  /// 封面形状。
  final PlayerCoverShape shape;
  /// 光晕样式。
  final PlayerHaloStyle halo;

  /// 播放时匀速旋转,暂停时停在当前角度。
  final bool spin;
  /// 旋转一周的毫秒数。
  final int spinDuration;

  /// 封面是否为圆形/黑胶形态(影响旋转与遮罩逻辑)。
  bool get isRound =>
      shape == PlayerCoverShape.circle || shape == PlayerCoverShape.vinyl;

  /// 用 JSON 中的显式字段覆盖当前规格;未写出的字段保持原值。
  PlayerCoverSpec merge(Map<String, dynamic> json) => PlayerCoverSpec(
    shape: _enumByName(PlayerCoverShape.values, json['shape']) ?? shape,
    halo: _enumByName(PlayerHaloStyle.values, json['halo']) ?? halo,
    spin: json['spin'] is bool ? json['spin'] as bool : spin,
    spinDuration: json['spinDuration'] is num
        ? (json['spinDuration'] as num).toInt().clamp(4000, 120000)
        : spinDuration,
  );

  /// 序列化为主题包 JSON 的 `cover` 段。
  Map<String, dynamic> toJson() => {
    'shape': shape.name,
    'halo': halo.name,
    'spin': spin,
    'spinDuration': spinDuration,
  };

  /// 逐字段比较相等。
  @override
  bool operator ==(Object other) =>
      other is PlayerCoverSpec &&
      other.shape == shape &&
      other.halo == halo &&
      other.spin == spin &&
      other.spinDuration == spinDuration;

  /// 与 == 一致的全字段哈希。
  @override
  int get hashCode => Object.hash(shape, halo, spin, spinDuration);
}

/// 歌词渲染规格:对齐、高亮、层级明暗/模糊与翻译行呈现。
@immutable
class PlayerLyricsSpec {
  /// 构造歌词规格;默认居中渐变高亮。
  const PlayerLyricsSpec({
    this.align = PlayerLyricsAlign.center,
    this.highlight = PlayerLyricsHighlight.gradient,
    this.activeScale = 5,
    this.inactiveOpacity = const [0.6, 0.4, 0.25],
    this.blurInactive = 0,
    this.lineHeight = 1.5,
    this.fadeEdge = 0.16,
    this.showTranslation = true,
    this.translationScale = 0.75,
  });

  /// 歌词对齐方式。
  final PlayerLyricsAlign align;
  /// 当前行高亮方式。
  final PlayerLyricsHighlight highlight;

  /// 当前行比其他行大多少字号。
  final double activeScale;

  /// 距当前行 1、2、≥3 行时的不透明度。
  final List<double> inactiveOpacity;

  /// 非当前行的模糊强度,每远一行乘以距离,上限 3 行。
  final double blurInactive;
  /// 行高倍数。
  final double lineHeight;

  /// 顶部与底部的渐隐比例(0–0.4)。
  final double fadeEdge;

  /// 有翻译歌词时显示在原文下方。
  final bool showTranslation;
  /// 翻译行相对原文的字号比例。
  final double translationScale;

  /// 按距当前行的行数取该行的不透明度。
  double opacityAt(int distance) {
    if (distance <= 0) return 1;
    if (inactiveOpacity.isEmpty) return 1;
    return inactiveOpacity[(distance - 1).clamp(0, inactiveOpacity.length - 1)];
  }

  /// 用 JSON 中的显式字段覆盖当前规格;数值一律夹到合法区间。
  PlayerLyricsSpec merge(Map<String, dynamic> json) {
    final rawOpacity = json['inactiveOpacity'];
    final opacity = rawOpacity is List
        ? rawOpacity
              .whereType<num>()
              .map((v) => v.toDouble().clamp(0.0, 1.0))
              .toList()
        : null;
    return PlayerLyricsSpec(
      align: _enumByName(PlayerLyricsAlign.values, json['align']) ?? align,
      highlight:
          _enumByName(PlayerLyricsHighlight.values, json['highlight']) ??
          highlight,
      activeScale: _clamp(json['activeScale'], activeScale, 0, 16),
      inactiveOpacity: opacity == null || opacity.isEmpty
          ? inactiveOpacity
          : List.unmodifiable(opacity),
      blurInactive: _clamp(json['blurInactive'], blurInactive, 0, 6),
      lineHeight: _clamp(json['lineHeight'], lineHeight, 1, 2.4),
      fadeEdge: _clamp(json['fadeEdge'], fadeEdge, 0, 0.4),
      showTranslation: json['showTranslation'] is bool
          ? json['showTranslation'] as bool
          : showTranslation,
      translationScale: _clamp(
        json['translationScale'],
        translationScale,
        0.5,
        1,
      ),
    );
  }

  /// 序列化为主题包 JSON 的 `lyrics` 段。
  Map<String, dynamic> toJson() => {
    'align': align.name,
    'highlight': highlight.name,
    'activeScale': activeScale,
    'inactiveOpacity': inactiveOpacity,
    'blurInactive': blurInactive,
    'lineHeight': lineHeight,
    'fadeEdge': fadeEdge,
    'showTranslation': showTranslation,
    'translationScale': translationScale,
  };

  /// 逐字段比较相等(含明暗列表)。
  @override
  bool operator ==(Object other) =>
      other is PlayerLyricsSpec &&
      other.align == align &&
      other.highlight == highlight &&
      other.activeScale == activeScale &&
      listEquals(other.inactiveOpacity, inactiveOpacity) &&
      other.blurInactive == blurInactive &&
      other.lineHeight == lineHeight &&
      other.fadeEdge == fadeEdge &&
      other.showTranslation == showTranslation &&
      other.translationScale == translationScale;

  /// 与 == 一致的全字段哈希。
  @override
  int get hashCode => Object.hash(
    align,
    highlight,
    activeScale,
    Object.hashAll(inactiveOpacity),
    blurInactive,
    lineHeight,
    fadeEdge,
    showTranslation,
    translationScale,
  );
}

/// 播放页场景 token 聚合:预设 + 背景 / 封面 / 歌词 / 布局 / 前景明暗。
@immutable
class NoraPlayerSceneTokens {
  /// 构造场景;不传即 [standard](与改造前播放页一致)。
  const NoraPlayerSceneTokens({
    this.preset = PlayerPreset.standard,
    this.background = const PlayerBackgroundSpec(),
    this.cover = const PlayerCoverSpec(),
    this.lyrics = const PlayerLyricsSpec(),
    this.layout = PlayerPageLayout.standard,
    this.foreground = PlayerForeground.auto,
    this.lyricsBackground,
  });

  /// 场景预设,决定各子规格的默认组合。
  final PlayerPreset preset;
  /// 播放页背景规格。
  final PlayerBackgroundSpec background;
  /// 播放页封面规格。
  final PlayerCoverSpec cover;
  /// 歌词渲染规格。
  final PlayerLyricsSpec lyrics;

  /// 播放页布局,见 [PlayerPageLayout]。
  final PlayerPageLayout layout;

  /// 播放页前景明暗,见 [PlayerForeground]。
  final PlayerForeground foreground;

  /// 歌词页独立背景;为 null 时沿用 [background]。
  final PlayerBackgroundSpec? lyricsBackground;

  /// 与改造前播放页一致的默认场景。
  static const standard = NoraPlayerSceneTokens();

  /// 预设展开后的场景。主题显式写出的字段会在 [fromPlayerJson] 里覆盖它。
  static NoraPlayerSceneTokens forPreset(PlayerPreset preset) =>
      switch (preset) {
        PlayerPreset.standard => standard,
        PlayerPreset.immersive => const NoraPlayerSceneTokens(
          preset: PlayerPreset.immersive,
          background: PlayerBackgroundSpec(
            mode: PlayerBackgroundMode.coverBlur,
          ),
          cover: PlayerCoverSpec(halo: PlayerHaloStyle.glow),
          lyrics: PlayerLyricsSpec(
            highlight: PlayerLyricsHighlight.solid,
            activeScale: 7,
            blurInactive: 1.2,
            inactiveOpacity: [0.55, 0.35, 0.2],
          ),
          layout: PlayerPageLayout.immersive,
        ),
        PlayerPreset.coverFocus => const NoraPlayerSceneTokens(
          preset: PlayerPreset.coverFocus,
          background: PlayerBackgroundSpec(
            mode: PlayerBackgroundMode.coverFocus,
          ),
          // 清晰封面由背景层展示，避免叠加独立封面挡住渐隐效果。
          layout: PlayerPageLayout.immersive,
          lyricsBackground: PlayerBackgroundSpec(
            mode: PlayerBackgroundMode.coverBlur,
          ),
        ),
        PlayerPreset.coverOnly => const NoraPlayerSceneTokens(
          preset: PlayerPreset.coverOnly,
          background: PlayerBackgroundSpec(
            mode: PlayerBackgroundMode.coverOnly,
          ),
          layout: PlayerPageLayout.immersive,
          lyricsBackground: PlayerBackgroundSpec(
            mode: PlayerBackgroundMode.coverOnly,
          ),
        ),
        PlayerPreset.vinyl => const NoraPlayerSceneTokens(
          preset: PlayerPreset.vinyl,
          background: PlayerBackgroundSpec(
            mode: PlayerBackgroundMode.coverGradient,
          ),
          cover: PlayerCoverSpec(
            shape: PlayerCoverShape.vinyl,
            halo: PlayerHaloStyle.none,
            spin: true,
          ),
        ),
        PlayerPreset.aurora => const NoraPlayerSceneTokens(
          preset: PlayerPreset.aurora,
          background: PlayerBackgroundSpec(
            mode: PlayerBackgroundMode.coverGradient,
            flow: true,
          ),
          cover: PlayerCoverSpec(halo: PlayerHaloStyle.glow),
          lyrics: PlayerLyricsSpec(highlight: PlayerLyricsHighlight.glow),
        ),
        PlayerPreset.minimal => const NoraPlayerSceneTokens(
          preset: PlayerPreset.minimal,
          background: PlayerBackgroundSpec(mode: PlayerBackgroundMode.solid),
          cover: PlayerCoverSpec(
            shape: PlayerCoverShape.square,
            halo: PlayerHaloStyle.none,
          ),
          lyrics: PlayerLyricsSpec(
            align: PlayerLyricsAlign.left,
            highlight: PlayerLyricsHighlight.solid,
            activeScale: 3,
          ),
        ),
      };

  /// 从 `player` 对象读取场景。`preset` 存在时以预设为底,否则以 [fallback] 为底。
  factory NoraPlayerSceneTokens.fromPlayerJson(
    Map<String, dynamic> json, {
    NoraPlayerSceneTokens fallback = standard,
  }) {
    Map<String, dynamic>? asMap(Object? raw) =>
        raw is Map ? raw.map((k, v) => MapEntry(k.toString(), v)) : null;
    final preset = _enumByName(PlayerPreset.values, json['preset']);
    final base = preset == null ? fallback : forPreset(preset);
    final background = asMap(json['background']);
    final cover = asMap(json['cover']);
    final lyrics = asMap(json['lyrics']);
    final lyricsBackground = asMap(json['lyricsBackground']);
    final resolvedBackground = background == null
        ? base.background
        : base.background.merge(background);
    return NoraPlayerSceneTokens(
      preset: base.preset,
      background: resolvedBackground,
      cover: cover == null ? base.cover : base.cover.merge(cover),
      lyrics: lyrics == null ? base.lyrics : base.lyrics.merge(lyrics),
      layout:
          _enumByName(PlayerPageLayout.values, json['layout']) ?? base.layout,
      foreground:
          _enumByName(PlayerForeground.values, json['foreground']) ??
          base.foreground,
      // 歌词页背景以主背景为底做增量覆盖,主题可以只写差异字段。
      lyricsBackground: lyricsBackground == null
          ? base.lyricsBackground
          : resolvedBackground.merge(lyricsBackground),
    );
  }

  /// 序列化为主题包 JSON 的场景段,嵌套各子规格。
  Map<String, dynamic> toJson() => {
    'preset': preset.name,
    'background': background.toJson(),
    'cover': cover.toJson(),
    'lyrics': lyrics.toJson(),
    'layout': layout.name,
    'foreground': foreground.name,
    if (lyricsBackground != null)
      'lyricsBackground': lyricsBackground!.toJson(),
  };

  /// 逐子规格比较相等。
  @override
  bool operator ==(Object other) =>
      other is NoraPlayerSceneTokens &&
      other.preset == preset &&
      other.background == background &&
      other.cover == cover &&
      other.lyrics == lyrics &&
      other.layout == layout &&
      other.foreground == foreground &&
      other.lyricsBackground == lyricsBackground;

  /// 与 == 一致的全字段哈希。
  @override
  int get hashCode => Object.hash(
    preset,
    background,
    cover,
    lyrics,
    layout,
    foreground,
    lyricsBackground,
  );
}
