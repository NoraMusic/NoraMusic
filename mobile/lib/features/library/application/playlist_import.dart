import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/library/application/collect_playlist.dart';

final playlistImportServiceProvider = Provider(
  (ref) => PlaylistImportService(ref.watch(musicCatalogRepositoryProvider)),
);

CatalogEntityKey parsePlaylistReference(String input, String source) {
  final raw = input.trim();
  if (raw.isEmpty || raw.length > 2048) {
    throw const FormatException('请输入有效的歌单 ID 或完整链接');
  }
  const hosts = {
    'kw': ['kuwo.cn'],
    'kg': ['kugou.com'],
    'tx': ['y.qq.com', 'qqmusic.qq.com'],
    'wy': ['music.163.com'],
    'mg': ['migu.cn'],
  };
  if (!hosts.containsKey(source)) {
    throw const FormatException('当前尚不支持该平台导入');
  }
  var id = raw;
  bool validId(String value) =>
      RegExp(r'^\d{1,100}$').hasMatch(value) ||
      (source == 'kg' && RegExp(r'^gcid_[A-Za-z0-9]{1,100}$').hasMatch(value));
  if (!validId(raw)) {
    final match = RegExp(r'https?://[^\s<>“”]+').firstMatch(raw);
    final uri = match == null ? null : Uri.tryParse(match.group(0)!);
    if (uri == null ||
        uri.userInfo.isNotEmpty ||
        !hosts[source]!.any(
          (host) => uri.host == host || uri.host.endsWith('.$host'),
        )) {
      throw const FormatException('链接与所选平台不符，或不是有效的公开歌单链接');
    }
    final fragment = Uri.tryParse(uri.fragment);
    if (RegExp(r'(^|/)(song|album|artist)(/|$)').hasMatch(uri.path) ||
        RegExp(r'(^|/)(song|album|artist)(/|$)')
            .hasMatch(fragment?.path ?? '')) {
      throw const FormatException('请提供歌单链接，而不是歌曲、专辑或歌手链接');
    }
    final query = {...uri.queryParameters, ...?fragment?.queryParameters};
    id = '';
    for (final key in ['disstid', 'specialid', 'playlistId', 'pid', 'id']) {
      if (query[key]?.isNotEmpty == true) {
        id = query[key]!;
        break;
      }
    }
    if (id.isEmpty) {
      id =
          RegExp(
            r'(?:playlist(?:_detail)?|playsquare|songlist|single)/(\d+|gcid_[A-Za-z0-9]+)',
          ).firstMatch(uri.path)?.group(1) ??
          '';
    }
  }
  if (!validId(id)) {
    throw const FormatException('未识别到歌单 ID；请使用完整歌单链接，暂不支持短链和分享码');
  }
  return CatalogEntityKey(
    source: SourceCode(source),
    remoteId: id,
    kind: CatalogEntityKind.playlist,
  );
}

class ImportedPlaylist {
  const ImportedPlaylist(this.key, this.playlist, this.tracks);
  final CatalogEntityKey key;
  final Playlist playlist;
  final List<Track> tracks;
  String get localId => collectedPlaylistId(key.source.value, key.remoteId);
}

class PlaylistImportService {
  PlaylistImportService(this.repository);
  final MusicCatalogRepository repository;

  Future<ImportedPlaylist> preview(
    String input,
    String source,
    RequestScope scope, {
    void Function(int count)? onProgress,
  }) async {
    final key = parsePlaylistReference(input, source);
    final lifetime = RequestLifetime(scope);
    final playlist = await lifetime.wait(
      repository.playlist(key, scope: scope),
    );
    final tracks = await collectPlaylistTracks(
      repository,
      key,
      scope,
      onProgress: onProgress ?? (_) {},
    );
    lifetime.check();
    if (tracks.isEmpty) throw const FormatException('歌单没有可导入的歌曲');
    return ImportedPlaylist(key, playlist, List.unmodifiable(tracks));
  }
}
