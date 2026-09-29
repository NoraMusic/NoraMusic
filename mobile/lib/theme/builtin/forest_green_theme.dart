import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 森林绿主题：清新自然的绿色系，舒缓而充满生机。
///
/// 设计特点：淡绿底色 + 深绿强调 + 自然舒适的色彩平衡。
class ForestGreenTheme implements AppTheme {
  const ForestGreenTheme();

  @override
  String get id => 'forest-green';

  @override
  String get name => 'Forest Green';

  @override
  String get description => '清新绿意，自然舒缓的聆听氛围';

  @override
  AppThemeSource get source => AppThemeSource.builtin;

  @override
  NoraThemeTokens get tokens => _tokens;

  @override
  ThemeData build({VoidCallback? onChanged}) => buildThemeData(tokens);
}

final NoraThemeTokens _tokens = NoraThemeTokens.fromJson(_spec);

const Map<String, dynamic> _spec = {
  'schemaVersion': NoraThemeTokens.schemaVersion,
  'id': 'forest-green',
  'name': 'Forest Green',
  'brightness': 'light',
  'colors': {
    'canvas': '#F0F7F4',
    'canvasElevated': '#FFFFFF',
    'surface': '#FFFFFF',
    'surfaceSunken': '#E1EEE8',
    'hairline': '#12000000',
    'hairlineStrong': '#1F000000',
    'textPrimary': '#0F1F17',
    'textSecondary': '#4A6356',
    'textTertiary': '#7A8F81',
    'textOnAccent': '#FFFFFF',
    'accent': '#059669',
    'accentPress': '#047857',
    'accentSubtle': '#1A059669',
    'success': '#10B981',
    'successSubtle': '#1A10B981',
    'warning': '#F59E0B',
    'warningSubtle': '#1AF59E0B',
    'danger': '#DC2626',
    'dangerSubtle': '#1ADC2626',
    'scrim': '#73000000',
    'shadow': '#0F000000',
    'currentPlaying': '#059669',
    'rankFirst': '#FBBF24',
    'rankSecond': '#9CA3AF',
    'rankThird': '#92400E',
  },
};
