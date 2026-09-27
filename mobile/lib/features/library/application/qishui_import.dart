import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/library/application/playlist_reference.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

bool isUnavailableImport(Track track) =>
    track.key.sourceCode.value == 'import_unavailable';

final qishuiImportProvider = Provider((ref) {
  final client = CatalogHttpClient(
    scheduler: ref.watch(platformRequestSchedulerProvider),
    allowedHosts: {'api.qishui.com'},
  );
  ref.onDispose(client.close);
  return QishuiImportService(
    client: client,
    references: ref.watch(playlistReferenceResolverProvider),
    catalog: ref.watch(musicCatalogRepositoryProvider),
    verify: (track, scope) async {
      final lifetime = RequestLifetime(scope)..check();
      // Cancellation terminates the actual runtime call when the import expires.
      final cancellation = CancellationSignal();
      scope.cancellation.whenCancelled.then((_) => cancellation.cancel());
      try {
        await lifetime.wait(
          ref
              .read(trackResolverProvider)
              .resolve(track, cancellation: cancellation),
        );
        return true;
      } finally {
        cancellation.cancel();
      }
    },
  );
});

typedef QishuiImportResult = ({
  CatalogEntityKey key,
  Playlist playlist,
  List<Track> tracks,
});

/// Public metadata and explicit import-time matching, following NovaMusic.
/// This does not enable automatic playback source switching.
class QishuiImportService {
  QishuiImportService({
    required this.client,
    required this.references,
    required this.catalog,
    required this.verify,
  });
  final CatalogHttpClient client;
  final PlaylistReferenceResolver references;
  final MusicCatalogRepository catalog;
  final Future<bool> Function(Track, RequestScope) verify;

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
    final tracks = <Track>[];
    final matchedKeys = <SongKey>{};
    for (final original in originals.values) {
      lifetime.check();
      onStage?.call('正在匹配歌曲 ${tracks.length + 1} / ${originals.length}');
      final match = await _match(original, scope);
      tracks.add(
        match != null && matchedKeys.add(match.key) ? match : original,
      );
    }
    lifetime.check();
    return (
      key: key,
      playlist: playlist,
      tracks: List<Track>.unmodifiable(tracks),
    );
  }

  Future<Track?> _match(Track original, RequestScope scope) async {
    final lifetime = RequestLifetime(scope);
    for (final source in ['kw', 'kg', 'tx', 'wy', 'mg']) {
      lifetime.check();
      try {
        final result = await lifetime.wait(
          catalog.search(
            SearchRequest(
              query: '${original.title} ${original.artists.first.name}',
              source: SourceCode(source),
              pageSize: 8,
            ),
            scope: scope,
          ),
        );
        for (final candidate in rankQishuiMatches(original, result.tracks)) {
          lifetime.check();
          try {
            if (await lifetime.wait(verify(candidate, scope))) return candidate;
          } catch (_) {
            lifetime.check();
          }
        }
      } catch (_) {
        lifetime.check(); // Never convert cancellation/deadline to an unavailable song.
      }
    }
    return null;
  }
}

List<Track> rankQishuiMatches(Track original, List<Track> candidates) {
  String normalize(String value) => value.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]', unicode: true),
    '',
  );
  final artists = original.artists.map((a) => normalize(a.name)).toSet();
  final seen = <SongKey>{};
  var matches = candidates
      .where(
        (candidate) =>
            candidate.providerPayload != null &&
            normalize(candidate.title) == normalize(original.title) &&
            candidate.artists.any((a) => artists.contains(normalize(a.name))) &&
            (original.duration == null ||
                candidate.duration == null ||
                (candidate.duration! - original.duration!).inMilliseconds
                        .abs() <=
                    max(10000, original.duration!.inMilliseconds ~/ 20)) &&
            seen.add(candidate.key),
      )
      .toList();
  final timed = matches
      .where((t) => original.duration != null && t.duration != null)
      .toList();
  if (timed.isEmpty) return matches.length == 1 ? matches : [];
  matches = timed;
  int gap(Track t) => (t.duration! - original.duration!).inMilliseconds.abs();
  matches.sort((a, b) => gap(a).compareTo(gap(b)));
  if (matches.length > 1 && gap(matches[0]) == gap(matches[1])) return [];
  return matches;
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
  Uri? cover;
  if (info['url_cover'] case final Map image) {
    final urls = image['urls'];
    if (urls is List && urls.isNotEmpty && image['uri'] is String) {
      final candidate = Uri.tryParse(
        '${urls.first}${image['uri']}~tplv-b829550vbb-crop-center:720:720.jpg',
      );
      if (candidate != null &&
          {'http', 'https'}.contains(candidate.scheme) &&
          candidate.userInfo.isEmpty) {
        cover = candidate;
      }
    }
  }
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
    final album = track['album'] is Map
        ? (track['album'] as Map)['name']?.toString()
        : null;
    tracks.add(
      Track(
        key: SongKey(
          sourceCode: SourceCode('import_unavailable'),
          remoteSongId: 'qs:${requiredText(track['id'])}',
        ),
        title: requiredText(track['name']),
        artists: artists
            .map((a) => ArtistRef(name: requiredText(object(a)['name'])))
            .toList(),
        album: album == null || album.trim().isEmpty
            ? null
            : AlbumRef(title: album),
        duration: duration != null && duration > 0
            ? Duration(milliseconds: duration)
            : null,
        coverUrl: cover,
        sourceLabel: '汽水 · 未匹配',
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
