import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 日落橙主题：温暖活力的橙色系，充满能量与热情。
///
/// 设计特点：暖橙底色 + 深橙强调 + 充满活力的视觉感受。
class SunsetOrangeTheme implements AppTheme {
  const SunsetOrangeTheme();

  @override
  String get id => 'sunset-orange';

  @override
  String get name => 'Sunset Orange';

  @override
  String get description => '日落暖橙，充满活力与热情的音乐体验';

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
  'id': 'sunset-orange',
  'name': 'Sunset Orange',
  'brightness': 'light',
  'colors': {
    'canvas': '#FFF7ED',
    'canvasElevated': '#FFFFFF',
    'surface': '#FFFFFF',
    'surfaceSunken': '#FFEDD5',
    'hairline': '#12000000',
    'hairlineStrong': '#1F000000',
    'textPrimary': '#1F1410',
    'textSecondary': '#78523C',
    'textTertiary': '#A17A5F',
    'textOnAccent': '#FFFFFF',
    'accent': '#F97316',
    'accentPress': '#EA580C',
    'accentSubtle': '#1AF97316',
    'success': '#10B981',
    'successSubtle': '#1A10B981',
    'warning': '#F59E0B',
    'warningSubtle': '#1AF59E0B',
    'danger': '#DC2626',
    'dangerSubtle': '#1ADC2626',
    'scrim': '#73000000',
    'shadow': '#0F000000',
    'currentPlaying': '#F97316',
    'rankFirst': '#FBBF24',
    'rankSecond': '#9CA3AF',
    'rankThird': '#92400E',
  },
};
