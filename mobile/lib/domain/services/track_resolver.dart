import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/resolved_url_cache.dart';
import 'package:noramusic/domain/services/qishui_track_metadata.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';

/// 解析所需的运行时能力抽象。
///
/// domain 层的 [TrackResolver] 只依赖它，不依赖具体 controller；音源管理
/// Notifier 实现该接口，把"当前激活态 + 代次校验后的 musicUrl 解析"暴露出来。
abstract interface class ActiveSourceRuntime {
  /// 当前激活音源的运行时真相。
  ActiveSourceState get active;

  /// 解析 musicUrl，带代次登记与预算兜底；失败抛 [SourceException]。
  Future<ResolvedUrlEnvelope> resolveMusicUrl({
    required SourceCode platform,
    required String quality,
    required Map<String, Object?> musicInfo,
    RuntimeCall? call,
  });
}

/// 一次成功解析的结果。
final class ResolvedTrackUrl {
  /// 创建解析结果，携带来源平台、音质、缓存命中标记与运行时代次。
  const ResolvedTrackUrl({
    required this.key,
    required this.url,
    required this.quality,
    required this.platform,
    required this.fromCache,
    required this.runtimeGeneration,
  });

  final SongKey key;
  final String url;
  final String quality;
  final SourceCode platform;
  final bool fromCache;
  final int runtimeGeneration;
}

/// Resolves a catalog identity into a resource the system player can open.
abstract interface class PlaybackUrlResolver {
  bool get requiresProviderPayload;

  Future<ResolvedTrackUrl> resolve(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  });
}

/// LX 曲目解析器。音质选择和短缓存由本层管理，跨进程请求和代次登记由运行时处理。
final class TrackResolver implements PlaybackUrlResolver {
  /// 组装解析器：未注入时钟与缓存时创建默认值，保证两者共享同一单调时钟。
  factory TrackResolver({
    required ActiveSourceRuntime runtime,
    MonotonicClock? clock,
    ResolvedUrlCache? cache,
    Future<void> Function()? ensureStarted,
  }) {
    final monotonic = clock ?? StopwatchMonotonicClock();
    return TrackResolver._(
      runtime: runtime,
      clock: monotonic,
      cache: cache ?? ResolvedUrlCache(clock: monotonic),
      ensureStarted: ensureStarted,
    );
  }

  /// 私有规范构造，由工厂统一注入默认时钟与缓存。
  TrackResolver._({
    required this.runtime,
    required this.clock,
    required this.cache,
    this.ensureStarted,
  });

  final ActiveSourceRuntime runtime;
  final MonotonicClock clock;
  final ResolvedUrlCache cache;
  final Future<void> Function()? ensureStarted;

  @override
  bool get requiresProviderPayload => true;

  /// AudioQuality -> LX 音质字符串。保留平台原始含义，不臆造档位。
  static const Map<AudioQuality, String> qualityStrings = {
    AudioQuality.hires: 'flac24bit',
    AudioQuality.lossless: 'flac',
    AudioQuality.high: '320k',
    AudioQuality.standard: '128k',
  };

  static const Map<String, int> _qualityRank = {
    'flac24bit': 4,
    'flac': 3,
    '320k': 2,
    '128k': 1,
  };

  /// 音质字符串 -> 排序权重（越大越好），未知音质为 0。
  static int qualityRank(String quality) => _qualityRank[quality] ?? 0;

  /// 过滤出已知且不超过 [maximum] 档位的音质，按音质从高到低排序，
  /// 作为降质重试的尝试顺序。
  static List<String> qualityCandidates(
    Set<String> declared, {
    AudioQuality? maximum,
  }) {
    final ceiling = maximum == null
        ? 4
        : _qualityRank[qualityStrings[maximum]]!;
    return declared
        .where(
          (quality) =>
              qualityRank(quality) > 0 && qualityRank(quality) <= ceiling,
        )
        .toList()
      ..sort((a, b) => qualityRank(b).compareTo(qualityRank(a)));
  }

  /// 在声明音质集合中找比 [current] 低的下一档，供播放失败后降质；
  /// 没有更低档位时返回 null。
  static AudioQuality? nextLowerQuality(String current, Set<String> declared) {
    final lower = qualityCandidates(declared)
        .where((quality) => qualityRank(quality) < qualityRank(current))
        .firstOrNull;
    if (lower == null) return null;
    for (final entry in qualityStrings.entries) {
      if (entry.value == lower) return entry.key;
    }
    return null;
  }

