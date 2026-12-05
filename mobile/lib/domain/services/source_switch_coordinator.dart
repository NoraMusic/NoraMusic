import 'dart:async';

import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/services/playback_track_metadata.dart';
import 'package:noramusic/domain/services/qishui_track_metadata.dart';
import 'package:noramusic/domain/services/track_matching_service.dart';
import 'package:noramusic/domain/services/track_resolver.dart';

/// 一次跨平台解析产物：原始曲目、实际用于取源的曲目及其解析出的可播放 URL。
final class ResolvedTrackResource {
  /// 创建跨平台解析资源。
  const ResolvedTrackResource({
    required this.originalTrack,
    required this.resourceTrack,
    required this.resolvedUrl,
  });
  final Track originalTrack;
  final Track resourceTrack;
  final ResolvedTrackUrl resolvedUrl;
}

/// 跨平台匹配结果缓存抽象：记住原曲目 -> 资源曲目的映射，
/// 避免同一曲目在后续播放失败时反复搜索。
abstract interface class TrackMatchCache {
  /// 查询原曲目已有的匹配曲目，未缓存返回 null。
  Track? get(Track original);

  /// 记住原曲目到资源曲目的匹配。
  void remember(Track original, Track resource);

  /// 丢弃原曲目的匹配（匹配资源解析失败或平台故障时调用）。
  void forget(Track original);
}

/// 判断错误是否为"解析被取消"；取消是用户意图，不触发兜底切源。
bool isResolutionCancelled(Object error) => switch (error) {
  SourceException(:final error) ||
  CatalogException(:final error) => error.code == 'Cancelled',
  _ => false,
};

/// 判断错误是否属于音源整体故障（无激活源 / 初始化失败 / 运行时不可用 / 崩溃）；
/// 此类错误换平台重试也无意义，直接上抛。
bool isSourceWideFailure(Object error) => switch (error) {
  SourceException(:final error) => {
    ErrorCodes.noActiveSource,
    ErrorCodes.sourceInitFailed,
    ErrorCodes.sourceRuntimeUnavailable,
    ErrorCodes.sourceCrashed,
  }.contains(error.code),
  _ => false,
};

/// 所有平台均未命中可播放资源时的最终失败。
const _unavailable = SourceException(
  AppError(
    code: ErrorCodes.resourceUnavailable,
    message: '所有可用平台均未找到可播放的匹配资源',
    kind: AppErrorKind.notFound,
    retryable: true,
  ),
);

/// 播放资源跨平台兜底协调器：原平台解析失败时，按固定平台顺序
/// 做「匹配 -> 解析」，直到某平台成功产出可播放 URL。
final class SourceSwitchCoordinator {
  /// 创建协调器；[attemptBudget] 限制单个平台尝试的最长耗时。
  const SourceSwitchCoordinator({
    required this.catalog,
    required this.resolver,
    required this.matches,
    this.attemptBudget = const Duration(seconds: 32),
  });

  /// 兜底平台尝试顺序；实际队列与激活音源声明的能力取交集。
  static const platformOrder = ['kw', 'kg', 'tx', 'wy', 'mg', 'qs'];

  /// 一次播放操作允许的总解析预算上限，防止链式兜底无限占用运行时。
  static const maxResolutionBudget = Duration(seconds: 224);
  final MusicCatalogRepository catalog;
  final TrackResolver resolver;
  final TrackMatchCache matches;
  final Duration attemptBudget;

  /// 开启一次切源会话。local 曲目永不兜底；forceOriginal 时只允许原平台。
  SourceSwitchSession session(
    Track original, {
    required bool allowSwitch,
    required CancellationSignal cancellation,
    AudioQuality? preferred,
    bool forceOriginal = false,
    RequestPriority priority = RequestPriority.playback,
    PlaybackUrlResolver? playbackResolver,
  }) => SourceSwitchSession._(
    this,
    original,
    allowSwitch:
        original.key.sourceCode != SourceCode.local &&
        !forceOriginal &&
        (allowSwitch || original.requiresSourceMatching),
    forceOriginal: forceOriginal,
    cancellation: cancellation,
    preferred: preferred,
    priority: priority,
    playbackResolver: playbackResolver ?? resolver,
  );
}

