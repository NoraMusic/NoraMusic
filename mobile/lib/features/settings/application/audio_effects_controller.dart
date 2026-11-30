import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';
import 'package:noramusic/infrastructure/audio/audio_route_gateway.dart';

/// 音效网关 provider：将均衡器与 DSP 参数下发到系统音频会话。
final audioEffectGatewayProvider = Provider<AudioEffectGateway>(
  (ref) => NativeAudioEffectGateway(),
);

/// 音频路由网关 provider：监听输出设备（扬声器/蓝牙/车机等）变化。
final audioRouteGatewayProvider = Provider<AudioRouteGateway>(
  (ref) => NativeAudioRouteGateway(),
);

/// 当前音频输出路由快照流；设置页据此展示设备并绑定音效方案。
final audioRouteProvider = StreamProvider<AudioRouteSnapshot>((ref) {
  final gateway = ref.watch(audioRouteGatewayProvider);
  return gateway.routes;
});

// 应用层会用现有播放器的会话流覆盖这里的默认空流。
final audioEffectSessionProvider = StreamProvider<int?>(
  (ref) => const Stream.empty(),
);

// 媒体标识独立于安卓会话：会话可能被复用，需要单独的曲目身份来判断
// 临时音效应在换曲时失效。
final audioEffectTrackProvider = StreamProvider<String?>(
  (ref) => const Stream.empty(),
);

/// 音效设置页的完整视图状态：偏好、当前生效方案、路由、能力与错误信息。
class AudioEffectsState {
  /// 以必填的偏好设置与各可选展示字段构造状态。
  AudioEffectsState({
    required this.settings,
    required this.preferences,
    this.route,
    this.activeProfile = AudioProfileId.flat,
    this.profileSource = '平直',
    this.needsBinding = false,
    this.capabilities = const AudioEffectCapabilities(),
    this.sessionId,
    this.pending = false,
    this.loadError = false,
    this.saveError,
    this.applyError,
    this.temporarySettings,
  });

  final AudioEffectSettings settings;
  final AudioEffectPreferences preferences;
  final AudioRouteSnapshot? route;
  final AudioProfileId activeProfile;
  final String profileSource;
  final bool needsBinding;
  final AudioEffectCapabilities capabilities;
  final int? sessionId;
  final bool pending;
  final bool loadError;
  final String? saveError;
  final String? applyError;
  final AudioEffectSettings? temporarySettings;
}

/// 音效设置 Notifier 的全局 provider。
final audioEffectsProvider =
    NotifierProvider<AudioEffectsController, AudioEffectsState>(
      AudioEffectsController.new,
    );

/// 按路由解析后的音效方案结果：命中的方案 id、生效参数、来源说明与
/// 是否需要用户手动绑定。
class _ResolvedProfile {
  /// 构造一次路由解析的结果。
  const _ResolvedProfile({
    required this.id,
    required this.settings,
    required this.source,
    required this.needsBinding,
  });

  final AudioProfileId id;
  final AudioEffectSettings settings;
  final String source;
  final bool needsBinding;
}

/// 音效控制器：管理均衡器/DSP 偏好的读取、解析、持久化与实时应用。
///
/// 采用"防抖 + 修订号"模型：用户连续调整只触发一次落盘与一次网关应用；
/// 修订号失配（更新的编辑或已销毁）时旧任务的结果被丢弃。
class AudioEffectsController extends Notifier<AudioEffectsState> {
  /// 音效偏好在库持久化中的存储键。
  static const storageKey = 'audio-effects';
  /// 防抖计时器，合并高频编辑后的落盘/应用。
  Timer? _debounce;
  bool _savePending = false;
  /// 编辑修订号：用于识别并丢弃过期的异步落盘/应用结果。
  int _revision = 0;
  /// 控制器是否已销毁，销毁后禁止再写状态。
  bool _disposed = false;
  /// 网关应用操作的串行队列尾，保证同一会话按顺序下发音效。
  Future<void> _applications = Future.value();
  /// 仅对当前曲目生效的临时音效（不持久化）。
  AudioEffectSettings? _temporary;
  late AudioEffectPreferences _preferences;
  AudioRouteSnapshot? _route;
  /// 持久化数据损坏、已回退为默认值的标记；此时界面提示加载错误。
  bool _legacyRecovery = false;
  /// 恢复一次性写回旧版（仅自定义参数）格式的标记，避免损坏数据反复放大。
  bool _writeLegacyOnce = false;

