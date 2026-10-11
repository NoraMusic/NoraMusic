import 'package:noramusic/domain/models/track.dart';

/// 内置适配层支持的语音服务供应商。
///
/// OpenAI 兼容适配仍是默认项，SiliconFlow 与本地网关的现有配置
/// 无需迁移即可继续使用。
enum AgentSpeechProvider {
  openAiCompatible,
  bailian,
  minimax;

  /// 本地持久化时使用的厂商标识字符串。
  String get storageValue => switch (this) {
    AgentSpeechProvider.openAiCompatible => 'openai_compatible',
    AgentSpeechProvider.bailian => 'bailian',
    AgentSpeechProvider.minimax => 'minimax',
  };

  /// 设置界面展示的厂商名称。
  String get label => switch (this) {
    AgentSpeechProvider.openAiCompatible => '自定义（OpenAI 兼容）',
    AgentSpeechProvider.bailian => '阿里百炼',
    AgentSpeechProvider.minimax => 'MiniMax',
  };

  /// 从存储值解析厂商枚举；无法识别时回退为 OpenAI 兼容。
  static AgentSpeechProvider fromJson(Object? value) => switch (value) {
    'bailian' => AgentSpeechProvider.bailian,
    'minimax' => AgentSpeechProvider.minimax,
    _ => AgentSpeechProvider.openAiCompatible,
  };
}

/// 助手（Agent）的非密钥配置。API Key 保存在设备密钥库中，
/// 有意不包含在本模型里。
final class AgentSettings {
  /// 创建一份带默认值（功能关闭、字段为空）的助手配置。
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

  /// 是否启用助手功能。
  final bool enabled;
  /// 对话服务（OpenAI 兼容网关）的地址与模型名。
  final String baseUrl;
  final String model;

  /// 语音识别（ASR）与语音合成（TTS）是相互独立的供应商，
  /// 可分别指向不同厂商或本地网关。
  final String asrBaseUrl;
  final String asrModel;
  final AgentSpeechProvider asrProvider;
  final String ttsBaseUrl;
  final String ttsModel;
  final String ttsVoice;
  final AgentSpeechProvider ttsProvider;
  /// 悬浮助手入口在屏幕上的锚点位置（0~1 的相对比例）。
  final double anchorX;
  final double anchorY;

  /// 对话服务地址与模型名均已填写时，视为配置可用。
  bool get isConfigured => baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;

  /// 返回替换指定字段后的新配置；锚点坐标会被限制在 0~1。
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

  /// 序列化为本地存储格式（版本 4，不含密钥）。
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

  /// 从存储 JSON 还原配置；兼容 version 1~4，并把旧版单一
  /// speechBaseUrl 回填给 ASR 与 TTS 地址。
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

/// 助手对话消息的角色：用户输入、AI 回复、工具执行结果与系统消息。
enum AgentMessageRole { user, assistant, tool, system }

/// 对话流中的一条消息，可携带工具名、执行状态和候选曲目。
final class AgentMessage {
  /// 创建一条对话消息。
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

  /// 返回替换指定字段后的新消息副本。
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

/// 搜索/推荐结果的候选曲目；reference 是模型引用该曲目的标识。
final class AgentTrackCandidate {
  /// 创建一条候选曲目。
  const AgentTrackCandidate({required this.reference, required this.track});

  final String reference;
  final Track track;
}

/// 模型发起的一次工具调用请求，含调用 ID、工具名和参数。
final class AgentToolCall {
  /// 创建一条工具调用。
  const AgentToolCall({
    required this.callId,
    required this.name,
    required this.arguments,
  });

  final String callId;
  final String name;
  final Map<String, dynamic> arguments;
}

/// 模型单轮回复：文本内容、待执行的工具调用与原始输出项。
final class AgentResponse {
  /// 创建一次模型回复。
  const AgentResponse({
    this.text = '',
    this.toolCalls = const [],
    this.outputItems = const [],
  });

  final String text;
  final List<AgentToolCall> toolCalls;
  final List<Map<String, dynamic>> outputItems;
}

/// 工具执行结果：回传给模型的数据、候选曲目与本地展示文本。
final class AgentToolResult {
  /// 创建一条工具结果。
  const AgentToolResult({
    required this.message,
    this.data = const <String, dynamic>{},
    this.candidates = const [],
    this.displayText,
  });

  final String message;
  final Map<String, dynamic> data;
  final List<AgentTrackCandidate> candidates;

  /// 本地直接展示的精确工具输出文本，无需模型再次复述。
  final String? displayText;

  /// 组装回传给模型的 JSON：结果消息、数据字段与候选曲目摘要。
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
