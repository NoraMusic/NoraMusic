import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

/// 歌手详情实体。[remoteId] 为空表示远端只给了名称，页面可以显示文本，
/// 但不能伪造可进入详情的稳定 ID。
final class Artist {
  /// 创建歌手实体；校验本地 ID、姓名非空、远端 ID 若给出则不得为空白，
  /// 头像 URL 须为可公开访问的 HTTP(S)。
  Artist({
    required this.id,
    required this.sourceCode,
    this.remoteId,
    required String name,
    Uri? avatarUrl,
    this.description,
  }) : name = name.trim(),
       avatarUrl =
           avatarUrl == null
               ? null
               : validatePublicCatalogUri(avatarUrl, 'Artist.avatarUrl') {
    if (id.trim().isEmpty) {
      throw FormatException('Artist id is required');
    }
    if (name.trim().isEmpty) {
      throw FormatException('Artist name is required');
    }
    if (remoteId != null && remoteId!.trim().isEmpty) {
      throw FormatException('Artist remoteId must not be blank');
    }
  }

  final String id;
  final SourceCode sourceCode;
  final String? remoteId;
  final String name;
  final Uri? avatarUrl;
  final String? description;

  /// 存在远端 ID 时才能进入歌手详情页；仅名称的歌手不可路由。
  bool get isDetailRoutable => remoteId != null;

  /// 逐字段比较两个歌手实体是否相等。
  @override
  bool operator ==(Object other) =>
      other is Artist &&
      other.id == id &&
      other.sourceCode == sourceCode &&
      other.remoteId == remoteId &&
      other.name == name &&
      other.avatarUrl == avatarUrl &&
      other.description == description;

  /// 基于全部字段计算哈希，与 [==] 一致。
  @override
  int get hashCode =>
      Object.hash(id, sourceCode, remoteId, name, avatarUrl, description);
}

/// 专辑详情实体。歌手使用结构化 [artists]，不用专辑名替代艺人校验。
final class Album {
  /// 创建专辑实体；校验本地 ID、标题非空、至少一名歌手、曲目数非负、
  /// 远端 ID 若给出不得为空白，封面 URL 须可公开访问。
  Album({
    required this.id,
    required this.sourceCode,
    this.remoteId,
    required String title,
    required List<ArtistRef> artists,
    Uri? coverUrl,
    this.releaseDate,
    this.trackCount,
  }) : title = title.trim(),
       artists = List.unmodifiable(artists),
       coverUrl =
           coverUrl == null
               ? null
               : validatePublicCatalogUri(coverUrl, 'Album.coverUrl') {
    if (id.trim().isEmpty) {
      throw FormatException('Album id is required');
    }
    if (title.trim().isEmpty) {
      throw FormatException('Album title is required');
    }
    if (artists.isEmpty ||
        artists.any((artist) => artist.name.trim().isEmpty)) {
      throw FormatException('Album requires at least one artist or Unknown');
    }
    if (trackCount != null && trackCount! < 0) {
      throw FormatException('Album trackCount must not be negative');
    }
    if (remoteId != null && remoteId!.trim().isEmpty) {
      throw FormatException('Album remoteId must not be blank');
    }
  }

  final String id;
  final SourceCode sourceCode;
  final String? remoteId;
  final String title;
  final List<ArtistRef> artists;
  final Uri? coverUrl;
  final DateTime? releaseDate;
  final int? trackCount;

  /// 存在远端 ID 时才能进入专辑详情页；仅标题的专辑不可路由。
  bool get isDetailRoutable => remoteId != null;

  /// 逐字段比较两个专辑实体是否相等，歌手列表按顺序逐一比对。
  @override
  bool operator ==(Object other) =>
      other is Album &&
      other.id == id &&
      other.sourceCode == sourceCode &&
      other.remoteId == remoteId &&
      other.title == title &&
      _sameArtists(other.artists) &&
      other.coverUrl == coverUrl &&
      other.releaseDate == releaseDate &&
      other.trackCount == trackCount;

  /// 判断歌手引用列表与 [artists] 逐元素等长且相等。
  bool _sameArtists(List<ArtistRef> other) {
    if (other.length != artists.length) return false;
    for (var i = 0; i < artists.length; i++) {
      if (artists[i] != other[i]) return false;
    }
    return true;
  }

  /// 基于全部字段计算哈希（歌手列表用 [Object.hashAll]），与 [==] 一致。
  @override
  int get hashCode => Object.hash(
    id,
    sourceCode,
    remoteId,
    title,
    Object.hashAll(artists),
    coverUrl,
    releaseDate,
    trackCount,
  );
}