  /// 从持久化恢复偏好并订阅会话/曲目/路由流；
  /// 解析失败时进入 _legacyRecovery 兜底状态，等待用户重设。
  @override
  AudioEffectsState build() {
    final store = ref.watch(libraryPersistenceProvider);
    ref.onDispose(() {
      _disposed = true;
      _debounce?.cancel();
      ++_revision;
    });

    final session = ref.read(audioEffectSessionProvider).asData?.value;
    _route = ref.read(audioRouteProvider).asData?.value;
    try {
      final json = store.read(storageKey);
      _preferences = json == null
          ? AudioEffectPreferences()
          : AudioEffectPreferences.fromJson(json);
      final resolved = _resolve(_preferences, _route);
      ref.listen(audioEffectSessionProvider, (_, next) {
        final nextSession = next.asData?.value;
        if (nextSession == state.sessionId) return;
        _emit(
          sessionId: nextSession,
          clearSession: nextSession == null,
          pending: true,
          preserveErrors: true,
        );
        _schedule(persist: false);
      });
      ref.listen(audioEffectTrackProvider, (previous, next) {
        if (previous?.asData?.value == next.asData?.value ||
            _temporary == null) {
          return;
        }
        _temporary = null;
        _emit(pending: true, preserveErrors: true);
        _schedule(persist: false);
      });
      ref.listen(audioRouteProvider, (_, next) {
        final route = next.asData?.value;
        if (route == null || route.key == _route?.key) return;
        _route = route;
        _emitResolved(pending: true);
        _schedule(persist: false);
      });
      if (session != null || isIOS) _schedule(persist: false);
      return AudioEffectsState(
        settings: resolved.settings,
        preferences: _preferences,
        route: _route,
        activeProfile: resolved.id,
        profileSource: resolved.source,
        needsBinding: resolved.needsBinding,
        sessionId: session,
        pending: session != null || isIOS,
      );
    } catch (_) {
      _preferences = AudioEffectPreferences();
      _legacyRecovery = true;
      return AudioEffectsState(
        settings: AudioEffectSettings(),
        preferences: _preferences,
        route: _route,
        loadError: true,
      );
    }
  }

  /// 设置音质档位（写入自定义方案参数，随偏好持久化）。
  void setQuality(AudioQuality value) {
    final custom = _preferences.customSettings.copyWith(quality: value);
    _commit(_preferences.copyWith(customSettings: custom));
  }

  /// 开启/关闭按输出路由自动选择音效方案。
  void setAutoRoute(bool value) {
    _commit(_preferences.copyWith(autoRoute: value));
  }

  /// 设置自动路由未命中绑定时的兜底音效方案。
  void setFallbackProfile(AudioProfileId profile) {
    _commit(_preferences.copyWith(fallbackProfile: profile));
  }

  /// 手动锁定某个音效方案，同时关闭自动路由。
  void setProfile(AudioProfileId profile) {
    _commit(_preferences.copyWith(autoRoute: false, manualProfile: profile));
  }

  /// 把当前输出设备绑定到指定方案并保持自动路由；
  /// 无路由或远程设备时退化为手动锁定。
  void bindCurrentRoute(AudioProfileId profile) {
    final route = _route;
    if (route == null || route.isRemote) {
      setProfile(profile);
      return;
    }
    final bindings = Map<String, AudioProfileId>.of(_preferences.bindings)
      ..[route.key] = profile;
    _commit(_preferences.copyWith(autoRoute: true, bindings: bindings));
  }

  /// 按预设名称切换均衡器：命中内置方案则直接锁定该方案；
  /// 命中频段预设（或"自定义"）则切到自定义方案并带上对应频段。
  void setPreset(String preset) {
    final profile = AudioProfileId.values.cast<AudioProfileId?>().firstWhere(
      (value) => value?.label == preset,
      orElse: () => null,
    );
    if (profile != null && profile != AudioProfileId.custom) {
      setProfile(profile);
      return;
    }
    final bands = preset == '自定义'
        ? _preferences.customSettings.customBands
        : equalizerPresets[preset];
    if (bands == null) return;
    final custom = _preferences.customSettings.copyWith(
      preset: preset == '自定义' ? '自定义' : preset,
      bands: bands,
    );
    _commit(
      _preferences.copyWith(
        autoRoute: false,
        manualProfile: AudioProfileId.custom,
        customSettings: custom,
      ),
    );
  }

  /// 调整单个均衡器频段（限 ±12 dB）；编辑后当前方案即视为自定义。
  void setBand(int index, int value) {
    final bands = List<int>.of(state.settings.bands);
    bands[index] = value.clamp(-12, 12);
    final custom = state.settings.copyWith(
      preset: '自定义',
      bands: bands,
      customBands: bands,
    );
    _commitEditedCurrentProfile(custom);
  }

