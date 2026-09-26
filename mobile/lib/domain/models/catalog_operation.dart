import 'package:noramusic/domain/models/catalog.dart';

/// 稳定的目录动作枚举，按动作声明分页规则和能力。
///
/// 平台适配器不能只有一套全局页码：kw 搜索 zero-based，推荐 one-based。
enum CatalogOperation {
  search,
  recommendedPlaylists,
  playlist,
  playlistTracks,
  trackDetails,
  artist,
  artistTracks,
  album,
  albumTracks,
  charts,
  lyrics,
  comments,
  cover;

  /// 动作是否已由平台声明能力。未声明返回 `CatalogUnsupported`，
  /// 不是成功空列表。
  bool isSupportedBy(CatalogCapabilities capabilities) => switch (this) {
    CatalogOperation.search => capabilities.searchTypes.isNotEmpty,
    CatalogOperation.recommendedPlaylists => capabilities.recommendedPlaylists,
    CatalogOperation.playlist => capabilities.playlistTracks,
    CatalogOperation.playlistTracks => capabilities.playlistTracks,
    CatalogOperation.trackDetails => capabilities.trackDetails,
    CatalogOperation.artist => capabilities.artistDetails,
    CatalogOperation.artistTracks => capabilities.artistTracks,
    CatalogOperation.album => capabilities.albumDetails,
    CatalogOperation.albumTracks => capabilities.albumTracks,
    CatalogOperation.charts => capabilities.charts,
    CatalogOperation.lyrics => capabilities.lyrics,
    CatalogOperation.comments => capabilities.comments,
    CatalogOperation.cover => capabilities.cover,
  };
}
