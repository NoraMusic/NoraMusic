import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/features/library/application/audio_file_format.dart';
import 'package:noramusic/features/library/application/cover_artwork.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';
import 'package:path/path.dart' as p;

export 'cover_artwork.dart'
    show
        coverMimeType,
        hasCoverMinimumDimension,
        isWebpCoverBytes,
        minimumEmbeddedCoverDimension;

/// 元数据阶段的结果：未成功写入的项目原因（用于稍后重试）与新文件校验和。
final class MetadataOutcome {
  /// 构造元数据结果；两者皆空表示该阶段完整成功。
  const MetadataOutcome({this.pendingReason, this.checksum});
  final String? pendingReason;
  final String? checksum;
}

/// 下载完成后为音频文件写入元数据（资料、封面、歌词、标签）的服务契约。
abstract interface class DownloadMetadataService {
  /// 对位于 [path] 的音频按 [rules] 处理元数据，返回待重试原因与校验和。
  Future<MetadataOutcome> process(
    Track track,
    String path,
    DownloadRules rules,
    ServiceCall call, {
    LyricsDocument? cachedLyrics,
  });
}

/// 把标题/艺人/专辑/歌词/封面写入音频文件标签的抽象写入器。
abstract interface class DownloadTagWriter {
  /// 就地写入指定文件的标签；各字段可空，缺失项保持不动。
  Future<void> write(
    File file, {
    String? title,
    String? artist,
    String? album,
    String? lyrics,
    Uint8List? cover,
    String? coverMime,
  });
}

/// 通过 Android 原生通道写标签的实现，写入后会回读验证标签确实落盘。
final class AndroidDownloadTagWriter implements DownloadTagWriter {
  /// 无状态写入器，可安全共享。
  const AndroidDownloadTagWriter();
  static const _channel = MethodChannel('noramusic/download_tags');

  /// 调用原生 write 方法并附带 60 秒截止时间；原生侧验证失败时抛错。
  @override
  Future<void> write(
    File file, {
    String? title,
    String? artist,
    String? album,
    String? lyrics,
    Uint8List? cover,
    String? coverMime,
  }) async {
    final written = await _channel.invokeMethod<bool>('write', {
      'path': file.path,
      'deadline': DateTime.now().millisecondsSinceEpoch + 60000,
      'title': title,
      'artist': artist,
      'album': album,
      'lyrics': lyrics,
      'cover': cover,
      'coverMime': coverMime,
    });
    if (written != true) throw StateError('Audio tags not verified');
  }
}

/// 元数据服务的全局 provider：装配资料/歌词/封面加载器与原生标签写入器。
final downloadMetadataServiceProvider = Provider<DownloadMetadataService>((
  ref,
) {
  final catalog = ref.watch(musicCatalogRepositoryProvider);
  final cache = ref.watch(platformCacheRepositoryProvider);
  final scheduler = ref.watch(platformRequestSchedulerProvider);
  final minimumCoverDimension = isIOS
      ? minimumIosLocalCoverDimension
      : minimumEmbeddedCoverDimension;
  return FileDownloadMetadataService(
    loadDetails: (track, scope) =>
        catalog.trackDetails(track.key, scope: scope),
    loadLyrics: (track, scope) async =>
        await ref
            .read(audioFileCacheProvider)
            .cachedLyrics(track.key)
            .catchError((Object _) => null) ??
        await catalog.lyrics(track, scope: scope),
    loadCover: (track, scope) async {
      CoverResource? resource;
      try {
        resource = await catalog.cover(track, scope: scope);
      } catch (_) {
        // 多数来源不提供独立的封面接口，其内联 URL 在升级缩略图规格后仍可用。
        if (scope.isCancelled) rethrow;
      }
      for (final uri in downloadCoverUris(track, resource?.uri)) {
        try {
          final identity = CacheIdentity(
            platform: track.key.sourceCode.value,
            // 内嵌封面最低质量标准变化时必须递增此版本号，
            // 确保旧的小尺寸缩略图不会被图片缓存复用。
            adapterVersion: '3',
            resourceType: 'coverImage',
            parameters: {'url': uri.toString()},
            varyFingerprint: CatalogNetworkImage.userAgent,
          );
          final snapshot = await cache.get(
            identity,
            scope: scope,
            validate: (body) => decodeDownloadCover(
              body,
              minimumDimension: minimumCoverDimension,
            ),
            load: (conditional, shared) async {
              final client = CatalogHttpClient(
                scheduler: scheduler,
                allowedHosts: {uri.host},
              );
              try {
                return await client.get(
                  uri,
                  platform: track.key.sourceCode.value,
                  scope: shared,
                  attempts: HttpAttemptBudget(),
                  headers: {
                    'user-agent': CatalogNetworkImage.userAgent,
                    ...conditional,
                  },
                  priority: RequestPriority.metadata,
                  decodeBody: base64Encode,
                );
              } finally {
                client.close();
              }
            },
          );
          final entry = snapshot.entry;
          if (entry == null) continue;
          return decodeDownloadCover(
            entry.body,
            minimumDimension: minimumCoverDimension,
          );
        } catch (_) {
          if (scope.isCancelled) rethrow;
        }
      }
      return null;
    },
    writer: isIOS ? null : const AndroidDownloadTagWriter(),
  );
});