  /// 开关某项 DSP 效果；[index] 依次为低音增强、混响、声道平衡、压缩。
  void setDsp(int index, bool value) {
    final s = state.settings;
    final edited = switch (index) {
      0 => s.copyWith(bass: value),
      1 => s.copyWith(reverb: value),
      2 => s.copyWith(balanceEnabled: value),
      3 => s.copyWith(compressor: value),
      _ => throw ArgumentError.value(index),
    };
    _commitEditedCurrentProfile(edited);
  }

  /// 设置左右声道平衡（限 -1 到 1）。
  void setBalance(double value) {
    _commitEditedCurrentProfile(
      state.settings.copyWith(balance: value.clamp(-1, 1)),
    );
  }

  /// 恢复全部音效偏好为默认值；处于损坏恢复态时清除恢复标记并
  /// 允许覆盖写入一次旧格式数据。
  void reset() {
    _writeLegacyOnce = _legacyRecovery;
    _legacyRecovery = false;
    _commit(AudioEffectPreferences(), allowRecovery: true);
  }

  /// 设置仅对当前曲目生效的临时音效；无播放会话时忽略。
  /// 临时音效不落盘，切歌时由曲目监听自动清除。
  void setTemporary(AudioEffectSettings settings) {
    if (state.sessionId == null) return;
    _temporary = settings;
    _emit(pending: true, preserveErrors: true);
    _schedule(persist: false);
  }

  /// 清除临时音效，回到方案本身定义的参数。
  void resetTemporary() => setTemporary(AudioEffectSettings());

  /// 手动重试：重新触发一次落盘与网关应用（用于应用失败后的重试按钮）。
  void retry() => _schedule();

  /// 记录用户对当前生效方案的编辑：统一改名为"自定义"；
  /// 自动路由下把当前设备改绑到自定义，否则锁定为手动自定义方案。
  void _commitEditedCurrentProfile(AudioEffectSettings settings) {
    final normalized = settings.copyWith(preset: '自定义');
    final route = _route;
    if (_preferences.autoRoute && route != null && !route.isRemote) {
      final bindings = Map<String, AudioProfileId>.of(_preferences.bindings)
        ..[route.key] = AudioProfileId.custom;
      _commit(
        _preferences.copyWith(bindings: bindings, customSettings: normalized),
      );
    } else {
      _commit(
        _preferences.copyWith(
          autoRoute: false,
          manualProfile: AudioProfileId.custom,
          customSettings: normalized,
        ),
      );
    }
  }

  /// 提交新的偏好：加载错误态下默认拒绝写入以免覆盖可疑数据，
  /// 只有 [allowRecovery]（如重置）才放行并清除错误标记。
  void _commit(
    AudioEffectPreferences preferences, {
    bool allowRecovery = false,
  }) {
    if (state.loadError && !allowRecovery) return;
    _preferences = preferences;
    _emitResolved(pending: true, clearLoadError: allowRecovery);
    _schedule();
  }

  /// 依据当前偏好与路由重新解析方案，并刷新界面状态。
  void _emitResolved({required bool pending, bool clearLoadError = false}) {
    final resolved = _resolve(_preferences, _route);
    _emit(
      settings: resolved.settings,
      preferences: _preferences,
      route: _route,
      activeProfile: resolved.id,
      profileSource: resolved.source,
      needsBinding: resolved.needsBinding,
      pending: pending,
      loadError: clearLoadError ? false : null,
      preserveErrors: true,
    );
  }

  /// 以"仅覆盖显式传入字段"的方式重建状态；
  /// [preserveErrors] 控制是否保留既有保存/应用错误（换会话等中间态要保留）。
  void _emit({
    AudioEffectSettings? settings,
    AudioEffectPreferences? preferences,
    AudioRouteSnapshot? route,
    AudioProfileId? activeProfile,
    String? profileSource,
    bool? needsBinding,
    bool? loadError,
    int? sessionId,
    bool clearSession = false,
    bool? pending,
    bool preserveErrors = false,
  }) {
    final current = state;
    state = AudioEffectsState(
      settings: settings ?? current.settings,
      preferences: preferences ?? current.preferences,
      route: route ?? current.route,
      activeProfile: activeProfile ?? current.activeProfile,
      profileSource: profileSource ?? current.profileSource,
      needsBinding: needsBinding ?? current.needsBinding,
      capabilities: current.capabilities,
      sessionId: clearSession ? null : (sessionId ?? current.sessionId),
      pending: pending ?? current.pending,
      loadError: loadError ?? current.loadError,
      saveError: preserveErrors ? current.saveError : null,
      applyError: preserveErrors ? current.applyError : null,
      temporarySettings: _temporary,
    );
  }

