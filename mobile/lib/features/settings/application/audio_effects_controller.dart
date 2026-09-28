import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';

final audioEffectGatewayProvider = Provider<AudioEffectGateway>(
  (ref) => AndroidAudioEffectGateway(),
);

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
    this.capabilities = const AudioEffectCapabilities(),
    this.sessionId,
    this.pending = false,
    this.loadError = false,
    this.saveError,
    this.applyError,
    this.temporarySettings,
  });
  final AudioEffectSettings settings;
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

class AudioEffectsController extends Notifier<AudioEffectsState> {
  static const storageKey = 'audio-effects';
  Timer? _debounce;
  int _revision = 0;
  bool _disposed = false;
  Future<void> _applications = Future.value();
  AudioEffectSettings? _temporary;

  @override
  AudioEffectsState build() {
    final store = ref.watch(libraryPersistenceProvider);
    ref.onDispose(() {
      _disposed = true;
      _debounce?.cancel();
      ++_revision;
    });
    ref.listen(audioEffectSessionProvider, (_, next) {
      final session = next.asData?.value;
      if (session == state.sessionId) return;
      state = AudioEffectsState(
        settings: state.settings,
        sessionId: session,
        loadError: state.loadError,
        saveError: state.saveError,
        pending: true,
        temporarySettings: _temporary,
      );
      _schedule();
    });
    ref.listen(audioEffectTrackProvider, (previous, next) {
      if (previous?.asData?.value == next.asData?.value || _temporary == null) {
        return;
      }
      _temporary = null;
      _change(state.settings, persist: false);
    });
    final session = ref.read(audioEffectSessionProvider).asData?.value;
    if (session != null) _schedule();
    try {
      final json = store.read(storageKey);
      return AudioEffectsState(
        settings: json == null
            ? AudioEffectSettings()
            : AudioEffectSettings.fromJson(json),
        sessionId: session,
        pending: session != null,
      );
    } catch (_) {
      return AudioEffectsState(
        settings: AudioEffectSettings(),
        loadError: true,
      );
    }
  }

  void setQuality(AudioQuality value) =>
      _change(state.settings.copyWith(quality: value));

  void setPreset(String preset) {
    final bands = preset == '自定义'
        ? state.settings.customBands
        : equalizerPresets[preset]!;
    _change(state.settings.copyWith(preset: preset, bands: bands));
  }

  void setBand(int index, int value) {
    final bands = List<int>.of(state.settings.bands);
    bands[index] = value.clamp(-12, 12);
    _change(
      state.settings.copyWith(preset: '自定义', bands: bands, customBands: bands),
    );
  }

  void setDsp(int index, bool value) {
    final s = state.settings;
    _change(switch (index) {
      0 => s.copyWith(bass: value),
      1 => s.copyWith(reverb: value),
      2 => s.copyWith(balanceEnabled: value),
      3 => s.copyWith(compressor: value),
      _ => throw ArgumentError.value(index),
    });
  }

  void setBalance(double value) =>
      _change(state.settings.copyWith(balance: value.clamp(-1, 1)));

  void reset() => _change(AudioEffectSettings(), allowRecovery: true);

  void setTemporary(AudioEffectSettings settings) {
    if (state.sessionId == null) return;
    _temporary = settings;
    _change(state.settings, persist: false);
  }

  void resetTemporary() => setTemporary(AudioEffectSettings());

  void _change(
    AudioEffectSettings settings, {
    bool allowRecovery = false,
    bool persist = true,
  }) {
    if (state.loadError && !allowRecovery) return;
    state = AudioEffectsState(
      settings: settings,
      capabilities: state.capabilities,
      sessionId: state.sessionId,
      pending: true,
      saveError: state.saveError,
      applyError: state.applyError,
      temporarySettings: _temporary,
    );
    _schedule(persist: persist);
  }

  void retry() => _schedule();

  void _schedule({bool persist = true}) {
    final revision = ++_revision;
    _debounce?.cancel();
    // Session changes must also flush edits that were waiting in the debounce.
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
      if (persist) await store.write(storageKey, settings.toJson());
    } catch (_) {
      saveError = '音效设置保存失败，退出应用可能丢失修改';
    }
    if (_disposed || revision != _revision) return;
    // Serialize snapshots; the native deadline also rejects expired queued work.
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
      settings: settings,
      capabilities: capabilities,
      sessionId: session,
      saveError: saveError,
      applyError: applyError,
      temporarySettings: temporary,
    );
  }
}
