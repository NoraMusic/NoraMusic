import 'package:noramusic/domain/models/track.dart';

/// Speech vendors supported by the built-in adapter layer.
///
/// The OpenAI-compatible adapter remains the default so existing SiliconFlow
/// and local gateway configurations keep working without migration.
enum AgentSpeechProvider {
  openAiCompatible,
  bailian,
  minimax;

  String get storageValue => switch (this) {
    AgentSpeechProvider.openAiCompatible => 'openai_compatible',
    AgentSpeechProvider.bailian => 'bailian',
    AgentSpeechProvider.minimax => 'minimax',
  };

  String get label => switch (this) {
    AgentSpeechProvider.openAiCompatible => '自定义（OpenAI 兼容）',
    AgentSpeechProvider.bailian => '阿里百炼',
    AgentSpeechProvider.minimax => 'MiniMax',
  };

  static AgentSpeechProvider fromJson(Object? value) => switch (value) {
    'bailian' => AgentSpeechProvider.bailian,
    'minimax' => AgentSpeechProvider.minimax,
    _ => AgentSpeechProvider.openAiCompatible,
  };
}

/// Non-secret Agent configuration. The API key is kept in the device secret
/// store and is intentionally absent from this model.
final class AgentSettings {
  const AgentSettings({
    this.enabled = false,
    this.baseUrl = '',
    this.model = '',
    this.asrBaseUrl = '',
    this.asrModel = '',
    this.asrProvider = AgentSpeechProvider.openAiCompatible,
    this.ttsBaseUrl = '',
    this.ttsModel = '',
    this.ttsVoice = '',
    this.ttsProvider = AgentSpeechProvider.openAiCompatible,
    this.anchorX = 0,
    this.anchorY = 0.34,
  });

  final bool enabled;
  final String baseUrl;
  final String model;

  /// ASR and TTS are independent providers and may point to different vendors
  /// or local gateways.
  final String asrBaseUrl;
  final String asrModel;
  final AgentSpeechProvider asrProvider;
  final String ttsBaseUrl;
  final String ttsModel;
  final String ttsVoice;
  final AgentSpeechProvider ttsProvider;
  final double anchorX;
  final double anchorY;

  bool get isConfigured => baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;

  AgentSettings copyWith({
    bool? enabled,
    String? baseUrl,
    String? model,
    String? asrBaseUrl,
    String? asrModel,
    AgentSpeechProvider? asrProvider,
    String? ttsBaseUrl,
    String? ttsModel,
    String? ttsVoice,
    AgentSpeechProvider? ttsProvider,
    double? anchorX,
    double? anchorY,
  }) => AgentSettings(
    enabled: enabled ?? this.enabled,
    baseUrl: baseUrl ?? this.baseUrl,
    model: model ?? this.model,
    asrBaseUrl: asrBaseUrl ?? this.asrBaseUrl,
    asrModel: asrModel ?? this.asrModel,
    asrProvider: asrProvider ?? this.asrProvider,
    ttsBaseUrl: ttsBaseUrl ?? this.ttsBaseUrl,
    ttsModel: ttsModel ?? this.ttsModel,
    ttsVoice: ttsVoice ?? this.ttsVoice,
    ttsProvider: ttsProvider ?? this.ttsProvider,
    anchorX: (anchorX ?? this.anchorX).clamp(0.0, 1.0).toDouble(),
    anchorY: (anchorY ?? this.anchorY).clamp(0.0, 1.0).toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'version': 4,
    'enabled': enabled,
    'baseUrl': baseUrl,
    'model': model,
    'asrBaseUrl': asrBaseUrl,
    'asrModel': asrModel,
    'asrProvider': asrProvider.storageValue,
    'ttsBaseUrl': ttsBaseUrl,
    'ttsModel': ttsModel,
    'ttsVoice': ttsVoice,
    'ttsProvider': ttsProvider.storageValue,
    'anchorX': anchorX,
    'anchorY': anchorY,
  };

