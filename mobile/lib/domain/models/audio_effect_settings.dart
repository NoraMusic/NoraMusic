import 'package:noramusic/domain/models/track.dart';

/// 均衡器十段频段标签（从 31Hz 到 16kHz），供 UI 与曲线一一对应。
const equalizerFrequencies = [
  '31',
  '62',
  '125',
  '250',
  '500',
  '1k',
  '2k',
  '4k',
  '8k',
  '16k',
];

/// 音效档位标识：平直及若干设备预设曲线，外加用户自定义。
enum AudioProfileId {
  flat,
  phoneSpeaker,
  bluetoothHeadphone,
  harmanSpeaker,
  sagitarCar,
  custom,
}

/// 为音效档位提供中文显示名。
extension AudioProfileIdLabel on AudioProfileId {
  /// 返回该档位的中文标签。
  String get label => switch (this) {
    AudioProfileId.flat => '平直',
    AudioProfileId.phoneSpeaker => '手机外放·耐听',
    AudioProfileId.bluetoothHeadphone => '蓝牙耳机·耐听',
    AudioProfileId.harmanSpeaker => '哈曼卡顿·耐听',
    AudioProfileId.sagitarCar => '速腾车机·驾驶',
    AudioProfileId.custom => '自定义',
  };
}

/// 各设备档位的十段均衡曲线（单位 dB），custom 不在此表内、由用户设置提供。
const deviceEqualizerPresets = <AudioProfileId, List<int>>{
  AudioProfileId.flat: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  AudioProfileId.phoneSpeaker: [-6, -4, 1, 2, 1, 0, -1, -2, -1, -1],
  AudioProfileId.bluetoothHeadphone: [-1, 0, 1, 0, -1, 0, 1, 1, 0, -1],
  AudioProfileId.harmanSpeaker: [-2, -2, -1, 0, 0, 0, 1, 1, 0, -1],
  AudioProfileId.sagitarCar: [-1, 1, 2, -1, -2, 0, 2, 2, 1, -1],
};

/// UI 中设备档位的展示顺序。
const deviceProfileOrder = [
  AudioProfileId.flat,
  AudioProfileId.phoneSpeaker,
  AudioProfileId.bluetoothHeadphone,
  AudioProfileId.harmanSpeaker,
  AudioProfileId.sagitarCar,
  AudioProfileId.custom,
];

// 为兼容 v1 设置与既有引用而保留；新界面改用 deviceEqualizerPresets。
const equalizerPresets = <String, List<int>>{
  '流行': [2, 4, 6, 4, 0, -2, 0, 2, 4, 5],
  '摇滚': [5, 4, 2, -2, -4, -2, 2, 5, 6, 6],
  '古典': [4, 3, 0, 0, 0, 0, -2, -2, 0, 3],
  '人声': [-2, -4, -2, 2, 5, 6, 5, 3, 1, 0],
};

/// 单个均衡/音效设置快照：音质、预设名、十段增益、低频/混响/压缩开关、
/// 声道平衡与前置增益。
class AudioEffectSettings {
  /// 创建设效设置；校验十段增益各自落在 ±12 dB、平衡在 [-1,1]、前置增益在
  /// [-12,0] dB 且预设名为"自定义"或已登记预设之一。
  AudioEffectSettings({
    this.quality = AudioQuality.high,
    this.preset = '自定义',
    List<int> bands = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    List<int>? customBands,
    this.bass = false,
    this.reverb = false,
    this.balanceEnabled = false,
    this.balance = 0,
    this.compressor = false,
    this.preampDb = 0,
  }) : bands = List.unmodifiable(bands),
       customBands = List.unmodifiable(customBands ?? bands) {
    if (bands.length != 10 ||
        this.customBands.length != 10 ||
        [...bands, ...this.customBands].any((v) => v < -12 || v > 12) ||
        !balance.isFinite ||
        balance < -1 ||
        balance > 1 ||
        !preampDb.isFinite ||
        preampDb < -12 ||
        preampDb > 0 ||
        !(preset == '自定义' || equalizerPresets.containsKey(preset))) {
      throw const FormatException('Invalid audio effects');
    }
  }

  final AudioQuality quality;
  final String preset;
  final List<int> bands;
  final List<int> customBands;
  final bool bass;
  final bool reverb;
  final bool balanceEnabled;
  final double balance;
  final bool compressor;
  final double preampDb;

  /// 返回应用给定字段的可变副本。
  AudioEffectSettings copyWith({
    AudioQuality? quality,
    String? preset,
    List<int>? bands,
    List<int>? customBands,
    bool? bass,
    bool? reverb,
    bool? balanceEnabled,
    double? balance,
    bool? compressor,
    double? preampDb,
  }) => AudioEffectSettings(
    quality: quality ?? this.quality,
    preset: preset ?? this.preset,
    bands: bands ?? this.bands,
    customBands: customBands ?? this.customBands,
    bass: bass ?? this.bass,
    reverb: reverb ?? this.reverb,
    balanceEnabled: balanceEnabled ?? this.balanceEnabled,
    balance: balance ?? this.balance,
    compressor: compressor ?? this.compressor,
    preampDb: preampDb ?? this.preampDb,
  );

  /// 序列化为 v1 JSON（含版本标记），用于持久化与旧读取方兼容。
  Map<String, dynamic> toJson() => {
    'version': 1,
    'quality': quality.name,
    'preset': preset,
    'bands': bands,
    'customBands': customBands,
    'bass': bass,
    'reverb': reverb,
    'balanceEnabled': balanceEnabled,
    'balance': balance,
    'compressor': compressor,
    'preampDb': preampDb,
  };

