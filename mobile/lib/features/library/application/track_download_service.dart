import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/features/library/application/audio_file_format.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/sources/application/source_switch_providers.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:path/path.dart' as p;

/// 加载歌曲详情的函数签名。
typedef DownloadTrackLoader = Future<Track> Function(Track, RequestScope);

/// 为曲目解析可播放资源 URL 的函数签名，可指定期望清晰度上限。
typedef DownloadUrlResolver = Future<ResolvedTrackUrl> Function(
  Track, {
  AudioQuality? preferred,
  CancellationSignal? cancellation,
});

/// 显式下载服务的契约：把曲目音频完整落盘为本地资产。
abstract interface class TrackDownloadService {
  /// 下载 [track] 到本地目录；[quality] 为清晰度上限，进度经 [onProgress] 上报。
  Future<TrackDownloadResult> download(
    Track track,
    ServiceCall call, {
    DownloadRules rules = const DownloadRules(),
    DateTime? createdAt,
    AudioQuality? quality,
    required void Function(int received, int total) onProgress,
  });
}

/// 一次下载的结果：发布后的文件路径、实际使用的资源曲目与清晰度。
final class TrackDownloadResult {
  /// 构造下载结果。
  const TrackDownloadResult({
    required this.path,
    required this.resourceTrack,
    required this.quality,
    this.cachedLyrics,
  });
  final String path;
  final Track resourceTrack;
  final String quality;

  /// 转存音频缓存时带入歌词，供下载标签阶段保存。
  final LyricsDocument? cachedLyrics;
}