/// 一次切源会话同时覆盖首次加载与后续媒体失败；已失败的平台在用户
/// 发起新的播放操作之前持续被排除。
final class SourceSwitchSession {
  /// 私有构造，由 [SourceSwitchCoordinator.session] 建立会话。
  SourceSwitchSession._(
    this.owner,
    this.original, {
    required this.allowSwitch,
    required this.forceOriginal,
    required this.cancellation,
    required this.priority,
    required this.playbackResolver,
    this.preferred,
  });
  final SourceSwitchCoordinator owner;
  final Track original;
  final bool allowSwitch;
  final bool forceOriginal;
  final CancellationSignal cancellation;
  final RequestPriority priority;
  final PlaybackUrlResolver playbackResolver;
  AudioQuality? preferred;
  final attemptedPlatforms = <SourceCode>{};
  ResolvedTrackResource? current;
  Object? _lastError;
  List<SourceCode>? _platforms;

  late final _qishuiKey = qishuiPlaybackKey(original.key);
  SongKey get _originalKey => _qishuiKey ?? original.key;

  /// 当前音源支持汽水时，旧换源缓存不能跳过原平台的解析尝试。
  bool get prefersOriginalQishui =>
      _qishuiKey != null &&
      owner.resolver.runtime.active.supports(
        SourceCode.qs,
        RuntimeProtocol.actionMusicUrl,
      );

  bool get _canResolveOriginal =>
      forceOriginal || !original.requiresSourceMatching || _qishuiKey != null;

  /// 检查取消信号；已取消则抛结构化取消失败。
  void check() {
    if (cancellation.isCancelled) throw requestFailure('Cancelled');
  }

  /// 否决当前资源：失效其缓存 URL 与匹配记录，保留错误供最终抛出。
  void rejectCurrent(Object error) {
    _lastError = error;
    final resource = current;
    if (resource != null) {
      owner.resolver.invalidate(resource.resourceTrack.key);
      if (owner.matches.get(original)?.key == resource.resourceTrack.key) {
        owner.matches.forget(original);
      }
    }
    current = null;
  }

  /// 驱动会话主流程：先初始化运行时并构建平台候选队列（原平台直连优先、
  /// 命中过的匹配平台其次、其余按固定顺序），再逐平台「匹配 -> 解析 -> 消费」。
  /// 当前代次的合法预取结果可以作为首个候选。
  /// 每次尝试受 [SourceSwitchCoordinator.attemptBudget] 约束，失败平台记入
  /// 排除集后切换下一个，最多尝试六个平台。
  Future<T> run<T>(
    Future<T> Function(ResolvedTrackResource, RequestScope) consume, {
    bool consumeWithinBudget = true,
    bool Function(Object)? canFallback,
    ResolvedTrackResource? prepared,
  }) async {
    check();
    if (original.key.sourceCode == SourceCode.local) throw _unavailable;
    ResolvedTrackResource? ready;
    if (_platforms == null) {
      final startup = CancellationSignal();
      unawaited(cancellation.whenCancelled.then((_) => startup.cancel()));
      var timedOut = false;
      final timer = Timer(owner.attemptBudget, () {
        timedOut = true;
        startup.cancel();
      });
      try {
        final scope = _scope(startup, owner.attemptBudget, 'startup');
        final start = owner.resolver.ensureStarted;
        if (start != null) await RequestLifetime(scope).wait(start());
        check();
        final active = owner.resolver.runtime.active;
        if (!active.isReady) {
          throw SourceException(active.noActiveSourceError());
        }
        final cached = allowSwitch ? owner.matches.get(original) : null;
        final direct = _canResolveOriginal;
        if (prepared != null && prepared.originalTrack.key == original.key) {
          final url = prepared.resolvedUrl;
          if (url.key == prepared.resourceTrack.key &&
              url.runtimeGeneration == active.runtimeGeneration &&
              active.supportsQuality(url.platform, url.quality) &&
              (allowSwitch || (direct && url.key == _originalKey))) {
            ready = prepared;
          }
        }
        _platforms =
            <SourceCode>{
              if (ready != null) ready.resolvedUrl.platform,
              if (direct) _originalKey.sourceCode,
              if (allowSwitch && cached != null) cached.key.sourceCode,
              if (allowSwitch)
                ...SourceSwitchCoordinator.platformOrder.map(SourceCode.new),
            }.where((platform) {
              if (!active.supports(platform, RuntimeProtocol.actionMusicUrl)) {
                return false;
              }
              if (direct && platform == _originalKey.sourceCode) return true;
              return owner.catalog
                  .capabilities(platform)
                  .searchTypes
                  .contains(SearchType.track);
            }).toList();
        if (_platforms!.isEmpty &&
            _qishuiKey != null &&
            !prefersOriginalQishui) {
          throw const SourceException(
            AppError(
              code: ErrorCodes.sourcePlatformUnsupported,
              message: '当前激活的音源不支持汽水播放',
              kind: AppErrorKind.unsupported,
              retryable: false,
            ),
          );
        }
      } catch (error) {
        check();
        throw timedOut ? requestFailure('SourceTimeout') : error;
      } finally {
        timer.cancel();
        startup.cancel();
      }
    }

    for (final platform in _platforms!) {
      check();
      if (attemptedPlatforms.length >= 6) break;
      if (!attemptedPlatforms.add(platform)) continue;
      final signal = CancellationSignal();
      unawaited(cancellation.whenCancelled.then((_) => signal.cancel()));
      var timedOut = false;
      final timer = Timer(owner.attemptBudget, () {
        timedOut = true;
        signal.cancel();
      });
      final scope = _scope(signal, owner.attemptBudget, platform.value);
      final lifetime = RequestLifetime(scope);
      try {
        final resource = ready != null && ready.resolvedUrl.platform == platform
            ? ready
            : await lifetime.wait(_prepare(platform, scope));
        current = resource;
        if (!consumeWithinBudget) timer.cancel();
        final work = consume(resource, scope);
        final result = consumeWithinBudget
            ? await lifetime.wait(work)
            : await Future.any<T>([
                work,
                cancellation.whenCancelled.then<T>(
                  (_) => throw requestFailure('Cancelled'),
                ),
              ]);
        check();
        if (resource.resourceTrack.key != _originalKey) {
          owner.matches.remember(original, resource.resourceTrack);
        }
        return result;
      } catch (error) {
        check();
        final failure = timedOut ? requestFailure('SourceTimeout') : error;
        if (owner.matches.get(original)?.key.sourceCode == platform) {
          owner.matches.forget(original);
        }
        rejectCurrent(failure);
        if ((!timedOut && isResolutionCancelled(error)) ||
            isSourceWideFailure(failure) ||
            canFallback?.call(failure) == false ||
            !allowSwitch) {
          throw failure;
        }
      } finally {
        timer.cancel();
        signal.cancel();
      }
    }
    check();
    throw _lastError ?? _unavailable;
  }

