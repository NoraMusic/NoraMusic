import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 应用设置(P0 会话内内存态,后续版本持久化到本地存储)。
class AppSettings {
  const AppSettings({
    this.ambientEffects = true,
    this.fontScale = 1.0,
    this.homeSwipe = true,
    this.hidePlayerBarOnKeyboard = true,
    this.preloadPages = false,
    this.crossfade = false,
    this.autoSourceSwitchEnabled = false,
    this.defaultPlatform = 'agg',
    this.cacheLimitLabel = '1GB',
    this.autoCache = true,
    this.metaBasic = true,
    this.metaCover = true,
    this.metaLyrics = true,
    this.separateLrc = false,
    this.lyricFormat = '逐字歌词',
    this.downloadNamePattern = '%t - %s',
  });

  /// 环境氛围动效。
  final bool ambientEffects;

  /// 全局字体缩放(0.85 ~ 1.2)。
  final double fontScale;

  /// 首页左右滑动切 Tab。
  final bool homeSwipe;

  /// 键盘弹出时隐藏播放条。
  final bool hidePlayerBarOnKeyboard;

  /// 预加载相邻页面。
  final bool preloadPages;

  /// 切歌交叉淡入淡出。
  final bool crossfade;

  /// 自动换源。doc09 §10 约束:默认 false,仅 /settings/sources 入口可开启,
  /// 其他页面不得提供开关。
  final bool autoSourceSwitchEnabled;

  /// 默认搜索平台,'agg' 表示聚合。
  final String defaultPlatform;

  /// 缓存上限文案(如 '512MB' / '1GB' / '2GB')。
  final String cacheLimitLabel;

  /// 自动缓存播放过的歌曲。
  final bool autoCache;

  /// 元数据策略:基础信息。
  final bool metaBasic;

  /// 元数据策略:封面。
  final bool metaCover;

  /// 元数据策略:歌词。
  final bool metaLyrics;

  /// 歌词单独保存为 .lrc 文件。
  final bool separateLrc;

  /// 歌词格式偏好(如「逐字歌词」「逐行歌词」)。
  final String lyricFormat;

  /// 下载文件命名模板,%t=标题 %s=歌手。
  final String downloadNamePattern;

  AppSettings copyWith({
    bool? ambientEffects,
    double? fontScale,
    bool? homeSwipe,
    bool? hidePlayerBarOnKeyboard,
    bool? preloadPages,
    bool? crossfade,
    bool? autoSourceSwitchEnabled,
    String? defaultPlatform,
    String? cacheLimitLabel,
    bool? autoCache,
    bool? metaBasic,
    bool? metaCover,
    bool? metaLyrics,
    bool? separateLrc,
    String? lyricFormat,
    String? downloadNamePattern,
  }) => AppSettings(
    ambientEffects: ambientEffects ?? this.ambientEffects,
    fontScale: fontScale ?? this.fontScale,
    homeSwipe: homeSwipe ?? this.homeSwipe,
    hidePlayerBarOnKeyboard:
        hidePlayerBarOnKeyboard ?? this.hidePlayerBarOnKeyboard,
    preloadPages: preloadPages ?? this.preloadPages,
    crossfade: crossfade ?? this.crossfade,
    autoSourceSwitchEnabled:
        autoSourceSwitchEnabled ?? this.autoSourceSwitchEnabled,
    defaultPlatform: defaultPlatform ?? this.defaultPlatform,
    cacheLimitLabel: cacheLimitLabel ?? this.cacheLimitLabel,
    autoCache: autoCache ?? this.autoCache,
    metaBasic: metaBasic ?? this.metaBasic,
    metaCover: metaCover ?? this.metaCover,
    metaLyrics: metaLyrics ?? this.metaLyrics,
    separateLrc: separateLrc ?? this.separateLrc,
    lyricFormat: lyricFormat ?? this.lyricFormat,
    downloadNamePattern: downloadNamePattern ?? this.downloadNamePattern,
  );
}

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => const AppSettings();

  void setAmbientEffects(bool v) => state = state.copyWith(ambientEffects: v);
  void setFontScale(double v) =>
      state = state.copyWith(fontScale: v.clamp(0.85, 1.2));
  void setHomeSwipe(bool v) => state = state.copyWith(homeSwipe: v);
  void setHidePlayerBarOnKeyboard(bool v) =>
      state = state.copyWith(hidePlayerBarOnKeyboard: v);
  void setPreloadPages(bool v) => state = state.copyWith(preloadPages: v);
  void setCrossfade(bool v) => state = state.copyWith(crossfade: v);

  /// doc09 §10:仅 /settings/sources 入口可调用,默认 false。
  void setAutoSourceSwitchEnabled(bool v) =>
      state = state.copyWith(autoSourceSwitchEnabled: v);
  void setDefaultPlatform(String v) =>
      state = state.copyWith(defaultPlatform: v);
  void setCacheLimitLabel(String v) =>
      state = state.copyWith(cacheLimitLabel: v);
  void setAutoCache(bool v) => state = state.copyWith(autoCache: v);
  void setMetaBasic(bool v) => state = state.copyWith(metaBasic: v);
  void setMetaCover(bool v) => state = state.copyWith(metaCover: v);
  void setMetaLyrics(bool v) => state = state.copyWith(metaLyrics: v);
  void setSeparateLrc(bool v) => state = state.copyWith(separateLrc: v);
  void setLyricFormat(String v) => state = state.copyWith(lyricFormat: v);
  void setDownloadNamePattern(String v) =>
      state = state.copyWith(downloadNamePattern: v);
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
