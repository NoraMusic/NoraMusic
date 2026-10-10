import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/features/agent/application/agent_responses_client.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// AI 助手设置页状态：包含设置本体、各类 API Key 的配置/加载标志以及保存、测试与提示信息。
final class AgentSettingsState {
  /// 以指定设置创建状态，默认各项 API Key 均处于加载中的初始态。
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

  /// 设置是否已配置完整，AI 助手可直接使用。
  bool get ready => settings.isConfigured;

  /// 复制状态并覆盖指定字段；clearMessage 为 true 时清空提示消息。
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

/// AI 助手设置的 Notifier：把设置文档持久化到本地曲库存储，并通过设备安全存储读写大模型/ASR/TTS 的 API Key。
final class AgentSettingsNotifier extends Notifier<AgentSettingsState> {
  static const _documentKey = 'agent-settings';
  static const _apiKeyKey = 'noramusic.agent.apiKey';
  static const _legacySpeechApiKeyKey = 'noramusic.agent.speechApiKey';
  static const _asrApiKeyKey = 'noramusic.agent.asrApiKey';
  static const _ttsApiKeyKey = 'noramusic.agent.ttsApiKey';

  /// 从本地库读取设置构建初始状态，并异步恢复各 API Key 的配置标志。
  @override
  AgentSettingsState build() {
    final settings = AgentSettings.fromJson(
      ref.read(libraryPersistenceProvider).read(_documentKey),
    );
    unawaited(_restoreApiKeys());
    return AgentSettingsState(settings: settings);
  }

  /// 并行读取安全存储中的各 API Key 是否存在（ASR/TTS 兼容旧版语音 Key），完成后刷新配置标志。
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

  /// 保存「启用 AI 助手」开关。
  Future<void> setEnabled(bool enabled) async {
    await _save(state.settings.copyWith(enabled: enabled));
  }

  /// 保存大模型服务 Base URL。
  Future<void> setBaseUrl(String value) async {
    await _save(
      state.settings.copyWith(baseUrl: value.trim()),
      clearMessage: true,
    );
  }

  /// 保存大模型名称。
  Future<void> setModel(String value) async {
    await _save(
      state.settings.copyWith(model: value.trim()),
      clearMessage: true,
    );
  }

  /// 保存语音识别服务 Base URL。
  Future<void> setAsrBaseUrl(String value) async {
    await _save(
      state.settings.copyWith(asrBaseUrl: value.trim()),
      clearMessage: true,
    );
  }

  /// 保存语音识别服务商。
  Future<void> setAsrProvider(AgentSpeechProvider value) async {
    await _save(
      state.settings.copyWith(asrProvider: value),
      clearMessage: true,
    );
  }

  /// 保存语音合成服务 Base URL。
  Future<void> setTtsBaseUrl(String value) async {
    await _save(
      state.settings.copyWith(ttsBaseUrl: value.trim()),
      clearMessage: true,
    );
  }

  /// 保存语音合成服务商。
  Future<void> setTtsProvider(AgentSpeechProvider value) async {
    await _save(
      state.settings.copyWith(ttsProvider: value),
      clearMessage: true,
    );
  }

  /// 保存语音识别模型名称。
  Future<void> setAsrModel(String value) async {
    await _save(
      state.settings.copyWith(asrModel: value.trim()),
      clearMessage: true,
    );
  }

  /// 保存语音合成模型名称。
  Future<void> setTtsModel(String value) async {
    await _save(
      state.settings.copyWith(ttsModel: value.trim()),
      clearMessage: true,
    );
  }

  /// 保存语音合成音色。
  Future<void> setTtsVoice(String value) async {
    await _save(
      state.settings.copyWith(ttsVoice: value.trim()),
      clearMessage: true,
    );
  }

  /// 保存助手面板悬浮锚点位置；采用乐观更新，不参与保存中互斥。
  Future<void> setPanelAnchor(double x, double y) async {
    await _save(
      state.settings.copyWith(anchorX: x, anchorY: y),
      clearMessage: true,
      optimistic: true,
    );
  }

  /// 写入或清除大模型 API Key，并同步更新配置标志。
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

  /// 读取本机保存的大模型 API Key。
  Future<String?> readApiKey() => const DeviceSecretStore().read(_apiKeyKey);

  /// 写入或清除语音识别（ASR）API Key，并同步更新配置标志。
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

  /// 读取 ASR API Key，未单独配置时回退到旧版通用语音 Key。
  Future<String?> readAsrApiKey() async {
    final store = const DeviceSecretStore();
    return await store.read(_asrApiKeyKey) ??
        await store.read(_legacySpeechApiKeyKey);
  }

  /// 写入或清除语音合成（TTS）API Key，并同步更新配置标志。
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

  /// 读取 TTS API Key，未单独配置时回退到旧版通用语音 Key。
  Future<String?> readTtsApiKey() async {
    final store = const DeviceSecretStore();
    return await store.read(_ttsApiKeyKey) ??
        await store.read(_legacySpeechApiKeyKey);
  }

  /// 用当前设置与本机 API Key 发起连通性测试，并把结果写入状态。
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

  /// 将设置写入本地库并等待确认；optimistic 时先更新内存态，正在保存时普通写入会被跳过。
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

/// AI 助手设置的全局 provider。
final agentSettingsProvider =
    NotifierProvider<AgentSettingsNotifier, AgentSettingsState>(
      AgentSettingsNotifier.new,
    );
