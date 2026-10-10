import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/features/agent/application/agent_responses_client.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

final class AgentSettingsState {
  const AgentSettingsState({
    required this.settings,
    this.apiKeyConfigured = false,
    this.asrApiKeyConfigured = false,
    this.ttsApiKeyConfigured = false,
    this.loadingApiKey = true,
    this.loadingAsrApiKey = true,
    this.loadingTtsApiKey = true,
    this.saving = false,
    this.testing = false,
    this.message,
    this.connectionOk = false,
  });

  final AgentSettings settings;
  final bool apiKeyConfigured;
  final bool asrApiKeyConfigured;
  final bool ttsApiKeyConfigured;
  final bool loadingApiKey;
  final bool loadingAsrApiKey;
  final bool loadingTtsApiKey;
  final bool saving;
  final bool testing;
  final String? message;
  final bool connectionOk;

  bool get ready => settings.isConfigured;

  AgentSettingsState copyWith({
    AgentSettings? settings,
    bool? apiKeyConfigured,
    bool? asrApiKeyConfigured,
    bool? ttsApiKeyConfigured,
    bool? loadingApiKey,
    bool? loadingAsrApiKey,
    bool? loadingTtsApiKey,
    bool? saving,
    bool? testing,
    String? message,
    bool clearMessage = false,
    bool? connectionOk,
  }) => AgentSettingsState(
    settings: settings ?? this.settings,
    apiKeyConfigured: apiKeyConfigured ?? this.apiKeyConfigured,
    asrApiKeyConfigured: asrApiKeyConfigured ?? this.asrApiKeyConfigured,
    ttsApiKeyConfigured: ttsApiKeyConfigured ?? this.ttsApiKeyConfigured,
    loadingApiKey: loadingApiKey ?? this.loadingApiKey,
    loadingAsrApiKey: loadingAsrApiKey ?? this.loadingAsrApiKey,
    loadingTtsApiKey: loadingTtsApiKey ?? this.loadingTtsApiKey,
    saving: saving ?? this.saving,
    testing: testing ?? this.testing,
    message: clearMessage ? null : (message ?? this.message),
    connectionOk: connectionOk ?? this.connectionOk,
  );
}

final class AgentSettingsNotifier extends Notifier<AgentSettingsState> {
  static const _documentKey = 'agent-settings';
  static const _apiKeyKey = 'noramusic.agent.apiKey';
  static const _legacySpeechApiKeyKey = 'noramusic.agent.speechApiKey';
  static const _asrApiKeyKey = 'noramusic.agent.asrApiKey';
  static const _ttsApiKeyKey = 'noramusic.agent.ttsApiKey';

  @override
  AgentSettingsState build() {
    final settings = AgentSettings.fromJson(
      ref.read(libraryPersistenceProvider).read(_documentKey),
    );
    unawaited(_restoreApiKeys());
    return AgentSettingsState(settings: settings);
  }