/// 加载歌曲详情的函数签名。
typedef MetadataTrackLoader = Future<Track> Function(Track, RequestScope);
/// 加载歌词文档的函数签名。
typedef MetadataLyricsLoader = Future<LyricsDocument?> Function(
  Track,
  RequestScope,
);
/// 加载封面字节的函数签名。
typedef MetadataCoverLoader = Future<Uint8List?> Function(Track, RequestScope);

/// 基于文件的元数据写入实现：逐项独立请求、临时文件写入、验证后原子替换。
final class FileDownloadMetadataService implements DownloadMetadataService {
  /// 注入资料/歌词/封面加载器与标签写入器，保持本类可测试。
  const FileDownloadMetadataService({
    required this.loadDetails,
    required this.loadLyrics,
    required this.loadCover,
    required this.writer,
  });

  final MetadataTrackLoader loadDetails;
  final MetadataLyricsLoader loadLyrics;
  final MetadataCoverLoader loadCover;
  final DownloadTagWriter? writer;

  /// 按规则处理已下载音频的元数据，返回未完成项与替换后的校验和。
  ///
  /// 各元数据项相互独立：单项请求失败只记入待重试原因，不阻断其余写入；
  /// 全部标签先写入临时文件，验证容器与校验和后才原子替换原文件。
  @override
  Future<MetadataOutcome> process(
    Track track,
    String path,
    DownloadRules rules,
    ServiceCall call, {
    LyricsDocument? cachedLyrics,
  }) async {
    if (!rules.needsMetadata) return const MetadataOutcome();
    final writer = this.writer;
    if (writer == null) {
      // iOS keeps catalog metadata in the record, with artwork and timed lyrics beside the audio.
      rules = rules.copyWith(
        basic: false,
        lyrics: false,
        separateLrc: rules.lyrics || rules.separateLrc,
        lyricFormat: '标准LRC歌词',
      );
    }
    final cancellation = CancellationSignal();
    unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
    RequestScope scope(String purpose) => RequestScope(
      requestId: 'download-metadata-$purpose-${track.key}',
      generation: 0,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 25)),
      cancellation: cancellation,
      forceRefresh: rules.cover && (purpose == 'details' || purpose == 'cover'),
      priority: RequestPriority.metadata,
    );
    final missing = <String>[];
    var details = track;
    // 最近播放条目持久化的是目录快照，往往已带专辑名和缩略图 URL，
    // 过去会因此完全跳过详情请求。只要需要嵌入封面就强制刷新详情，
    // 让封面加载器能看到来源给出的规范高清图 URL，而不是盲用过期缩略图。
    final requiresBasicDetails = rules.basic && track.album == null;
    if (requiresBasicDetails || rules.cover) {
      try {
        final fresh = await call.wait(
          loadDetails(
            track,
            scope('details'),
          ).timeout(const Duration(seconds: 25)),
        );
        if (fresh.key == track.key) details = fresh;
      } on ServiceFailure {
        // 元数据各项相互独立：详情接口暂时失败不应阻止封面和歌词写入，
        // 保留原快照作为可用的最佳数据源。
        if (cancellation.isCancelled) rethrow;
        missing.add('歌曲资料');
      } catch (_) {
        if (rules.basic && track.album == null) {
          missing.add('歌曲资料');
        }
      }
    }
    call.check();
    String? title;
    String? artist;
    String? album;
    if (rules.basic) {
      title = details.title;
      artist = details.artists
          .where((value) => value != ArtistRef.unknown)
          .map((value) => value.name)
          .join(', ');
      album = details.album?.title;
      if (artist.isEmpty) missing.add('艺人');
      if (album == null || album.isEmpty) missing.add('专辑');
    }
    Uint8List? cover;
    if (rules.cover) {
      try {
        final coverScope = scope('cover');
        cover = await call.wait(
          loadCover(details, coverScope).timeout(const Duration(seconds: 25)),
        );
        // 详情接口可能把任务原有的高清 URL 换成来源缩略图。用任务持久化的
        // 原快照重试一次，防止低清详情封面掩盖掉本可成功的下载封面。
        if (cover == null &&
            details.coverUrl != track.coverUrl &&
            track.coverUrl != null) {
          cover = await call.wait(
            loadCover(track, coverScope).timeout(const Duration(seconds: 25)),
          );
        }
        if (cover == null ||
            cover.isEmpty ||
            cover.length > maximumDownloadCoverBytes) {
          cover = null;
          missing.add('封面');
        }
      } on ServiceFailure {
        // 封面接口暂时不可用时尽力而为：保留音频和歌词可用，记入待重试。
        if (cancellation.isCancelled) rethrow;
        missing.add('封面');
      } catch (_) {
        missing.add('封面');
      }
    }
    String? lrc;
    if (rules.lyrics || rules.separateLrc) {
      try {
        final transferredLyrics =
            cachedLyrics != null &&
                cachedLyrics.trackKey == details.key &&
                cachedLyrics.lines.isNotEmpty
            ? cachedLyrics
            : null;
        final document =
            transferredLyrics ??
            await call.wait(
              loadLyrics(
                details,
                scope('lyrics'),
              ).timeout(const Duration(seconds: 25)),
            );
        if (document == null || document.lines.isEmpty) {
          missing.add('歌词');
        } else {
          lrc = encodeLrc(document);
          if (rules.lyricFormat == '逐字歌词') {
            missing.add('逐字歌词（已保存标准LRC歌词）');
          }
        }
      } on ServiceFailure {
        // 歌词接口暂时不可用时，保持封面与基础标签可用；
        // 待重试原因会让任务后续重跑这一步。
        if (cancellation.isCancelled) rethrow;
        missing.add('歌词');
      } catch (_) {
        missing.add('歌词');
      }
    }
    call.check();
    final source = File(path);
    if (!await source.exists()) {
      throw FileSystemException('Audio file missing', path);
    }
    final extension = p.extension(path).toLowerCase();
    final writeTags =
        title != null ||
        (artist?.isNotEmpty ?? false) ||
        (album?.isNotEmpty ?? false) ||
        cover != null ||
        (rules.lyrics && lrc != null);
    String? checksum;
    if (writer != null && writeTags) {
      if (!{'.mp3', '.flac', '.m4a'}.contains(extension)) {
        missing.add('此音频格式的标签写入');
      } else {
        final temp = File(
          '$path.tag-${DateTime.now().microsecondsSinceEpoch}$extension',
        );
        try {
          await source.copy(temp.path);
          call.check();
          await call.wait(
            writer
                .write(
                  temp,
                  title: title,
                  artist: artist?.isEmpty == true ? null : artist,
                  album: album,
                  lyrics: rules.lyrics ? lrc : null,
                  cover: cover,
                  coverMime: cover == null ? null : coverMimeType(cover),
                )
                .timeout(const Duration(seconds: 65)),
          );
          call.check();
          final handle = await temp.open();
          try {
            audioExtension(await handle.read(16));
          } finally {
            await handle.close();
          }
          checksum = (await call.wait(sha256.bind(temp.openRead()).first))
              .toString();
          call.check();
          await _replaceTaggedFile(temp, source);
        } finally {
          if (await temp.exists()) await temp.delete();
        }
      }
    }
    if (writer == null && cover != null) {
      final target = File(downloadedCoverPath(path));
      final temp = File(
        '${target.path}.part-${DateTime.now().microsecondsSinceEpoch}',
      );
      try {
        await temp.writeAsBytes(cover, flush: true);
        final audioExists = await source.exists();
        call.check();
        if (audioExists) {
          await temp.rename(target.path);
          if (!await source.exists()) await target.delete();
        }
      } on FileSystemException {
        missing.add('封面文件');
      } finally {
        if (await temp.exists()) await temp.delete();
      }
    }
    if (rules.separateLrc && lrc != null) {
      final target = File(p.setExtension(path, '.lrc'));
      final temp = File(
        '${target.path}.part-${DateTime.now().microsecondsSinceEpoch}',
      );
      try {
        await temp.writeAsString(lrc, flush: true);
        call.check();
        await _replaceTaggedFile(temp, target);
      } finally {
        if (await temp.exists()) await temp.delete();
      }
    }
    cancellation.cancel();
    return MetadataOutcome(
      pendingReason: missing.isEmpty ? null : missing.toSet().join('、'),
      checksum: checksum,
    );
  }
}

