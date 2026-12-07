import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/domain/track_transition.dart';

/// 应用设置；需要跨会话保留的选项由对应的设置写入本地存储。
class AppSettings {
  /// 创建设置快照;默认值即首次启动的推荐配置。
  const AppSettings({
    this.frostedGlass = true,
    this.fontScale = 1.0,
    this.homeSwipe = true,
    this.crossfade = true,
    this.trackTransition = TrackTransitionMode.shortFade,
    this.autoPlayOnStartup = false,
    this.autoSourceSwitchEnabled = true,
    this.skipOnPlaybackFailure = true,
    this.togetherChatNotifications = false,
    this.togetherApprovalNotifications = true,
    this.notificationSettingsError,
    this.savingNotificationSettings = false,
    this.playbackSettingsError,
    this.savingPlaybackSettings = false,
    this.defaultPlatform = 'agg',
    this.cacheLimitLabel = '4GB',
    this.autoCache = true,
    this.cacheSettingsError,
    this.savingCacheSettings = false,
  });

  /// 磨玻璃效果（半透明卡片 + 背景模糊）。
  final bool frostedGlass;

  /// 全局字体缩放(0.85 ~ 1.2)。
  final double fontScale;

  /// 首页左右滑动切 Tab。
  final bool homeSwipe;

  /// 切换歌曲时先淡出当前曲目，再淡入下一首。
  final bool crossfade;

  /// 已准备好的本地音轨在自动切歌时使用的过渡方式。
  final TrackTransitionMode trackTransition;

  /// 本机冷启动时从上次的歌曲开始播放；不随账号同步。
  final bool autoPlayOnStartup;

  /// 播放、下载与投屏共用持久化的换源策略。
  final bool autoSourceSwitchEnabled;

  /// 播放失败时自动跳到下一首。
  final bool skipOnPlaybackFailure;

  /// 播放设置保存失败提示,下次保存时重置。
  final String? playbackSettingsError;

  /// 播放设置是否正在保存,保存期间禁用相关开关。
  final bool savingPlaybackSettings;

  /// 一起听房间通知：聊天默认关闭，审批默认开启。
  final bool togetherChatNotifications;
  final bool togetherApprovalNotifications;

  /// 通知设置保存失败提示,下次保存时重置。
  final String? notificationSettingsError;

  /// 通知设置是否正在保存,保存期间禁用相关开关。
  final bool savingNotificationSettings;

  /// 默认搜索平台,'agg' 表示聚合。
  final String defaultPlatform;

  /// 缓存上限文案(如 '512MB' / '1GB' / '2GB')。
  final String cacheLimitLabel;

  /// 自动缓存播放过的歌曲。
  final bool autoCache;

  /// 缓存设置保存失败提示,下次保存时重置。
  final String? cacheSettingsError;

  /// 缓存设置是否正在保存,保存期间禁用开关。
  final bool savingCacheSettings;

