import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 樱花粉主题：温柔浪漫的粉色系，柔和而充满温度。
///
/// 设计特点：樱花粉底色 + 玫瑰金强调 + 温暖柔和的视觉体验。
class SakuraPinkTheme implements AppTheme {
  const SakuraPinkTheme();

  @override
  String get id => 'sakura-pink';

  @override
  String get name => 'Sakura Pink';

  @override
  String get description => '温柔粉调，浪漫而温暖的音乐时光';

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
  'id': 'sakura-pink',
  'name': 'Sakura Pink',
  'brightness': 'light',
  'colors': {
    'canvas': '#FDF5F7',
    'canvasElevated': '#FFFFFF',
    'surface': '#FFFFFF',
    'surfaceSunken': '#F9E8ED',
    'hairline': '#12000000',
    'hairlineStrong': '#1F000000',
    'textPrimary': '#1F1518',
    'textSecondary': '#7A5F68',
    'textTertiary': '#A88F96',
    'textOnAccent': '#FFFFFF',
    'accent': '#EC4899',
    'accentPress': '#DB2777',
    'accentSubtle': '#1AEC4899',
    'success': '#10B981',
    'successSubtle': '#1A10B981',
    'warning': '#F59E0B',
    'warningSubtle': '#1AF59E0B',
    'danger': '#F43F5E',
    'dangerSubtle': '#1AF43F5E',
    'scrim': '#73000000',
    'shadow': '#0F000000',
    'currentPlaying': '#EC4899',
    'rankFirst': '#F59E0B',
    'rankSecond': '#CBD5E1',
    'rankThird': '#C2410C',
  },
};