  /// 为单个平台尝试派生请求作用域：独立取消信号 + 预算截止时间。
  RequestScope _scope(
    CancellationSignal signal,
    Duration budget,
    String platform,
  ) => RequestScope(
    requestId: 'source-switch-${original.key}-$platform',
    generation: 0,
    deadline: DateTime.now().toUtc().add(budget),
    cancellation: signal,
    priority: priority,
  );

  /// 准备某平台的资源曲目：原平台可直用已有元数据（缺失时限时补查），
  /// 其他平台优先用缓存匹配、否则走跨平台匹配服务；随后解析出可播放 URL。
  /// 元数据补查单独限 12 秒，避免挤占解析预算。
  Future<ResolvedTrackResource> _prepare(
    SourceCode platform,
    RequestScope scope,
  ) async {
    final lifetime = RequestLifetime(scope);
    final metadataScope = RequestScope(
      requestId: '${scope.requestId}-metadata',
      generation: scope.generation,
      deadline: DateTime.now().toUtc().add(
        lifetime.deadline.remaining < const Duration(seconds: 12)
            ? lifetime.deadline.remaining
            : const Duration(seconds: 12),
      ),
      cancellation: scope.cancellation,
      priority: scope.priority,
    );
    Track? candidate;
    if (platform == _originalKey.sourceCode && _canResolveOriginal) {
      candidate =
          original.key == _originalKey &&
              original.providerPayload?.completeness ==
                  PayloadCompleteness.complete
          ? original
          : await RequestLifetime(metadataScope).wait(
              playbackTrackMetadata(
                owner.catalog,
                original,
                scope: metadataScope,
              ),
            );
      if (candidate?.key != _originalKey) throw _unavailable;
    } else {
      final cached = owner.matches.get(original);
      candidate = cached?.key.sourceCode == platform ? cached : null;
      candidate ??= await TrackMatchingService(owner.catalog)
          .findBest(original, platform, metadataScope);
    }
    if (candidate == null) throw _unavailable;
    lifetime.check();
    final resolved = await lifetime.wait(
      playbackResolver.resolve(
        candidate,
        preferred: preferred,
        cancellation: scope.cancellation,
      ),
    );
    return ResolvedTrackResource(
      originalTrack: original,
      resourceTrack: candidate,
      resolvedUrl: resolved,
    );
  }
}
