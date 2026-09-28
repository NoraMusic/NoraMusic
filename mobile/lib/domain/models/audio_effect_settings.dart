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

const equalizerPresets = <String, List<int>>{
  '流行': [2, 4, 6, 4, 0, -2, 0, 2, 4, 5],
  '摇滚': [5, 4, 2, -2, -4, -2, 2, 5, 6, 6],
  '古典': [4, 3, 0, 0, 0, 0, -2, -2, 0, 3],
  '人声': [-2, -4, -2, 2, 5, 6, 5, 3, 1, 0],
};

class AudioEffectSettings {
  AudioEffectSettings({
    this.quality = AudioQuality.lossless,
    this.preset = '自定义',
    List<int> bands = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    List<int>? customBands,
    this.bass = false,
    this.reverb = false,
    this.balanceEnabled = false,
    this.balance = 0,
    this.compressor = false,
  }) : bands = List.unmodifiable(bands),
       customBands = List.unmodifiable(customBands ?? bands) {
    if (bands.length != 10 ||
        this.customBands.length != 10 ||
        [...bands, ...this.customBands].any((v) => v < -12 || v > 12) ||
        !balance.isFinite ||
        balance < -1 ||
        balance > 1 ||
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
    );
  }
}
