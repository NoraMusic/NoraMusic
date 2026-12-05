import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

/// 旧版曲库用 `import_unavailable:qs:<id>` 保存汽水歌曲。只在解析资源时
/// 恢复汽水键，曲库和播放队列仍可使用原键。
SongKey? qishuiPlaybackKey(SongKey key) {
  if (key.sourceCode == SourceCode.qs) return key;
  if (key.sourceCode.value != 'import_unavailable' ||
      !key.remoteSongId.startsWith('qs:')) {
    return null;
  }
  final id = key.remoteSongId.substring(3);
  return _qishuiId.hasMatch(id)
      ? SongKey(sourceCode: SourceCode.qs, remoteSongId: id)
      : null;
}

final _qishuiId = RegExp(r'^\d+$');

/// 汽水解析使用原始歌曲 ID；歌单和旧快照已有的公开信息足以构造 musicInfo，
/// 无需先搜索其他平台，也不把临时播放地址或平台凭据写入曲目。
Track withQishuiPlaybackMetadata(Track track) {
  final key = qishuiPlaybackKey(track.key);
  if (key == null ||
      (key == track.key &&
          track.providerPayload?.completeness ==
              PayloadCompleteness.complete)) {
    return track;
  }
  return Track(
    key: key,
    title: track.title,
    artists: track.artists,
    album: track.album,
    duration: track.duration,
    coverUrl: track.coverUrl,
    explicit: track.explicit,
    sourceLabel: track.sourceLabel,
    qualityHints: track.qualityHints,
    metadataVersion: track.metadataVersion,
    providerPayload: ProviderPayload(
      key: key,
      fetchedAt: track.updatedAt.toUtc(),
      completeness: PayloadCompleteness.complete,
      musicInfo: {
        'source': 'qs',
        'songmid': key.remoteSongId,
        'name': track.title,
        'singer': track.artists.map((artist) => artist.name).join(' / '),
        'meta': {
          'songId': key.remoteSongId,
          'albumName': track.album?.title ?? '',
          'albumId': track.album?.remoteId ?? '',
        },
      },
    ),
    importSource: track.importSource,
    createdAt: track.createdAt,
    updatedAt: track.updatedAt,
  );
}