  /// 从 v1 JSON 反序列化；版本不为 1 时抛出格式异常。
  factory AudioEffectSettings.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) {
      throw const FormatException('Unsupported audio settings version');
    }
    return AudioEffectSettings(
      quality: AudioQuality.values.byName(json['quality'] as String),
      preset: json['preset'] as String,
      bands: (json['bands'] as List).cast<int>(),
      customBands: (json['customBands'] as List).cast<int>(),
      bass: json['bass'] as bool,
      reverb: json['reverb'] as bool,
      balanceEnabled: json['balanceEnabled'] as bool,
      balance: (json['balance'] as num).toDouble(),
      compressor: json['compressor'] as bool,
      preampDb: (json['preampDb'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// 用户的整体音效偏好（v2）：是否按输出设备自动路由、回退与手动档位、
/// 具体设备的档位绑定以及自定义曲线快照。
class AudioEffectPreferences {
  /// 创建音效偏好；默认开启自动路由，缺省绑定为空、自定义设置取默认快照。
  AudioEffectPreferences({
    this.autoRoute = true,
    this.fallbackProfile = AudioProfileId.flat,
    this.manualProfile = AudioProfileId.flat,
    Map<String, AudioProfileId> bindings = const {},
    AudioEffectSettings? customSettings,
  }) : bindings = Map.unmodifiable(bindings),
       customSettings = customSettings ?? AudioEffectSettings();

  final bool autoRoute;
  final AudioProfileId fallbackProfile;
  final AudioProfileId manualProfile;
  final Map<String, AudioProfileId> bindings;
  final AudioEffectSettings customSettings;

  /// 返回应用给定字段的可变副本。
  AudioEffectPreferences copyWith({
    bool? autoRoute,
    AudioProfileId? fallbackProfile,
    AudioProfileId? manualProfile,
    Map<String, AudioProfileId>? bindings,
    AudioEffectSettings? customSettings,
  }) => AudioEffectPreferences(
    autoRoute: autoRoute ?? this.autoRoute,
    fallbackProfile: fallbackProfile ?? this.fallbackProfile,
    manualProfile: manualProfile ?? this.manualProfile,
    bindings: bindings ?? this.bindings,
    customSettings: customSettings ?? this.customSettings,
  );

  /// 解析档位对应的实际设置：custom 返回自定义快照，其余用设备预设曲线并沿用
  /// 自定义快照的音质与自定义频段。
  AudioEffectSettings resolve(AudioProfileId profile) {
    if (profile == AudioProfileId.custom) return customSettings;
    return AudioEffectSettings(
      quality: customSettings.quality,
      preset: '自定义',
      bands: deviceEqualizerPresets[profile]!,
      customBands: customSettings.customBands,
    );
  }

  /// 序列化为 v2 JSON；嵌套的 custom 快照是权威表示，同时把 v1 字段保留在根节点
  /// 供诊断与旧读取方使用。
  Map<String, dynamic> toJson() {
    final legacy = customSettings.toJson()..remove('version');
    return {
      'version': 2,
      'autoRoute': autoRoute,
      'fallbackProfile': fallbackProfile.name,
      'manualProfile': manualProfile.name,
      'bindings': {
        for (final entry in bindings.entries) entry.key: entry.value.name,
      },
      // 根节点保留 v1 字段以便诊断和旧版读取，嵌套快照才是 v2 的权威表示。
      ...legacy,
      'custom': customSettings.toJson(),
    };
  }

  /// 从 JSON 反序列化，兼容 v1 与 v2；其他版本抛出格式异常。
  factory AudioEffectPreferences.fromJson(Map<String, dynamic> json) {
    final version = json['version'];
    if (version == 1) {
      // v1 是一条全局曲线。原样保留并关闭自动路由，确保升级不会在用户未明确
      // 选择的情况下改变老用户的听感。
      final legacy = AudioEffectSettings.fromJson(json);
      return AudioEffectPreferences(
        autoRoute: false,
        manualProfile: AudioProfileId.custom,
        customSettings: legacy,
      );
    }
    if (version != 2) {
      throw const FormatException('Unsupported audio preferences version');
    }
    final rawBindings = (json['bindings'] as Map?) ?? const {};
    final bindings = <String, AudioProfileId>{};
    for (final entry in rawBindings.entries) {
      bindings[entry.key as String] = AudioProfileId.values.byName(
        entry.value as String,
      );
    }
    return AudioEffectPreferences(
      autoRoute: json['autoRoute'] as bool? ?? true,
      fallbackProfile: AudioProfileId.values.byName(
        json['fallbackProfile'] as String? ?? AudioProfileId.flat.name,
      ),
      manualProfile: AudioProfileId.values.byName(
        json['manualProfile'] as String? ?? AudioProfileId.flat.name,
      ),
      bindings: bindings,
      customSettings: AudioEffectSettings.fromJson(
        json['custom'] is Map
            ? Map<String, dynamic>.from(json['custom'] as Map)
            : {
                'version': 1,
                'quality': json['quality'] as String? ?? AudioQuality.high.name,
                'preset': json['preset'] as String? ?? '自定义',
                'bands': json['bands'] as List? ?? List.filled(10, 0),
                'customBands':
                    json['customBands'] as List? ?? List.filled(10, 0),
                'bass': json['bass'] as bool? ?? false,
                'reverb': json['reverb'] as bool? ?? false,
                'balanceEnabled': json['balanceEnabled'] as bool? ?? false,
                'balance': (json['balance'] as num?)?.toDouble() ?? 0,
                'compressor': json['compressor'] as bool? ?? false,
              },
      ),
    );
  }
}