  Future<void> _restoreApiKeys() async {
    try {
      final store = const DeviceSecretStore();
      final keys = await Future.wait([
        store.read(_apiKeyKey),
        store.read(_asrApiKeyKey),
        store.read(_ttsApiKeyKey),
        store.read(_legacySpeechApiKeyKey),
      ]);
      if (ref.mounted) {
        state = state.copyWith(
          apiKeyConfigured: keys[0]?.trim().isNotEmpty == true,
          asrApiKeyConfigured:
              keys[1]?.trim().isNotEmpty == true ||
              keys[3]?.trim().isNotEmpty == true,
          ttsApiKeyConfigured:
              keys[2]?.trim().isNotEmpty == true ||
              keys[3]?.trim().isNotEmpty == true,
          loadingApiKey: false,
          loadingAsrApiKey: false,
          loadingTtsApiKey: false,
        );
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          loadingApiKey: false,
          loadingAsrApiKey: false,
          loadingTtsApiKey: false,
        );
      }
    }
  }

  Future<void> setEnabled(bool enabled) async {
    await _save(state.settings.copyWith(enabled: enabled));
  }

  Future<void> setBaseUrl(String value) async {
    await _save(
      state.settings.copyWith(baseUrl: value.trim()),
      clearMessage: true,
    );
  }

  Future<void> setModel(String value) async {
    await _save(
      state.settings.copyWith(model: value.trim()),
      clearMessage: true,
    );
  }

  Future<void> setAsrBaseUrl(String value) async {
    await _save(
      state.settings.copyWith(asrBaseUrl: value.trim()),
      clearMessage: true,
    );
  }

  Future<void> setAsrProvider(AgentSpeechProvider value) async {
    await _save(
      state.settings.copyWith(asrProvider: value),
      clearMessage: true,
    );
  }

  Future<void> setTtsBaseUrl(String value) async {
    await _save(
      state.settings.copyWith(ttsBaseUrl: value.trim()),
      clearMessage: true,
    );
  }

  Future<void> setTtsProvider(AgentSpeechProvider value) async {
    await _save(
      state.settings.copyWith(ttsProvider: value),
      clearMessage: true,
    );
  }

  Future<void> setAsrModel(String value) async {
    await _save(
      state.settings.copyWith(asrModel: value.trim()),
      clearMessage: true,
    );
  }

  Future<void> setTtsModel(String value) async {
    await _save(
      state.settings.copyWith(ttsModel: value.trim()),
      clearMessage: true,
    );
  }

  Future<void> setTtsVoice(String value) async {
    await _save(
      state.settings.copyWith(ttsVoice: value.trim()),
      clearMessage: true,
    );
  }

  Future<void> setPanelAnchor(double x, double y) async {
    await _save(
      state.settings.copyWith(anchorX: x, anchorY: y),
      clearMessage: true,
      optimistic: true,
    );
  }

  Future<void> saveApiKey(String value) async {
    state = state.copyWith(saving: true, clearMessage: true);
    try {
      await const DeviceSecretStore().write(
        _apiKeyKey,
        value.trim().isEmpty ? null : value.trim(),
      );
      if (ref.mounted) {
        state = state.copyWith(
          saving: false,
          apiKeyConfigured: value.trim().isNotEmpty,
        );
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(saving: false, message: 'API Key 保存失败，请重试');
      }
    }
  }

  Future<String?> readApiKey() => const DeviceSecretStore().read(_apiKeyKey);

  Future<void> saveAsrApiKey(String value) async {
    state = state.copyWith(saving: true, clearMessage: true);
    try {
      await const DeviceSecretStore().write(
        _asrApiKeyKey,
        value.trim().isEmpty ? null : value.trim(),
      );
      if (ref.mounted) {
        state = state.copyWith(
          saving: false,
          asrApiKeyConfigured: value.trim().isNotEmpty,
        );
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(saving: false, message: 'ASR API Key 保存失败，请重试');
      }
    }
  }

  Future<String?> readAsrApiKey() async {
    final store = const DeviceSecretStore();
    return await store.read(_asrApiKeyKey) ??
        await store.read(_legacySpeechApiKeyKey);
  }

  Future<void> saveTtsApiKey(String value) async {
    state = state.copyWith(saving: true, clearMessage: true);
    try {
      await const DeviceSecretStore().write(
        _ttsApiKeyKey,
        value.trim().isEmpty ? null : value.trim(),
      );
      if (ref.mounted) {
        state = state.copyWith(
          saving: false,
          ttsApiKeyConfigured: value.trim().isNotEmpty,
        );
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(saving: false, message: 'TTS API Key 保存失败，请重试');
      }
    }
  }

  Future<String?> readTtsApiKey() async {
    final store = const DeviceSecretStore();
    return await store.read(_ttsApiKeyKey) ??
        await store.read(_legacySpeechApiKeyKey);
  }

  Future<void> testConnection() async {
    if (!state.settings.isConfigured) {
      state = state.copyWith(message: '请先填写 Base URL 和模型名称');
      return;
    }
    state = state.copyWith(
      testing: true,
      clearMessage: true,
      connectionOk: false,
    );
    String? key;
    try {
      key = await readApiKey();
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(testing: false, message: '无法读取本机 Agent 凭据');
      }
      return;
    }
    final client = AgentResponsesClient(
      baseUrl: state.settings.baseUrl,
      model: state.settings.model,
      apiKey: key,
    );
    try {
      await client.testConnection();
      if (ref.mounted) {
        state = state.copyWith(
          testing: false,
          connectionOk: true,
          message: '连接成功，Agent 已准备就绪',
        );
      }
    } on AgentProtocolException catch (error) {
      if (ref.mounted) {
        state = state.copyWith(testing: false, message: error.message);
      }
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(
          testing: false,
          message: 'Agent 客户端处理响应失败（${error.runtimeType}），请重试',
        );
      }
    } finally {
      client.close();
    }
  }

  Future<void> _save(
    AgentSettings next, {
    bool clearMessage = false,
    bool optimistic = false,
  }) async {
    if (state.saving && !optimistic) return;
    if (optimistic) {
      state = state.copyWith(settings: next, clearMessage: clearMessage);
    }
    if (!optimistic) {
      state = state.copyWith(saving: true, clearMessage: clearMessage);
    }
    try {
      await ref
          .read(libraryPersistenceProvider)
          .writeConfirmed(_documentKey, next.toJson());
      if (ref.mounted) {
        state = state.copyWith(settings: next, saving: false);
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(saving: false, message: 'Agent 设置保存失败，请重试');
      }
    }
  }
}

final agentSettingsProvider =
    NotifierProvider<AgentSettingsNotifier, AgentSettingsState>(
      AgentSettingsNotifier.new,
    );