  /// 复制当前快照并覆盖指定字段;错误提示字段不显式传入即重置为 null。
  AppSettings copyWith({
    bool? frostedGlass,
    double? fontScale,
    bool? homeSwipe,
    bool? crossfade,
    TrackTransitionMode? trackTransition,
    bool? autoPlayOnStartup,
    bool? autoSourceSwitchEnabled,
    bool? skipOnPlaybackFailure,
    bool? togetherChatNotifications,
    bool? togetherApprovalNotifications,
    String? notificationSettingsError,
    bool? savingNotificationSettings,
    String? playbackSettingsError,
    bool? savingPlaybackSettings,
    String? defaultPlatform,
    String? cacheLimitLabel,
    bool? autoCache,
    String? cacheSettingsError,
    bool? savingCacheSettings,
  }) => AppSettings(
    frostedGlass: frostedGlass ?? this.frostedGlass,
    fontScale: fontScale ?? this.fontScale,
    homeSwipe: homeSwipe ?? this.homeSwipe,
    crossfade: crossfade ?? this.crossfade,
    trackTransition: trackTransition ?? this.trackTransition,
    autoPlayOnStartup: autoPlayOnStartup ?? this.autoPlayOnStartup,
    autoSourceSwitchEnabled:
        autoSourceSwitchEnabled ?? this.autoSourceSwitchEnabled,
    skipOnPlaybackFailure: skipOnPlaybackFailure ?? this.skipOnPlaybackFailure,
    togetherChatNotifications:
        togetherChatNotifications ?? this.togetherChatNotifications,
    togetherApprovalNotifications:
        togetherApprovalNotifications ?? this.togetherApprovalNotifications,
    notificationSettingsError: notificationSettingsError,
    savingNotificationSettings:
        savingNotificationSettings ?? this.savingNotificationSettings,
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

/// 应用设置状态:内存偏好直接更新,需跨会话保留的分组异步写入本地存储。
class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final store = ref.read(libraryPersistenceProvider);
    final playback = store.read('playback-settings');
    final notifications = store.read('notification-settings');
    final nav = store.read('nav-settings');
    final sourceSettings = store.read('source-settings');
    final rawFontScale = (nav?['fontScale'] as num?)?.toDouble() ?? 1.0;
    final savedPlatform = sourceSettings?['defaultPlatform'] as String?;
    return AppSettings(
      fontScale: rawFontScale.clamp(0.85, 1.2),
      homeSwipe: nav?['homeSwipe'] != false,
      defaultPlatform:
          savedPlatform != null && savedPlatform.isNotEmpty ? savedPlatform : 'agg',
      crossfade: playback?['crossfade'] != false,
      trackTransition: TrackTransitionMode.values.firstWhere(
        (mode) => mode.name == playback?['trackTransition'],
        orElse: () => TrackTransitionMode.shortFade,
      ),
      autoPlayOnStartup: playback?['autoPlayOnStartup'] == true,
      autoSourceSwitchEnabled: playback?['autoSourceSwitchEnabled'] != false,
      skipOnPlaybackFailure: playback?['skipOnPlaybackFailure'] != false,
      togetherChatNotifications:
          notifications?['togetherChat'] as bool? ?? false,
      togetherApprovalNotifications:
          notifications?['togetherApproval'] as bool? ?? true,
      frostedGlass: store.read('theme-effects')?['frosted'] != false,
      autoCache:
          store.read('audio-cache-settings')?['enabled'] as bool? ?? true,
    );
  }

  /// 开关磨玻璃效果并持久化到主题效果设置。
  void setFrostedGlass(bool v) {
    state = state.copyWith(frostedGlass: v);
    unawaited(
      ref
          .read(libraryPersistenceProvider)
          .write('theme-effects', {'frosted': v})
          .catchError((Object _) {}),
    );
  }

  /// 设置全局字号缩放(0.85 ~ 1.2)并持久化本机偏好。
  void setFontScale(double v) {
    final next = v.clamp(0.85, 1.2);
    state = state.copyWith(fontScale: next);
    _persistNavSettings();
  }

  /// 开关首页左右滑动切 Tab 并持久化本机偏好。
  void setHomeSwipe(bool v) {
    state = state.copyWith(homeSwipe: v);
    _persistNavSettings();
  }

  void _persistNavSettings() {
    unawaited(
      ref
          .read(libraryPersistenceProvider)
          .write('nav-settings', {
            'fontScale': state.fontScale,
            'homeSwipe': state.homeSwipe,
          })
          .catchError((Object _) {}),
    );
  }

  /// 开关切歌淡入淡出并保存本机偏好。
  Future<void> setCrossfade(bool v) => _savePlaybackSettings(crossfade: v);

  Future<void> setTrackTransition(TrackTransitionMode mode) =>
      _savePlaybackSettings(trackTransition: mode);

  Future<void> setAutoPlayOnStartup(bool v) =>
      _savePlaybackSettings(autoPlayOnStartup: v);

  /// 开关自动换源,异步持久化后方可确认生效。
  Future<void> setAutoSourceSwitchEnabled(bool v) =>
      _savePlaybackSettings(autoSourceSwitchEnabled: v);

  /// 开关播放失败自动跳下一首,异步持久化。
  Future<void> setSkipOnPlaybackFailure(bool v) =>
      _savePlaybackSettings(skipOnPlaybackFailure: v);

