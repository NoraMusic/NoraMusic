import 'package:flutter/material.dart';

/// 个人中心头像、信息行和快捷卡片的尺寸及专用色。
abstract final class NoraProfileTokens {
  static const avatarSize = 50.0;
  static const nameStyle = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  static const captionStyle = TextStyle(fontSize: 12, height: 1.2);
  static const badgeStyle = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  static const playlistBadgeIconSize = 12.0;

  static const shortcutHeight = 74.0;
  static const shortcutIconSize = 40.0;
  static const compactShortcutIconSize = 36.0;
  static const recentLight = Color(0xFFF97316);
  static const recentDark = Color(0xFFFB923C);
  static const togetherLight = Color(0xFF7C3AED);
  static const togetherDark = Color(0xFFA78BFA);
}
