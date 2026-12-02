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

  static const libraryHeroSize = 112.0;
  static const libraryHeroShadow = BoxShadow(
    color: Color(0x298A6634),
    blurRadius: 20,
    offset: Offset(0, 8),
  );
  static const libraryHeroStroke = Color(0x26FFFFFF);
  static const libraryHeartSize = 26.0;
  static const libraryHeartInset = 6.0;
  static const libraryHeartIconSize = 14.0;
  static const libraryHeartFill = Color(0xE0FFFFFF);
  static const libraryHeartBorder = BorderSide(
    color: Color(0xE6FFFFFF),
    width: 1.5,
  );
  static const libraryHeartColor = Color(0xFFFA4B64);

  static const libraryTitleStyle = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  static const libraryTitleGap = 8.0;
  static const libraryMetadataGap = 6.0;
  static const libraryMetadataIconSize = 15.0;
  static const libraryNoteIconSize = 12.0;
  static const libraryMetadataStyle = TextStyle(fontSize: 13, height: 1.2);
  static const libraryTitleLight = Color(0xFF1A1A1A);
  static const librarySourceLight = Color(0xFF4A4A4F);
  static const libraryMutedLight = Color(0xFF8E8E93);
  static const libraryStatsLight = Color(0xFF555555);
  static const librarySourceBadge = Color(0xFF10D287);
  static const librarySyncGap = 8.0;
  static const librarySyncDotSize = 5.0;
  static const librarySyncRadius = BorderRadius.all(Radius.circular(6));
  static const librarySyncInsets = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 2,
  );
  static const librarySyncFillLight = Color(0x1F10D287);
  static const librarySyncTextLight = Color(0xFF0FA968);
  static const libraryHeaderTextScale = 1.3;

  static const libraryActionInsets = EdgeInsets.only(top: 20, bottom: 16);
  static const libraryActionSize = 44.0;
  static const libraryActionGap = 10.0;
  static const libraryManageIconSize = 20.0;
  static const libraryActionStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );
  static const libraryPlayColor = Color(0xFFFF4764);
  static const libraryPlayShadow = BoxShadow(
    color: Color(0x3DFF4764),
    blurRadius: 16,
    offset: Offset(0, 6),
  );
  static const librarySecondaryFillLight = Color(0x0D000000);
  static const librarySecondaryFillDark = Color(0x14FFFFFF);

  static const libraryMenuWidth = 228.0;
  static const libraryMenuRadius = BorderRadius.all(Radius.circular(14));
  static const libraryMenuHairline = 0.5;
  static const libraryMenuTintOpacity = 0.82;
  static const libraryMenuHighlightOpacity = 0.06;

  static const librarySelectionInset = 16.0;
  static const librarySelectionRadius = BorderRadius.all(
    Radius.circular(libraryActionSize / 2),
  );
  static const librarySelectionShadow = BoxShadow(
    color: Color(0x08000000),
    blurRadius: 6,
    offset: Offset(0, 1),
  );
  static const librarySelectionDividerHeight = 14.0;
  static const librarySelectionDividerLight = Color(0xFFE5E7EB);
  static const librarySelectionCancelLight = Color(0xFF666666);

  static const libraryTrackHeight = 64.0;
  static const trackCheckboxIconSize = 22.0;
  static const libraryRankGap = 10.0;
  static const libraryTrackCoverRadius = 8.0;
  static const libraryTrackTextScale = 1.4;
  static const libraryRankStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
  );
  static const libraryRankLight = Color(0xFF999999);
}
