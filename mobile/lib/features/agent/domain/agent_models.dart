import 'package:noramusic/domain/models/track.dart';

/// Non-secret Agent configuration. The API key is kept in the device secret
/// store and is intentionally absent from this model.
final class AgentSettings {
  const AgentSettings({
    this.enabled = false,
    this.baseUrl = '',
    this.model = '',
    this.anchorX = 0,
    this.anchorY = 0.34,
  });

  final bool enabled;
  final String baseUrl;
  final String model;
  final double anchorX;
  final double anchorY;

  bool get isConfigured => baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;

  AgentSettings copyWith({
    bool? enabled,
    String? baseUrl,
    String? model,
    double? anchorX,
    double? anchorY,
  }) => AgentSettings(
    enabled: enabled ?? this.enabled,
    baseUrl: baseUrl ?? this.baseUrl,
    model: model ?? this.model,
    anchorX: (anchorX ?? this.anchorX).clamp(0.0, 1.0).toDouble(),
    anchorY: (anchorY ?? this.anchorY).clamp(0.0, 1.0).toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'version': 1,
    'enabled': enabled,
    'baseUrl': baseUrl,
    'model': model,
    'anchorX': anchorX,
    'anchorY': anchorY,
  };

  factory AgentSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null || json['version'] != 1) return const AgentSettings();
    double number(Object? value, double fallback) =>
        value is num ? value.toDouble().clamp(0.0, 1.0).toDouble() : fallback;
    return AgentSettings(
      enabled: json['enabled'] == true,
      baseUrl: json['baseUrl'] is String ? (json['baseUrl'] as String).trim() : '',
      model: json['model'] is String ? (json['model'] as String).trim() : '',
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
  });

  final String message;
  final Map<String, dynamic> data;
  final List<AgentTrackCandidate> candidates;

  Map<String, dynamic> toModelJson() => {
    'message': message,
    ...data,
    if (candidates.isNotEmpty)
      'candidates': [
        for (final candidate in candidates)
          {
            'track_ref': candidate.reference,
            'title': candidate.track.title,
            'artists': candidate.track.artists.map((artist) => artist.name).join(' / '),
            'source': candidate.track.sourceLabel,
          },
      ],
  };
}