  /// 开关一起听聊天消息提醒,异步持久化。
  Future<void> setTogetherChatNotifications(bool v) =>
      _saveNotificationSettings(togetherChatNotifications: v);

  /// 开关一起听点歌审批提醒,异步持久化。
  Future<void> setTogetherApprovalNotifications(bool v) =>
      _saveNotificationSettings(togetherApprovalNotifications: v);

  /// 保存播放设置分组:防重入,写入确认后才落状态,失败时提示错误。
  Future<void> _savePlaybackSettings({
    bool? crossfade,
    TrackTransitionMode? trackTransition,
    bool? autoPlayOnStartup,
    bool? autoSourceSwitchEnabled,
    bool? skipOnPlaybackFailure,
  }) async {
    if (state.savingPlaybackSettings) return;
    final next = state.copyWith(
      crossfade: crossfade,
      trackTransition: trackTransition,
      autoPlayOnStartup: autoPlayOnStartup,
      autoSourceSwitchEnabled: autoSourceSwitchEnabled,
      skipOnPlaybackFailure: skipOnPlaybackFailure,
    );
    state = state.copyWith(savingPlaybackSettings: true);
    try {
      await ref.read(libraryPersistenceProvider).writeConfirmed(
        'playback-settings',
        {
          'crossfade': next.crossfade,
          if (next.trackTransition != TrackTransitionMode.shortFade)
            'trackTransition': next.trackTransition.name,
          'autoPlayOnStartup': next.autoPlayOnStartup,
          'autoSourceSwitchEnabled': next.autoSourceSwitchEnabled,
          'skipOnPlaybackFailure': next.skipOnPlaybackFailure,
        },
      );
      if (ref.mounted) {
        state = state.copyWith(
          crossfade: next.crossfade,
          trackTransition: next.trackTransition,
          autoPlayOnStartup: next.autoPlayOnStartup,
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

  /// 保存一起听通知设置:开关从关到开时先补申请系统通知权限,
  /// 再持久化;防重入,失败时提示错误。
  Future<void> _saveNotificationSettings({
    bool? togetherChatNotifications,
    bool? togetherApprovalNotifications,
  }) async {
    if (state.savingNotificationSettings) return;
    final next = state.copyWith(
      togetherChatNotifications: togetherChatNotifications,
      togetherApprovalNotifications: togetherApprovalNotifications,
    );
    state = state.copyWith(
      savingNotificationSettings: true,
      notificationSettingsError: null,
    );
    try {
      final needsNotificationPermission =
          (next.togetherChatNotifications &&
              !state.togetherChatNotifications) ||
          (next.togetherApprovalNotifications &&
              !state.togetherApprovalNotifications);
      if (needsNotificationPermission) {
        await const SystemRepository().ensureNotificationPermission();
      }
      await ref.read(libraryPersistenceProvider).writeConfirmed(
        'notification-settings',
        {
          'togetherChat': next.togetherChatNotifications,
          'togetherApproval': next.togetherApprovalNotifications,
        },
      );
      if (ref.mounted) {
        state = state.copyWith(
          togetherChatNotifications: next.togetherChatNotifications,
          togetherApprovalNotifications: next.togetherApprovalNotifications,
          savingNotificationSettings: false,
        );
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          savingNotificationSettings: false,
          notificationSettingsError: '通知设置保存失败，请重试',
        );
      }
    }
  }

  /// 设置默认搜索平台('agg' 为聚合)并持久化本机偏好。
  void setDefaultPlatform(String v) {
    state = state.copyWith(defaultPlatform: v);
    unawaited(
      ref
          .read(libraryPersistenceProvider)
          .write('source-settings', {'defaultPlatform': v})
          .catchError((Object _) {}),
    );
  }

  /// 设置缓存上限展示文案;仅会话内记录偏好。
  void setCacheLimitLabel(String v) =>
      state = state.copyWith(cacheLimitLabel: v);

  /// 开关自动缓存播放歌曲,异步持久化,保存期间防重入。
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

/// 应用设置的全局 provider。
final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
