import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 紫梦主题：优雅神秘的紫色系，富有艺术气息。
///
/// 设计特点：淡紫底色 + 深紫强调 + 柔和渐变营造梦幻感。
class PurpleDreamTheme implements AppTheme {
  const PurpleDreamTheme();

  @override
  String get id => 'purple-dream';

  @override
  String get name => 'Purple Dream';

  @override
  String get description => '优雅紫调，艺术与梦幻的交织';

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
  'id': 'purple-dream',
  'name': 'Purple Dream',
  'brightness': 'light',
  'colors': {
    'canvas': '#F5F0FA',
    'canvasElevated': '#FFFFFF',
    'surface': '#FFFFFF',
    'surfaceSunken': '#EBE1F5',
    'hairline': '#12000000',
    'hairlineStrong': '#1F000000',
    'textPrimary': '#1A1523',
    'textSecondary': '#6B5E7B',
    'textTertiary': '#9B8FA8',
    'textOnAccent': '#FFFFFF',
    'accent': '#8B5CF6',
    'accentPress': '#7C3AED',
    'accentSubtle': '#1A8B5CF6',
    'success': '#10B981',
    'successSubtle': '#1A10B981',
    'warning': '#F59E0B',
    'warningSubtle': '#1AF59E0B',
    'danger': '#EF4444',
    'dangerSubtle': '#1AEF4444',
    'scrim': '#73000000',
    'shadow': '#0F000000',
    'currentPlaying': '#8B5CF6',
    'rankFirst': '#F59E0B',
    'rankSecond': '#94A3B8',
    'rankThird': '#D97706',
  },
};
