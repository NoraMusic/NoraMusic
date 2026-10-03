import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';
import 'package:noramusic/infrastructure/audio/audio_route_gateway.dart';

final audioEffectGatewayProvider = Provider<AudioEffectGateway>(
  (ref) => AndroidAudioEffectGateway(),
);

final audioRouteGatewayProvider = Provider<AudioRouteGateway>(
  (ref) => AndroidAudioRouteGateway(),
);

final audioRouteProvider = StreamProvider<AudioRouteSnapshot>((ref) {
  final gateway = ref.watch(audioRouteGatewayProvider);
  return gateway.routes;
});

// The application overrides this with the existing player's session stream.
final audioEffectSessionProvider = StreamProvider<int?>(
  (ref) => const Stream.empty(),
);

// Media identity is independent of the Android session, which may be reused.
final audioEffectTrackProvider = StreamProvider<String?>(
  (ref) => const Stream.empty(),
);

class AudioEffectsState {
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

final audioEffectsProvider =
    NotifierProvider<AudioEffectsController, AudioEffectsState>(
      AudioEffectsController.new,
    );

class _ResolvedProfile {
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

class AudioEffectsController extends Notifier<AudioEffectsState> {
  static const storageKey = 'audio-effects';
  Timer? _debounce;
  int _revision = 0;
  bool _disposed = false;
  Future<void> _applications = Future.value();
  AudioEffectSettings? _temporary;
  late AudioEffectPreferences _preferences;
  AudioRouteSnapshot? _route;
  bool _legacyRecovery = false;
  bool _writeLegacyOnce = false;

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
        _emit(sessionId: nextSession, pending: true, preserveErrors: true);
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
      if (session != null) _schedule(persist: false);
      return AudioEffectsState(
        settings: resolved.settings,
        preferences: _preferences,
        route: _route,
        activeProfile: resolved.id,
        profileSource: resolved.source,
        needsBinding: resolved.needsBinding,
        sessionId: session,
        pending: session != null,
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

  void setQuality(AudioQuality value) {
    final custom = _preferences.customSettings.copyWith(quality: value);
    _commit(_preferences.copyWith(customSettings: custom));
  }

  void setAutoRoute(bool value) {
    _commit(_preferences.copyWith(autoRoute: value));
  }

  void setFallbackProfile(AudioProfileId profile) {
    _commit(_preferences.copyWith(fallbackProfile: profile));
  }

  void setProfile(AudioProfileId profile) {
    _commit(_preferences.copyWith(autoRoute: false, manualProfile: profile));
  }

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

  void setBalance(double value) {
    _commitEditedCurrentProfile(
      state.settings.copyWith(balance: value.clamp(-1, 1)),
    );
  }

  void reset() {
    _writeLegacyOnce = _legacyRecovery;
    _legacyRecovery = false;
    _commit(AudioEffectPreferences(), allowRecovery: true);
  }

  void setTemporary(AudioEffectSettings settings) {
    if (state.sessionId == null) return;
    _temporary = settings;
    _emit(pending: true, preserveErrors: true);
    _schedule(persist: false);
  }

  void resetTemporary() => setTemporary(AudioEffectSettings());

  void retry() => _schedule();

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

  void _commit(
    AudioEffectPreferences preferences, {
    bool allowRecovery = false,
  }) {
    if (state.loadError && !allowRecovery) return;
    _preferences = preferences;
    _emitResolved(pending: true, clearLoadError: allowRecovery);
    _schedule();
  }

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

  void _emit({
    AudioEffectSettings? settings,
    AudioEffectPreferences? preferences,
    AudioRouteSnapshot? route,
    AudioProfileId? activeProfile,
    String? profileSource,
    bool? needsBinding,
    bool? loadError,
    int? sessionId,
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
      sessionId: sessionId ?? current.sessionId,
      pending: pending ?? current.pending,
      loadError: loadError ?? current.loadError,
      saveError: preserveErrors ? current.saveError : null,
      applyError: preserveErrors ? current.applyError : null,
      temporarySettings: _temporary,
    );
  }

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

  AudioProfileId? _defaultProfile(AudioOutputKind? kind) => switch (kind) {
    AudioOutputKind.builtinSpeaker => AudioProfileId.phoneSpeaker,
    AudioOutputKind.bluetooth => AudioProfileId.bluetoothHeadphone,
    AudioOutputKind.car => AudioProfileId.sagitarCar,
    AudioOutputKind.wiredHeadphone => AudioProfileId.bluetoothHeadphone,
    AudioOutputKind.usb => AudioProfileId.flat,
    AudioOutputKind.remote => AudioProfileId.flat,
    AudioOutputKind.unknown || null => null,
  };

  void _schedule({bool persist = true}) {
    final revision = ++_revision;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), () {
      unawaited(_flush(revision, persist: persist));
    });
  }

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