/// 在临时副本完整写入并验证后替换已发布的下载文件。
/// Android 上通常是原子性 POSIX rename，但部分厂商文件系统拒绝重命名覆盖
/// 已存在路径；此时仅删除已通过验证的原文件后重试 rename。
/// 在上述标签与校验和验证通过之前，绝不触碰原文件。
Future<void> _replaceTaggedFile(File temp, File source) async {
  try {
    await temp.rename(source.path);
    return;
  } on FileSystemException {
    if (!await temp.exists() && await source.exists()) return;
    if (!await source.exists()) rethrow;
    await source.delete();
    await temp.rename(source.path);
  }
}

/// 把歌词文档编码为标准 LRC 文本（每行 [mm:ss.xx] 时间戳）。
String encodeLrc(LyricsDocument lyrics) {
  String stamp(Duration value) {
    final hundredths = value.inMilliseconds ~/ 10;
    final minutes = hundredths ~/ 6000;
    final seconds = hundredths % 6000 ~/ 100;
    return '[${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}.${(hundredths % 100).toString().padLeft(2, '0')}]';
  }

  return '${lyrics.lines.map((line) => '${stamp(line.start)}${line.text}').join('\n')}\n';
}

/// 复用缓存图片前先做校验，让不达标的旧缩略图被驱逐重取，
/// 而不是永远作为一张不可用的“新鲜”封面留着。
Uint8List decodeDownloadCover(
  String body, {
  int minimumDimension = minimumEmbeddedCoverDimension,
}) {
  final bytes = base64Decode(body);
  if (!isDownloadCoverBytes(bytes) ||
      !hasCoverMinimumDimension(
        bytes,
        minimum: minimumDimension,
      )) {
    throw const FormatException('Download cover is below the minimum size');
  }
  return bytes;
}

