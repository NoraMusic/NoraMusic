import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 内置头像的几何底纹样式。
enum UserAvatarPattern { vinyl, waves, rings, dots, aurora, bars }

/// 内置矢量头像定义：无位图膨胀，任意分辨率清晰且兼容亮/暗主题。
class UserAvatarPreset {
  const UserAvatarPreset({
    required this.id,
    required this.label,
    required this.startColor,
    required this.endColor,
    required this.icon,
    required this.pattern,
  });

  final String id;
  final String label;
  final Color startColor;
  final Color endColor;
  final IconData icon;
  final UserAvatarPattern pattern;
}

/// 12 款音乐主题内置头像。
const List<UserAvatarPreset> kBuiltInUserAvatars = [
  UserAvatarPreset(
    id: 'vinyl_rose',
    label: '黑胶玫瑰',
    startColor: Color(0xFFFF6B8B),
    endColor: Color(0xFFE11D48),
    icon: Icons.album_rounded,
    pattern: UserAvatarPattern.vinyl,
  ),
  UserAvatarPreset(
    id: 'headphones_sky',
    label: '晴空耳机',
    startColor: Color(0xFF38BDF8),
    endColor: Color(0xFF2563EB),
    icon: Icons.headphones_rounded,
    pattern: UserAvatarPattern.waves,
  ),
  UserAvatarPreset(
    id: 'synth_violet',
    label: '紫霓合成',
    startColor: Color(0xFFA78BFA),
    endColor: Color(0xFF6D28D9),
    icon: Icons.graphic_eq_rounded,
    pattern: UserAvatarPattern.bars,
  ),
  UserAvatarPreset(
    id: 'cassette_mint',
    label: '薄荷磁带',
    startColor: Color(0xFF34D399),
    endColor: Color(0xFF0D9488),
    icon: Icons.music_note_rounded,
    pattern: UserAvatarPattern.rings,
  ),
  UserAvatarPreset(
    id: 'sunburst_amber',
    label: '暖阳琥珀',
    startColor: Color(0xFFFBBF24),
    endColor: Color(0xFFEA580C),
    icon: Icons.wb_sunny_rounded,
    pattern: UserAvatarPattern.aurora,
  ),
  UserAvatarPreset(
    id: 'moon_indigo',
    label: '星夜月光',
    startColor: Color(0xFF818CF8),
    endColor: Color(0xFF312E81),
    icon: Icons.nightlight_round,
    pattern: UserAvatarPattern.dots,
  ),
  UserAvatarPreset(
    id: 'note_coral',
    label: '珊瑚音符',
    startColor: Color(0xFFFB7185),
    endColor: Color(0xFFF97316),
    icon: Icons.queue_music_rounded,
    pattern: UserAvatarPattern.waves,
  ),
  UserAvatarPreset(
    id: 'wave_teal',
    label: '青翠声波',
    startColor: Color(0xFF2DD4BF),
    endColor: Color(0xFF0284C7),
    icon: Icons.surround_sound_rounded,
    pattern: UserAvatarPattern.rings,
  ),
  UserAvatarPreset(
    id: 'star_berry',
    label: '莓果星光',
    startColor: Color(0xFFF472B6),
    endColor: Color(0xFF9333EA),
    icon: Icons.auto_awesome_rounded,
    pattern: UserAvatarPattern.dots,
  ),
  UserAvatarPreset(
    id: 'disc_emerald',
    label: '森绿唱片',
    startColor: Color(0xFF4ADE80),
    endColor: Color(0xFF15803D),
    icon: Icons.radio_rounded,
    pattern: UserAvatarPattern.vinyl,
  ),
  UserAvatarPreset(
    id: 'pulse_cobalt',
    label: '钴蓝节拍',
    startColor: Color(0xFF60A5FA),
    endColor: Color(0xFF4338CA),
    icon: Icons.equalizer_rounded,
    pattern: UserAvatarPattern.bars,
  ),
  UserAvatarPreset(
    id: 'cloud_peach',
    label: '蜜桃云朵',
    startColor: Color(0xFFFDA4AF),
    endColor: Color(0xFFEC4899),
    icon: Icons.cloud_rounded,
    pattern: UserAvatarPattern.aurora,
  ),
];

/// 按 ID 查找内置头像，未找到返回 null。
UserAvatarPreset? findUserAvatarPreset(String? id) {
  if (id == null || id.isEmpty) return null;
  for (final preset in kBuiltInUserAvatars) {
    if (preset.id == id) return preset;
  }
  return null;
}

/// 基于稳定种子（例如账号 ID）确定性地挑选一个内置头像，
/// 让未手动设置头像的账号在不同设备上也能展示同一个默认随机头像。
UserAvatarPreset stableDefaultAvatarPreset(String seed) {
  var hash = 0x811c9dc5;
  for (final unit in seed.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return kBuiltInUserAvatars[hash % kBuiltInUserAvatars.length];
}

/// 随机挑选一个内置头像（可选排除当前头像，保证“随机换一个”每次都有变化）。
UserAvatarPreset randomUserAvatarPreset({String? excludeId, math.Random? rng}) {
  final random = rng ?? math.Random();
  final candidates = excludeId == null
      ? kBuiltInUserAvatars
      : kBuiltInUserAvatars.where((p) => p.id != excludeId).toList();
  if (candidates.isEmpty) return kBuiltInUserAvatars.first;
  return candidates[random.nextInt(candidates.length)];
}