  /// 解析当前应生效的方案：远程设备交由远端处理（固定平直）；
  /// 手动模式取锁定方案；自动模式按 设备绑定 > 路由类型默认 > 兜底 依次命中，
  /// 未知蓝牙设备未绑定时提示用户绑定。
  _ResolvedProfile _resolve(
    AudioEffectPreferences preferences,
    AudioRouteSnapshot? route,
  ) {
    if (route?.isRemote == true) {
      return _ResolvedProfile(
        id: AudioProfileId.flat,
        settings: preferences.resolve(AudioProfileId.flat),
        source: '远程设备处理',
        needsBinding: false,
      );
    }
    if (!preferences.autoRoute) {
      return _ResolvedProfile(
        id: preferences.manualProfile,
        settings: preferences.resolve(preferences.manualProfile),
        source: '手动选择',
        needsBinding: false,
      );
    }
    final bound = route == null ? null : preferences.bindings[route.key];
    final profile =
        bound ?? _defaultProfile(route?.kind) ?? preferences.fallbackProfile;
    return _ResolvedProfile(
      id: profile,
      settings: preferences.resolve(profile),
      source: bound == null ? '自动应用' : '设备绑定',
      needsBinding: route?.isUnknownBluetooth == true && bound == null,
    );
  }

  /// 按输出类型给出自动路由的默认方案；未知类型返回 null 交给兜底方案。
  AudioProfileId? _defaultProfile(AudioOutputKind? kind) => switch (kind) {
    AudioOutputKind.builtinSpeaker => AudioProfileId.phoneSpeaker,
    AudioOutputKind.bluetooth => AudioProfileId.bluetoothHeadphone,
    AudioOutputKind.car => AudioProfileId.sagitarCar,
    AudioOutputKind.wiredHeadphone => AudioProfileId.bluetoothHeadphone,
    AudioOutputKind.usb => AudioProfileId.flat,
    AudioOutputKind.remote => AudioProfileId.flat,
    AudioOutputKind.unknown || null => null,
  };

  /// 递增修订号并重启 120ms 防抖计时，合并连续拖动后的落盘与应用。
  void _schedule({bool persist = true}) {
    final revision = ++_revision;
    if (persist) _savePending = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), () {
      unawaited(_flush(revision, persist: _savePending));
    });
  }

  /// 防抖到期后的实际执行：先持久化偏好（可选），再串行下发音效到网关。
  /// 全程用修订号校验，任何更新的编辑或销毁都会让本次结果作废；
  /// 保存与应用分别记录错误，互不阻塞，界面可针对性提示。
  Future<void> _flush(int revision, {required bool persist}) async {
    if (_disposed || revision != _revision || state.loadError) return;
    final settings = state.settings;
    final temporary = _temporary;
    final effective = temporary ?? settings;
    final session = state.sessionId;
    final store = ref.read(libraryPersistenceProvider);
    final gateway = ref.read(audioEffectGatewayProvider);
    String? saveError;
    String? applyError;
    var capabilities = state.capabilities;
    try {
      if (persist) {
        final value = _writeLegacyOnce
            ? _preferences.customSettings.toJson()
            : _preferences.toJson();
        await store.write(storageKey, value);
        _writeLegacyOnce = false;
        if (revision == _revision) _savePending = false;
      }
    } catch (_) {
      saveError = '音效设置保存失败，退出应用可能丢失修改';
    }
    if (_disposed || revision != _revision) return;
    final operation = _applications.then((_) async {
      if (_disposed || revision != _revision) return;
      try {
        capabilities = await gateway
            .apply(session, effective)
            .timeout(const Duration(seconds: 3));
      } catch (_) {
        applyError = '音效应用失败，当前输出未确认';
        capabilities = const AudioEffectCapabilities();
      }
    });
    _applications = operation.catchError((Object _) {});
    await operation;
    if (_disposed || revision != _revision) return;
    state = AudioEffectsState(
      settings: state.settings,
      preferences: _preferences,
      route: _route,
      activeProfile: state.activeProfile,
      profileSource: state.profileSource,
      needsBinding: state.needsBinding,
      capabilities: capabilities,
      sessionId: session,
      saveError: saveError,
      applyError: applyError,
      temporarySettings: _temporary,
    );
  }
}
