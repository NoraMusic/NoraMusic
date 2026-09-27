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
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