/// 下载服务的全局 provider，装配目录仓库、解析器、输出目录与来源切换协调器。
final trackDownloadServiceProvider = Provider<TrackDownloadService>((ref) {
  final demoResolver = isIOS ? ref.watch(demoPlaybackResolverProvider) : null;
  final coordinator = ref.watch(sourceSwitchCoordinatorProvider);
  final service = FileTrackDownloadService(
    loadTrack: (track, scope) => ref
        .read(musicCatalogRepositoryProvider)
        .trackDetails(track.key, scope: scope),
    resolveUrl: (track, {preferred, cancellation}) {
      if (demoResolver != null && track.key.sourceCode == SourceCode.demo) {
        return demoResolver.resolve(
          track,
          preferred: preferred,
          cancellation: cancellation,
        );
      }
      return coordinator.resolver.reResolve(
        track,
        preferred: preferred,
        cancellation: cancellation,
      );
    },
    directory: ref.watch(localAudioDirectoriesProvider).downloads,
    coordinator: coordinator,
    allowSwitch: () => ref.read(settingsProvider).autoSourceSwitchEnabled,
    audioCache: ref.watch(audioFileCacheProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

bool canDownloadTrack(Track track) {
  final source = track.key.sourceCode;
  return source != SourceCode.local &&
      (!isIOS || source != SourceCode.demo || iosMockCatalogEnabled);
}

/// 显式下载到私有资产目录发布文件，只复用经过独立验证的播放缓存条目。
/// 完成的资产不持久化任何 URL 和平台凭据。
class FileTrackDownloadService implements TrackDownloadService {
  /// 注入详情加载、URL 解析与输出目录；[http] 关闭跟随重定向，
  /// 由下载流程自行校验每一跳的目标地址。
  FileTrackDownloadService({
    required this.loadTrack,
    required this.resolveUrl,
    required this.directory,
    this.coordinator,
    this.allowSwitch,
    this.audioCache,
    Dio? http,
  }) : http =
           http ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 30),
               followRedirects: false,
               validateStatus: (status) => status != null && status < 400,
             ),
           );

  final DownloadTrackLoader loadTrack;
  final DownloadUrlResolver resolveUrl;
  final Future<Directory> Function() directory;
  final Dio http;
  final SourceSwitchCoordinator? coordinator;
  final bool Function()? allowSwitch;
  final AudioFileCache? audioCache;
  static const maxBytes = 512 * 1024 * 1024;

  /// 释放底层 HTTP 客户端。
  void dispose() => http.close(force: true);

  /// 下载曲目：优先尝试用户指定的音质，自动档从最高可用音质开始。
  @override
  Future<TrackDownloadResult> download(
    Track track,
    ServiceCall call, {
    DownloadRules rules = const DownloadRules(),
    DateTime? createdAt,
    AudioQuality? quality,
    required void Function(int received, int total) onProgress,
  }) async {
    final ceiling = quality ?? AudioQuality.hires;
    final isDemo = track.key.sourceCode == SourceCode.demo;
    // 切源会话可能因解析失败清除匹配记录。保留已有匹配供离线回退使用。
    final matchingTracks = [?coordinator?.matches.get(track)];
    if (!isDemo) {
      final cached = await _fromCache(
        track,
        call,
        rules,
        createdAt,
        ceiling,
        minimumQuality: TrackResolver.qualityStrings[ceiling]!,
        matchingTracks: matchingTracks,
      );
      if (cached != null) return cached;
    }
    try {
      return await _downloadFromSource(
        track,
        call,
        rules: rules,
        createdAt: createdAt,
        ceiling: ceiling,
        onProgress: onProgress,
      );
    } catch (error) {
      call.check();
      final canUseCache =
          _canSwitchDownloadSource(error) ||
          (error is ServiceFailure && error.code == 'TIMEOUT');
      if (isDemo || !canUseCache || isResolutionCancelled(error)) rethrow;
      final cached = await _fromCache(
        track,
        call,
        rules,
        createdAt,
        ceiling,
        matchingTracks: matchingTracks,
      );
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<TrackDownloadResult> _downloadFromSource(
    Track track,
    ServiceCall call, {
    required DownloadRules rules,
    DateTime? createdAt,
    required AudioQuality ceiling,
    required void Function(int received, int total) onProgress,
  }) async {
    final coordinator = this.coordinator;
    if (coordinator == null || track.key.sourceCode == SourceCode.demo) {
      return _downloadDirect(
        track,
        call,
        rules: rules,
        createdAt: createdAt,
        ceiling: ceiling,
        onProgress: onProgress,
      );
    }
    final cancellation = CancellationSignal();
    unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
    var remainingTransfer = const Duration(minutes: 5);
    final session = coordinator.session(
      track,
      allowSwitch: allowSwitch?.call() ?? false,
      cancellation: cancellation,
      preferred: ceiling,
    );
    try {
      return await session.run<TrackDownloadResult>(
        (resource, scope) async {
          call.check();
          if (remainingTransfer <= Duration.zero) {
            throw const ServiceFailure('TIMEOUT');
          }
          final transfer = ServiceCall(timeout: remainingTransfer);
          unawaited(call.token.whenCancel.then((_) => transfer.cancel()));
          unawaited(
            scope.cancellation.whenCancelled.then((_) => transfer.cancel()),
          );
          final elapsed = Stopwatch()..start();
          try {
            return await transfer.wait(
              _downloadWithFallback(
                track,
                transfer,
                rules: rules,
                createdAt: createdAt,
                ceiling: ceiling,
                onProgress: onProgress,
                resource: resource,
                cancellation: scope.cancellation,
              ),
            );
          } finally {
            remainingTransfer -= elapsed.elapsed;
            transfer.cancel();
          }
        },
        consumeWithinBudget: false,
        canFallback: _canSwitchDownloadSource,
      );
    } finally {
      cancellation.cancel();
    }
  }

  // 尝试把已独立验证的播放缓存直接提升为下载资产，命中则免去重新传输。
  Future<TrackDownloadResult?> _fromCache(
    Track track,
    ServiceCall call,
    DownloadRules rules,
    DateTime? createdAt,
    AudioQuality ceiling, {
    String? minimumQuality,
    required List<Track> matchingTracks,
  }) async {
    final cache = audioCache;
    if (cache == null) return null;
    call.check();
    final transferred = await cache.transferToDownload(
      track,
      ceiling,
      await directory(),
      minimumQuality: minimumQuality,
      matchingTracks: matchingTracks,
      check: call.check,
    );
    if (transferred == null) return null;
    try {
      var namedTrack = transferred.resourceTrack;
      if (rules.namePattern.contains('%a') && namedTrack.album == null) {
        final cancellation = CancellationSignal();
        unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
        try {
          final scope = RequestScope(
            requestId: 'download-cache-details-${namedTrack.key}',
            generation: 0,
            deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
            cancellation: cancellation,
          );
          final details = await call.wait(
            loadTrack(namedTrack, scope).timeout(const Duration(seconds: 12)),
          );
          if (details.key == namedTrack.key) {
            // 详情接口可能丢失封面（以及歌词所需的平台载荷），
            // 而缓存资源里本来带着这些数据。以已验证的缓存元数据
            // 作为兜底，避免把一次成功的缓存提升变成模糊或无歌词的下载。
            namedTrack = _mergeDownloadMetadata(namedTrack, details);
          }
        } on ServiceFailure {
          rethrow;
        } catch (_) {
          // 专辑详情缺失不应丢弃有效的缓存音频。
        } finally {
          cancellation.cancel();
        }
      }
      call.check();
      final result = await _publish(
        transferred.file,
        track: namedTrack,
        source: transferred.source,
        quality: transferred.quality,
        rules: rules,
        createdAt: createdAt,
        call: call,
        cachedLyrics: transferred.lyrics,
      );
      try {
        await transferred.commit();
      } catch (_) {
        await File(result.path).delete();
        rethrow;
      }
      return result;
    } finally {
      if (await transferred.file.exists()) await transferred.file.delete();
    }
  }

  /// 合并缓存元数据与详情结果：详情字段优先，缺失时回退到已验证的缓存值。
  Track _mergeDownloadMetadata(Track cached, Track details) => Track(
    key: details.key,
    title: details.title,
    artists: details.artists,
    album: details.album ?? cached.album,
    duration: details.duration ?? cached.duration,
    coverUrl: details.coverUrl ?? cached.coverUrl,
    explicit: details.explicit,
    sourceLabel: details.sourceLabel,
    qualityHints: details.qualityHints,
    metadataVersion: details.metadataVersion,
    providerPayload: details.providerPayload ?? cached.providerPayload,
    importSource: details.importSource ?? cached.importSource,
    createdAt: details.createdAt,
    updatedAt: details.updatedAt,
  );

  /// 传输失败时逐级降质重试：仅当来源声明支持更低清晰度、
  /// 且重新解析出的质量确实严格更低时才降级，否则原样抛出。
  Future<TrackDownloadResult> _downloadWithFallback(
    Track track,
    ServiceCall call, {
    required DownloadRules rules,
    DateTime? createdAt,
    required AudioQuality ceiling,
    required void Function(int received, int total) onProgress,
    required ResolvedTrackResource resource,
    required CancellationSignal cancellation,
  }) async {
    var current = resource;
    while (true) {
      try {
        return await _downloadDirect(
          track,
          call,
          rules: rules,
          createdAt: createdAt,
          ceiling: ceiling,
          onProgress: onProgress,
          resource: current,
        );
      } catch (error) {
        call.check();
        if (!_canRetryDownloadTransfer(error)) rethrow;
        final declared =
            coordinator
                ?.resolver
                .runtime
                .active
                .capabilities[current.resolvedUrl.platform]
                ?.qualities ??
            const <String>{};
        final lower = TrackResolver.nextLowerQuality(
          current.resolvedUrl.quality,
          declared,
        );
        if (lower == null) rethrow;
        final resolved = await call.wait(
          resolveUrl(
            current.resourceTrack,
            preferred: lower,
            cancellation: cancellation,
          ),
        );
        if (TrackResolver.qualityRank(resolved.quality) >=
            TrackResolver.qualityRank(current.resolvedUrl.quality)) {
          rethrow;
        }
        current = ResolvedTrackResource(
          originalTrack: track,
          resourceTrack: current.resourceTrack,
          resolvedUrl: resolved,
        );
      }
    }
  }

  /// 发布临时文件：识别真实容器格式，按命名规则独占创建目标文件名，
  /// 冲突时追加序号重试（最多 1000 次），成功改名后返回最终结果。
  Future<TrackDownloadResult> _publish(
    File temporary, {
    required Track track,
    required String source,
    required String quality,
    required DownloadRules rules,
    required DateTime? createdAt,
    required ServiceCall call,
    LyricsDocument? cachedLyrics,
  }) async {
    final handle = await temporary.open();
    late List<int> header;
    try {
      header = await handle.read(16);
    } finally {
      await handle.close();
    }
    final extension = audioExtension(header);
    final name = renderDownloadName(
      rules.namePattern,
      track,
      source: source,
      quality: quality,
      date: createdAt ?? DateTime.now(),
    );
    final dir = await directory();
    for (var attempt = 0; attempt < 1000; attempt++) {
      call.check();
      final suffix = attempt == 0 ? '' : ' ($attempt)';
      final target = File(p.join(dir.path, '$name$suffix.$extension'));
      try {
        await target.create(exclusive: true);
      } on PathExistsException {
        continue;
      }
      var published = false;
      try {
        call.check();
        await temporary.rename(target.path);
        published = true;
        call.check();
        return TrackDownloadResult(
          path: target.path,
          resourceTrack: track,
          quality: quality,
          cachedLyrics: cachedLyrics,
        );
      } catch (_) {
        if (await target.exists() && (published || await target.length() == 0)) {
          await target.delete();
        }
        rethrow;
      }
    }
    throw const FileSystemException('No available download name');
  }

  /// 直接网络下载：补齐详情、解析 URL、手动跟随重定向、限量流式写盘，
  /// 完整校验（大小、长度、容器、哈希）后才发布；失败时清理临时文件。
  Future<TrackDownloadResult> _downloadDirect(
    Track track,
    ServiceCall call, {
    required DownloadRules rules,
    DateTime? createdAt,
    required AudioQuality ceiling,
    required void Function(int received, int total) onProgress,
    ResolvedTrackResource? resource,
  }) async {
    final cancellation = CancellationSignal();
    unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
    File? temporary;
    try {
      var playable = resource?.resourceTrack ?? track;
      if (resource == null && track.providerPayload == null) {
        playable = await call.wait(
          loadTrack(
            track,
            RequestScope(
              requestId: 'download-${track.key}',
              generation: 0,
              deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
              cancellation: cancellation,
            ),
          ).timeout(const Duration(seconds: 12)),
        );
      } else if (rules.namePattern.contains('%a') && playable.album == null) {
        try {
          playable = await call.wait(
            loadTrack(
              playable,
              RequestScope(
                requestId: 'download-details-${track.key}',
                generation: 0,
                deadline: DateTime.now().toUtc().add(
                  const Duration(seconds: 12),
                ),
                cancellation: cancellation,
              ),
            ).timeout(const Duration(seconds: 12)),
          );
        } on ServiceFailure {
          rethrow;
        } catch (_) {
          // 文件名元数据缺失不应阻止一次可播放的下载。
          playable = resource?.resourceTrack ?? track;
        }
      }
      final resolved =
          resource?.resolvedUrl ??
          await call.wait<ResolvedTrackUrl>(
            resolveUrl(
              playable,
              preferred: ceiling,
              cancellation: cancellation,
            ).timeout(const Duration(seconds: 20)),
          );
      if (track.key.sourceCode != SourceCode.demo) {
        // 音源已确认当前可用档位，可以复用同档或更高的缓存。
        final cached = await _fromCache(
          track,
          call,
          rules,
          createdAt,
          ceiling,
          minimumQuality: resolved.quality,
          matchingTracks: [?coordinator?.matches.get(track), playable],
        );
        if (cached != null) return cached;
      }
      call.check();
      final dir = await directory();
      call.check();
      await dir.create(recursive: true);
      final key = sha256.convert(utf8.encode(track.key.toString())).toString();
      temporary = File(
        '${dir.path}/$key-${DateTime.now().microsecondsSinceEpoch}.part',
      );
      final uri = Uri.parse(resolved.url);
      final (bytes, total) =
          resolved.platform == SourceCode.demo && uri.isScheme('file')
          ? await _demoBytes(File.fromUri(uri), call)
          : await _httpBytes(uri, call);
      final sink = temporary.openWrite();
      var received = 0;
      try {
        await sink.addStream(
          bytes.map((chunk) {
            call.check();
            received += chunk.length;
            if (received > maxBytes) {
              throw const FormatException('Audio asset too large');
            }
            onProgress(received, total);
            return chunk;
          }),
        );
        await sink.flush();
      } catch (_) {
        try {
          await sink.close();
        } catch (_) {
          // 若关闭失败流连带弄坏了 sink，保留原始传输错误而不是关闭错误。
        }
        rethrow;
      }
      await sink.close();
      call.check();
      if (received == 0 || (total >= 0 && received != total)) {
        throw const FormatException('Incomplete audio asset');
      }
      // 发布前先全量哈希验证：错误页和残缺文件都不会出现在下载目录里。
      await call.wait(sha256.bind(temporary.openRead()).first);
      call.check();
      return await _publish(
        temporary,
        track: playable,
        source: resolved.platform.value,
        quality: resolved.quality,
        rules: rules,
        createdAt: createdAt,
        call: call,
      );
    } finally {
      cancellation.cancel();
      if (temporary != null && await temporary.exists()) {
        await temporary.delete();
      }
    }
  }

  Future<(Stream<List<int>>, int)> _demoBytes(File file, ServiceCall call) async {
    final size = await file.length();
    if (size <= 0 || size > maxBytes) {
      throw const FormatException('Invalid Mock audio size');
    }
    return (_readDemo(file, call), size);
  }

  // 在演示音源上用实际复制的字节演示进度和取消。网络流仍按原速处理。
  Stream<List<int>> _readDemo(File file, ServiceCall call) async* {
    await for (final chunk in file.openRead()) {
      await Future<void>.delayed(const Duration(milliseconds: 240));
      call.check();
      yield chunk;
    }
  }

  Future<(Stream<List<int>>, int)> _httpBytes(Uri uri, ServiceCall call) async {
    for (var redirects = 0; redirects <= 5; redirects++) {
      validatePublicCatalogUri(uri, 'download');
      final response = await http.getUri<ResponseBody>(
        uri,
        cancelToken: call.token,
        options: Options(
          responseType: ResponseType.stream,
          headers: {'Accept-Encoding': 'identity'},
          followRedirects: false,
        ),
      );
      final body = response.data!;
      if (response.statusCode == 200) {
        final total =
            int.tryParse(response.headers.value('content-length') ?? '') ?? -1;
        final type = response.headers.value('content-type') ?? '';
        if (!call.cancelled &&
            total <= maxBytes &&
            !type.contains('text/') &&
            !type.contains('json')) {
          return (body.stream, total);
        }
        await body.stream.listen(null).cancel();
        call.check();
        throw const FormatException('Response is not an audio asset');
      }
      await body.stream.listen(null).cancel();
      call.check();
      final location = response.headers.value('location');
      if (response.statusCode! < 300 || location == null || redirects == 5) {
        break;
      }
      uri = uri.resolve(location);
    }
    throw const FormatException('Invalid download response');
  }
}

bool _canRetryDownloadTransfer(Object error) => switch (error) {
  DioException() ||
  SocketException() ||
  HttpException() ||
  FormatException() ||
  TimeoutException() => true,
  _ => false,
};

bool _canSwitchDownloadSource(Object error) =>
    _canRetryDownloadTransfer(error) ||
    error is SourceException ||
    error is CatalogException;