  factory AgentSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null ||
        (json['version'] != 1 &&
            json['version'] != 2 &&
            json['version'] != 3 &&
            json['version'] != 4)) {
      return const AgentSettings();
    }
    final legacySpeechBaseUrl = json['speechBaseUrl'] is String
        ? (json['speechBaseUrl'] as String).trim()
        : '';
    double number(Object? value, double fallback) =>
        value is num ? value.toDouble().clamp(0.0, 1.0).toDouble() : fallback;
    return AgentSettings(
      enabled: json['enabled'] == true,
      baseUrl: json['baseUrl'] is String
          ? (json['baseUrl'] as String).trim()
          : '',
      model: json['model'] is String ? (json['model'] as String).trim() : '',
      asrBaseUrl: json['asrBaseUrl'] is String
          ? (json['asrBaseUrl'] as String).trim()
          : legacySpeechBaseUrl,
      asrModel: json['asrModel'] is String
          ? (json['asrModel'] as String).trim()
          : '',
      asrProvider: AgentSpeechProvider.fromJson(json['asrProvider']),
      ttsBaseUrl: json['ttsBaseUrl'] is String
          ? (json['ttsBaseUrl'] as String).trim()
          : legacySpeechBaseUrl,
      ttsModel: json['ttsModel'] is String
          ? (json['ttsModel'] as String).trim()
          : '',
      ttsVoice: json['ttsVoice'] is String
          ? (json['ttsVoice'] as String).trim()
          : '',
      ttsProvider: AgentSpeechProvider.fromJson(json['ttsProvider']),
      anchorX: number(json['anchorX'], 0),
      anchorY: number(json['anchorY'], 0.34),
    );
  }
}

enum AgentMessageRole { user, assistant, tool, system }

final class AgentMessage {
  const AgentMessage({
    required this.role,
    required this.content,
    this.toolName,
    this.status,
    this.candidates = const [],
  });

  final AgentMessageRole role;
  final String content;
  final String? toolName;
  final String? status;
  final List<AgentTrackCandidate> candidates;

  AgentMessage copyWith({
    AgentMessageRole? role,
    String? content,
    String? toolName,
    String? status,
    List<AgentTrackCandidate>? candidates,
  }) => AgentMessage(
    role: role ?? this.role,
    content: content ?? this.content,
    toolName: toolName ?? this.toolName,
    status: status ?? this.status,
    candidates: candidates ?? this.candidates,
  );
}

final class AgentTrackCandidate {
  const AgentTrackCandidate({required this.reference, required this.track});

  final String reference;
  final Track track;
}

final class AgentToolCall {
  const AgentToolCall({
    required this.callId,
    required this.name,
    required this.arguments,
  });

  final String callId;
  final String name;
  final Map<String, dynamic> arguments;
}

final class AgentResponse {
  const AgentResponse({
    this.text = '',
    this.toolCalls = const [],
    this.outputItems = const [],
  });

  final String text;
  final List<AgentToolCall> toolCalls;
  final List<Map<String, dynamic>> outputItems;
}

final class AgentToolResult {
  const AgentToolResult({
    required this.message,
    this.data = const <String, dynamic>{},
    this.candidates = const [],
    this.displayText,
  });

  final String message;
  final Map<String, dynamic> data;
  final List<AgentTrackCandidate> candidates;

  /// Exact tool content shown locally without asking the model to reproduce it.
  final String? displayText;

  Map<String, dynamic> toModelJson() => {
    'message': message,
    ...data,
    if (candidates.isNotEmpty)
      'candidates': [
        for (final candidate in candidates)
          {
            'track_ref': candidate.reference,
            'title': candidate.track.title,
            'artists': candidate.track.artists
                .map((artist) => artist.name)
                .join(' / '),
            'source': candidate.track.sourceLabel,
          },
      ],
  };
}
