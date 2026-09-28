import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// 应用设置(P0 会话内内存态,后续版本持久化到本地存储)。
class AppSettings {
  const AppSettings({
    this.ambientEffects = true,
    this.frostedGlass = true,
    this.fontScale = 1.0,
    this.homeSwipe = true,
    this.hidePlayerBarOnKeyboard = true,
    this.preloadPages = false,
    this.crossfade = false,
    this.autoSourceSwitchEnabled = false,
    this.skipOnPlaybackFailure = false,
    this.playbackSettingsError,
    this.savingPlaybackSettings = false,
    this.defaultPlatform = 'agg',
    this.cacheLimitLabel = '1GB',
    this.autoCache = true,
    this.cacheSettingsError,
    this.savingCacheSettings = false,
  });

  /// 环境氛围动效。
  final bool ambientEffects;

  /// 磨玻璃效果（半透明卡片 + 背景模糊）。
  final bool frostedGlass;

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

  /// Playback, downloads and casting share the persisted source policy.
  final bool autoSourceSwitchEnabled;
  final bool skipOnPlaybackFailure;
  final String? playbackSettingsError;
  final bool savingPlaybackSettings;

  /// 默认搜索平台,'agg' 表示聚合。
  final String defaultPlatform;

  /// 缓存上限文案(如 '512MB' / '1GB' / '2GB')。
  final String cacheLimitLabel;

  /// 自动缓存播放过的歌曲。
  final bool autoCache;
  final String? cacheSettingsError;
  final bool savingCacheSettings;

  AppSettings copyWith({
    bool? ambientEffects,
    bool? frostedGlass,
    double? fontScale,
    bool? homeSwipe,
    bool? hidePlayerBarOnKeyboard,
    bool? preloadPages,
    bool? crossfade,
    bool? autoSourceSwitchEnabled,
    bool? skipOnPlaybackFailure,
    String? playbackSettingsError,
    bool? savingPlaybackSettings,
    String? defaultPlatform,
    String? cacheLimitLabel,
    bool? autoCache,
    String? cacheSettingsError,
    bool? savingCacheSettings,
  }) => AppSettings(
    ambientEffects: ambientEffects ?? this.ambientEffects,
    frostedGlass: frostedGlass ?? this.frostedGlass,
    fontScale: fontScale ?? this.fontScale,
    homeSwipe: homeSwipe ?? this.homeSwipe,
    hidePlayerBarOnKeyboard:
        hidePlayerBarOnKeyboard ?? this.hidePlayerBarOnKeyboard,
    preloadPages: preloadPages ?? this.preloadPages,
    crossfade: crossfade ?? this.crossfade,
    autoSourceSwitchEnabled:
        autoSourceSwitchEnabled ?? this.autoSourceSwitchEnabled,
    skipOnPlaybackFailure: skipOnPlaybackFailure ?? this.skipOnPlaybackFailure,
    playbackSettingsError: playbackSettingsError,
    savingPlaybackSettings:
        savingPlaybackSettings ?? this.savingPlaybackSettings,
    defaultPlatform: defaultPlatform ?? this.defaultPlatform,
    cacheLimitLabel: cacheLimitLabel ?? this.cacheLimitLabel,
    autoCache: autoCache ?? this.autoCache,
    cacheSettingsError: cacheSettingsError,
    savingCacheSettings: savingCacheSettings ?? this.savingCacheSettings,
  );
}

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => AppSettings(
    autoSourceSwitchEnabled:
        ref
            .read(libraryPersistenceProvider)
            .read('playback-settings')?['autoSourceSwitchEnabled'] ==
        true,
    skipOnPlaybackFailure:
        ref
            .read(libraryPersistenceProvider)
            .read('playback-settings')?['skipOnPlaybackFailure'] ==
        true,
    ambientEffects:
        ref
            .read(libraryPersistenceProvider)
            .read('theme-effects')?['ambient'] !=
        false,
    frostedGlass:
        ref
            .read(libraryPersistenceProvider)
            .read('theme-effects')?['frosted'] !=
        false,
    autoCache:
        ref
                .read(libraryPersistenceProvider)
                .read('audio-cache-settings')?['enabled']
            as bool? ??
        true,
  );

  void setAmbientEffects(bool v) {
    state = state.copyWith(ambientEffects: v);
    unawaited(
      ref
          .read(libraryPersistenceProvider)
          .write('theme-effects', {'ambient': v, 'frosted': state.frostedGlass})
          .catchError((Object _) {}),
    );
  }

  void setFrostedGlass(bool v) {
    state = state.copyWith(frostedGlass: v);
    unawaited(
      ref
          .read(libraryPersistenceProvider)
          .write('theme-effects', {
            'ambient': state.ambientEffects,
            'frosted': v,
          })
          .catchError((Object _) {}),
    );
  }

  void setFontScale(double v) =>
      state = state.copyWith(fontScale: v.clamp(0.85, 1.2));
  void setHomeSwipe(bool v) => state = state.copyWith(homeSwipe: v);
  void setHidePlayerBarOnKeyboard(bool v) =>
      state = state.copyWith(hidePlayerBarOnKeyboard: v);
  void setPreloadPages(bool v) => state = state.copyWith(preloadPages: v);
  void setCrossfade(bool v) => state = state.copyWith(crossfade: v);

  Future<void> setAutoSourceSwitchEnabled(bool v) =>
      _savePlaybackSettings(autoSourceSwitchEnabled: v);
  Future<void> setSkipOnPlaybackFailure(bool v) =>
      _savePlaybackSettings(skipOnPlaybackFailure: v);

  Future<void> _savePlaybackSettings({
    bool? autoSourceSwitchEnabled,
    bool? skipOnPlaybackFailure,
  }) async {
    if (state.savingPlaybackSettings) return;
    final next = state.copyWith(
      autoSourceSwitchEnabled: autoSourceSwitchEnabled,
      skipOnPlaybackFailure: skipOnPlaybackFailure,
    );
    state = state.copyWith(savingPlaybackSettings: true);
    try {
      await ref.read(libraryPersistenceProvider).writeConfirmed(
        'playback-settings',
        {
          'autoSourceSwitchEnabled': next.autoSourceSwitchEnabled,
          'skipOnPlaybackFailure': next.skipOnPlaybackFailure,
        },
      );
      if (ref.mounted) {
        state = state.copyWith(
          autoSourceSwitchEnabled: next.autoSourceSwitchEnabled,
          skipOnPlaybackFailure: next.skipOnPlaybackFailure,
          savingPlaybackSettings: false,
        );
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          savingPlaybackSettings: false,
          playbackSettingsError: '播放设置保存失败，请重试',
        );
      }
    }
  }

  void setDefaultPlatform(String v) =>
      state = state.copyWith(defaultPlatform: v);
  void setCacheLimitLabel(String v) =>
      state = state.copyWith(cacheLimitLabel: v);
  Future<void> setAutoCache(bool v) async {
    if (state.savingCacheSettings) return;
    state = state.copyWith(savingCacheSettings: true);
    try {
      await ref.read(libraryPersistenceProvider).write('audio-cache-settings', {
        'enabled': v,
      });
      if (ref.mounted) {
        state = state.copyWith(autoCache: v, savingCacheSettings: false);
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          cacheSettingsError: '自动缓存设置保存失败，请重试',
          savingCacheSettings: false,
        );
      }
    }
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
