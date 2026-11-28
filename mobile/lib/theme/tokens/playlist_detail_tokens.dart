import 'package:flutter/material.dart';

/// 歌单详情页的固定网格与组件规格。
abstract final class NoraPlaylistDetailTokens {
  static const pageInsets = EdgeInsets.symmetric(horizontal: 20);
  static const actionInsets = EdgeInsets.only(top: 20, bottom: 12);
  static const gap = 12.0;
  static const actionHeight = kMinInteractiveDimension;
  static const compactControlSize = 32.0;

  static const heroSize = 126.0;
  static const heroRadius = BorderRadius.all(Radius.circular(16));
  static const heroGap = 16.0;
  static const sourceBadgeSize = 18.0;
  static const titleStyle = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.bold,
    height: 1.32,
  );
  static const countStyle = TextStyle(fontSize: 11.5);

  static const selectionInset = 12.0;
  static const selectionSize = 20.0;
  static const selectAllStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.bold,
  );
  static const batchActionStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );

  static const trackRankWidth = 24.0;
  static const trackCoverSize = 48.0;
  static const trackCoverRadius = 10.0;
  static const trackVerticalPadding = 9.0;
  static const moreIconSize = 18.0;
  static const moreIconLight = Color(0xFF52525B);
  static final moreFillLight = Colors.black.withValues(alpha: 0.03);
  static final moreFillDark = Colors.white.withValues(alpha: 0.08);
  static const accent = Color(0xFFF52E46);
}