  /// 解析一首歌的可播放 URL。命中未过期缓存则直接返回，不发起跨进程请求。
  @override
  Future<ResolvedTrackUrl> resolve(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  }) async {
    final call = RuntimeCall(clock: clock, cancellation: cancellation);
    try {
      call.check();
      return await _resolve(track, preferred: preferred, call: call);
    } finally {
      if (cancellation == null) call.cancellation.cancel();
    }
  }

  /// 播放失败 / 403 / 410 后的有界重解析：先失效该曲目缓存，再解析一次。
  ///
  /// 只做一次，不循环重试；调用方负责限制重解析次数，避免崩溃或限流时打转。
  Future<ResolvedTrackUrl> reResolve(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  }) {
    cache.invalidate(track.key);
    return resolve(track, preferred: preferred, cancellation: cancellation);
  }

  /// 主动失效某曲目的缓存 URL。
  void invalidate(SongKey key, {String? quality}) =>
      cache.invalidate(key, quality: quality);

  /// 校验激活态、平台能力与提供方元数据后，按音质候选依次查缓存 / 发起解析；
  /// 每次解析返回都复核脚本身份与代次，切源后的旧结果一律丢弃。
  /// 仅音质类失败才降档重试，其他错误直接上抛。
  Future<ResolvedTrackUrl> _resolve(
    Track track, {
    AudioQuality? preferred,
    required RuntimeCall call,
  }) async {
    final start = ensureStarted;
    if (start != null) await call.wait(start());
    call.check();
    final active = runtime.active;
    if (!active.isReady) {
      throw SourceException(active.noActiveSourceError());
    }
    final platform = track.key.sourceCode;
    if (!active.supports(platform, RuntimeProtocol.actionMusicUrl)) {
      throw SourceException(
        AppError(
          code: ErrorCodes.sourcePlatformUnsupported,
          message: '激活音源不支持平台 ${platform.value}',
          kind: AppErrorKind.unsupported,
          retryable: false,
        ),
      );
    }
    final payload = withQishuiPlaybackMetadata(track).providerPayload;
    if (payload == null) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.metadataIncomplete,
          message: '曲目缺少解析所需的提供方元数据',
          kind: AppErrorKind.validation,
          retryable: false,
        ),
      );
    }
    final declared =
        active.capabilities[platform]?.qualities ?? const <String>{};
    final candidates = qualityCandidates(declared, maximum: preferred);
    if (candidates.isEmpty) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.sourceQualityUnsupported,
          message: '激活音源不支持该曲目声明的音质',
          kind: AppErrorKind.unsupported,
          retryable: false,
        ),
      );
    }

    SourceException? unavailable;
    for (final quality in candidates) {
      call.check();
      final cached = cache.get(track.key, quality);
      if (cached != null &&
          cached.runtimeGeneration == active.runtimeGeneration) {
        return ResolvedTrackUrl(
          key: track.key,
          url: cached.url,
          quality: quality,
          platform: platform,
          fromCache: true,
          runtimeGeneration: cached.runtimeGeneration,
        );
      }
      try {
        final envelope = await call.wait(
          runtime.resolveMusicUrl(
            platform: platform,
            quality: quality,
            musicInfo: payload.musicInfo,
            call: call,
          ),
        );
        final current = runtime.active;
        final generation =
            envelope.runtimeGeneration ?? active.runtimeGeneration;
        if (!current.isReady ||
            current.scriptId != active.scriptId ||
            current.scriptSha256 != active.scriptSha256 ||
            current.runtimeGeneration != generation) {
          throw const SourceException(
            AppError(
              code: ErrorCodes.sourceCrashed,
              message: '音源已切换，旧解析结果已丢弃',
              kind: AppErrorKind.conflict,
              retryable: true,
            ),
          );
        }
        cache.put(
          track.key,
          ResolvedUrlCacheEntry(
            url: envelope.url,
            quality: quality,
            platform: platform,
            resolvedAt: clock.now(),
            runtimeGeneration: generation,
          ),
        );
        return ResolvedTrackUrl(
          key: track.key,
          url: envelope.url,
          quality: quality,
          platform: platform,
          fromCache: false,
          runtimeGeneration: generation,
        );
      } on SourceException catch (error) {
        if (error.error.code != ErrorCodes.resourceUnavailable &&
            error.error.code != ErrorCodes.sourceQualityUnsupported) {
          rethrow;
        }
        unavailable = error;
      }
    }
    throw unavailable!;
  }

  /// 在脚本声明的音质中选择不超过用户上限的最高档；无交集返回 null。
  String? selectQuality({
    required Set<String> declared,
    required List<AudioQuality> hints,
    AudioQuality? preferred,
  }) {
    final candidates = qualityCandidates(declared, maximum: preferred);
    return candidates.isEmpty ? null : candidates.first;
  }
}
