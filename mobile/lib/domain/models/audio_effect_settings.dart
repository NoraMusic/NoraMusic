import 'package:noramusic/domain/models/track.dart';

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

enum AudioProfileId {
  flat,
  phoneSpeaker,
  bluetoothHeadphone,
  harmanSpeaker,
  sagitarCar,
  custom,
}

extension AudioProfileIdLabel on AudioProfileId {
  String get label => switch (this) {
    AudioProfileId.flat => '平直',
    AudioProfileId.phoneSpeaker => '手机外放·耐听',
    AudioProfileId.bluetoothHeadphone => '蓝牙耳机·耐听',
    AudioProfileId.harmanSpeaker => '哈曼卡顿·耐听',
    AudioProfileId.sagitarCar => '速腾车机·驾驶',
    AudioProfileId.custom => '自定义',
  };
}

const deviceEqualizerPresets = <AudioProfileId, List<int>>{
  AudioProfileId.flat: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  AudioProfileId.phoneSpeaker: [-6, -4, 1, 2, 1, 0, -1, -2, -1, -1],
  AudioProfileId.bluetoothHeadphone: [-1, 0, 1, 0, -1, 0, 1, 1, 0, -1],
  AudioProfileId.harmanSpeaker: [-2, -2, -1, 0, 0, 0, 1, 1, 0, -1],
  AudioProfileId.sagitarCar: [-1, 1, 2, -1, -2, 0, 2, 2, 1, -1],
};

const deviceProfileOrder = [
  AudioProfileId.flat,
  AudioProfileId.phoneSpeaker,
  AudioProfileId.bluetoothHeadphone,
  AudioProfileId.harmanSpeaker,
  AudioProfileId.sagitarCar,
  AudioProfileId.custom,
];

// Kept for v1 settings and existing imports. New UI uses deviceEqualizerPresets.
const equalizerPresets = <String, List<int>>{
  '流行': [2, 4, 6, 4, 0, -2, 0, 2, 4, 5],
  '摇滚': [5, 4, 2, -2, -4, -2, 2, 5, 6, 6],
  '古典': [4, 3, 0, 0, 0, 0, -2, -2, 0, 3],
  '人声': [-2, -4, -2, 2, 5, 6, 5, 3, 1, 0],
};

class AudioEffectSettings {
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

class AudioEffectPreferences {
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

  AudioEffectSettings resolve(AudioProfileId profile) {
    if (profile == AudioProfileId.custom) return customSettings;
    return AudioEffectSettings(
      quality: customSettings.quality,
      preset: '自定义',
      bands: deviceEqualizerPresets[profile]!,
      customBands: customSettings.customBands,
    );
  }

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
      // Keep the v1 fields at the root for diagnostics and old readers while
      // the nested snapshot is the canonical v2 representation.
      ...legacy,
      'custom': customSettings.toJson(),
    };
  }

  factory AudioEffectPreferences.fromJson(Map<String, dynamic> json) {
    final version = json['version'];
    if (version == 1) {
      // v1 was a single global curve. Preserve it exactly and opt out of
      // automatic routing so an upgrade never changes an existing listener's
      // sound without an explicit choice.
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
