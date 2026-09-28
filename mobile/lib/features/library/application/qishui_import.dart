import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/library/application/playlist_reference.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

bool isUnavailableImport(Track track) =>
    track.key.sourceCode.value == 'import_unavailable' &&
    !track.requiresSourceMatching;

final qishuiImportProvider = Provider((ref) {
  final client = CatalogHttpClient(
    scheduler: ref.watch(platformRequestSchedulerProvider),
    allowedHosts: {'api.qishui.com'},
  );
  ref.onDispose(client.close);
  return QishuiImportService(
    client: client,
    references: ref.watch(playlistReferenceResolverProvider),
  );
});

typedef QishuiImportResult = ({
  CatalogEntityKey key,
  Playlist playlist,
  List<Track> tracks,
});

/// Import public metadata only. Resource matching belongs to playback.
class QishuiImportService {
  QishuiImportService({required this.client, required this.references});
  final CatalogHttpClient client;
  final PlaylistReferenceResolver references;

  Future<QishuiImportResult> preview(
    String input,
    RequestScope scope, {
    void Function(String)? onStage,
  }) async {
    final lifetime = RequestLifetime(scope)..check();
    final key = await lifetime.wait(references.resolve(input, 'qs', scope));
    var cursor = '0';
    final cursors = <String>{};
    final originals = <SongKey, Track>{};
    Playlist? playlist;
    int? expected;
    for (var page = 0; page < 100; page++) {
      lifetime.check();
      if (!cursors.add(cursor)) throw const FormatException('汽水歌单分页重复，请重试');
      final response = await client.get(
        Uri.https('api.qishui.com', '/luna/pc/playlist/detail', {
          'playlist_id': key.remoteId,
          'cursor': cursor,
          'cnt': '100',
          'aid': '386088',
          'device_platform': 'web',
          'channel': 'pc_web',
        }),
        platform: 'qs',
        scope: scope,
        attempts: HttpAttemptBudget(),
        headers: const {
          'Accept': 'application/json',
          'User-Agent': 'Mozilla/5.0',
        },
      );
      lifetime.check();
      final parsed = parseQishuiPage(response.body ?? '', key.remoteId);
      playlist ??= parsed.playlist;
      expected ??= parsed.total;
      if (expected != parsed.total) {
        throw const FormatException('汽水歌单内容已变化，请重新解析');
      }
      final before = originals.length;
      for (final track in parsed.tracks) {
        originals.putIfAbsent(track.key, () => track);
      }
      onStage?.call('已读取 ${originals.length} / $expected 首');
      if (originals.length > expected) {
        throw const FormatException('汽水歌单数量不一致，请重试');
      }
      if (originals.length == expected) break;
      if (originals.length == before || parsed.nextCursor.isEmpty) {
        throw const FormatException('汽水歌单未完整返回，请重试');
      }
      cursor = parsed.nextCursor;
    }
    if (playlist == null || originals.isEmpty || originals.length != expected) {
      throw const FormatException('汽水歌单为空或未能完整读取');
    }
    lifetime.check();
    return (
      key: key,
      playlist: playlist,
      tracks: List<Track>.unmodifiable(originals.values),
    );
  }
}

typedef QishuiPage = ({
  Playlist playlist,
  List<Track> tracks,
  int total,
  String nextCursor,
});

QishuiPage parseQishuiPage(String body, String id) {
  Map<String, dynamic> object(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('汽水歌单数据格式已变化');
    }
    return value;
  }

  String requiredText(Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) throw const FormatException('汽水歌曲信息不完整');
    return text;
  }

  final root = object(jsonDecode(body));
  final status = object(root['status_info']);
  if (status['status_code'] != null && '${status['status_code']}' != '0') {
    throw const FormatException('汽水歌单服务暂不可用，请重试');
  }
  final info = object(root['playlist']);
  if ('${info['id']}' != id) throw const FormatException('汽水歌单 ID 不一致');
  final total = int.tryParse('${info['count_tracks']}');
  if (total == null || total < 0 || total > 10000) {
    throw const FormatException('汽水歌单数量无效或超过一万首');
  }
  final cover = _qishuiCover(info['url_cover']);
  final now = DateTime.now().toUtc();
  final playlist = Playlist(
    id: id,
    kind: PlaylistKind.localImport,
    title: info['title']?.toString().trim().isNotEmpty == true
        ? info['title'].toString().trim()
        : '汽水歌单 $id',
    sourceCode: SourceCode('qs'),
    coverUrl: cover,
    createdAt: now,
    updatedAt: now,
  );
  final media = root['media_resources'];
  if (media is! List) throw const FormatException('汽水歌单曲目缺失');
  final tracks = <Track>[];
  for (final entry in media) {
    final item = object(entry);
    if (item['type'] != 'track') continue;
    final track = object(
      object(object(item['entity'])['track_wrapper'])['track'],
    );
    final artists = track['artists'];
    if (artists is! List || artists.isEmpty) {
      throw const FormatException('汽水歌曲缺少歌手');
    }
    final duration = int.tryParse('${track['duration']}');
    final album = track['album'];
    final albumTitle = album is Map ? album['name']?.toString() : null;
    final trackCover =
        _qishuiCover(track['url_cover']) ??
        (album is Map ? _qishuiCover(album['url_cover']) : null);
    tracks.add(
      Track(
        key: SongKey(
          sourceCode: SourceCode('qs'),
          remoteSongId: requiredText(track['id']),
        ),
        title: requiredText(track['name']),
        artists: artists
            .map((a) => ArtistRef(name: requiredText(object(a)['name'])))
            .toList(),
        album: albumTitle == null || albumTitle.trim().isEmpty
            ? null
            : AlbumRef(title: albumTitle),
        duration: duration != null && duration > 0
            ? Duration(milliseconds: duration)
            : null,
        coverUrl: trackCover,
        sourceLabel: '汽水',
        importSource: SourceCode('qs'),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }
  return (
    playlist: playlist,
    tracks: tracks,
    total: total,
    nextCursor: root['next_cursor']?.toString() ?? '',
  );
}

Uri? _qishuiCover(Object? value) {
  if (value case {'urls': final List urls}) {
    final imageId = value['uri'];
    for (final raw in urls) {
      if (raw is! String) continue;
      try {
        var uri = Uri.parse(raw.trim());
        if (uri.host.isEmpty) continue;
        if (uri.path.isEmpty || uri.path.endsWith('/')) {
          if (imageId is! String || imageId.trim().isEmpty) continue;
          // Some responses provide a CDN base plus an image ID, others a URL.
          final path = imageId.trim();
          uri = uri.resolve(
            path.contains('~')
                ? path
                : '$path~tplv-b829550vbb-crop-center:720:720.jpg',
          );
        }
        return validatePublicCatalogUri(uri, 'qishui cover');
      } on FormatException {
        continue;
      }
    }
  }
  return null;
}
