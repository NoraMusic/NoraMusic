import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 海洋蓝主题：深邃而沉静的蓝色调，适合专注聆听。
///
/// 设计特点：深蓝底色 + 青色强调 + 低对比度营造沉浸氛围。
class OceanBlueTheme implements AppTheme {
  const OceanBlueTheme();

  @override
  String get id => 'ocean-blue';

  @override
  String get name => 'Ocean Blue';

  @override
  String get description => '深邃蓝调，沉浸式聆听体验';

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
  'id': 'ocean-blue',
  'name': 'Ocean Blue',
  'brightness': 'light',
  'colors': {
    'canvas': '#E8F1F5',
    'canvasElevated': '#FFFFFF',
    'surface': '#FFFFFF',
    'surfaceSunken': '#D4E6ED',
    'hairline': '#12000000',
    'hairlineStrong': '#1F000000',
    'textPrimary': '#0F1419',
    'textSecondary': '#536471',
    'textTertiary': '#8B98A5',
    'textOnAccent': '#FFFFFF',
    'accent': '#1D9BF0',
    'accentPress': '#1A8CD8',
    'accentSubtle': '#1A1D9BF0',
    'success': '#00BA7C',
    'successSubtle': '#1A00BA7C',
    'warning': '#FFB020',
    'warningSubtle': '#1AFFB020',
    'danger': '#F4212E',
    'dangerSubtle': '#1AF4212E',
    'scrim': '#73000000',
    'shadow': '#0F000000',
    'currentPlaying': '#1D9BF0',
    'rankFirst': '#FFD700',
    'rankSecond': '#C0C0C0',
    'rankThird': '#CD7F32',
  },
};