/// 返回适合嵌入下载文件的候选封面 URL（按优先级排序、已去重）。
///
/// 搜索与歌单接口通常只给小缩略图，而独立封面接口可能返回专用大图。
/// 两条路径都保留，但先升级已知缩略图 URL 规格，再回退到原始内联 URL。
List<Uri> downloadCoverUris(Track track, Uri? resourceUri) {
  final result = <Uri>[];
  void add(Uri? value) {
    if (value != null && !result.contains(value)) result.add(value);
  }

  // 独立封面接口也可能返回与曲目载荷相同的缩略图 URL。先把所有来源 URL
  // 升级为高清规格再尝试原始形式，避免低清图仅因出现更早而抢占成功。
  add(upgradeDownloadCoverUri(resourceUri));
  add(resourceUri);
  add(upgradeDownloadCoverUri(track.coverUrl));
  add(track.coverUrl);
  return List.unmodifiable(result);
}

/// 把已知来源的缩略图封面 URL 升级为高清规格；未知域名原样返回。
Uri? upgradeDownloadCoverUri(Uri? uri) {
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  if (host == 'y.gtimg.cn' || host.endsWith('.gtimg.cn')) {
    final path = uri.path.replaceFirst(
      RegExp(r'T002R\d+x\d+M000', caseSensitive: false),
      'T002R800x800M000',
    );
    return uri.replace(path: path);
  }
  if (host == 'music.126.net' || host.endsWith('.music.126.net')) {
    return uri.replace(
      scheme: 'https',
      queryParameters: {...uri.queryParameters, 'param': '1000y1000'},
    );
  }
  if (host == 'imge.kugou.com') {
    final path = uri.path.replaceFirst(
      RegExp(r'/(?:100|200|300|400|500|800)(?=/)'),
      '/800',
    );
    return uri.replace(path: path);
  }
  return CatalogCoverParser.kuwoOriginalCoverUri(uri) ?? uri;
}

/// 判断字节流是否为可嵌入的封面图片（JPEG/PNG/WebP）且不超 5MB 上限。
bool isDownloadCoverBytes(Uint8List bytes) {
  final jpeg =
      bytes.length > 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff;
  final png =
      bytes.length > 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47;
  return bytes.length <= maximumDownloadCoverBytes &&
      (jpeg || png || isWebpCoverBytes(bytes));
}
