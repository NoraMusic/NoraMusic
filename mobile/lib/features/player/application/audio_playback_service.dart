import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/domain/services/playback_track_metadata.dart';
import 'package:noramusic/domain/services/qishui_track_metadata.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/features/library/application/cover_artwork.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/features/sources/application/source_switch_providers.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/infrastructure/audio/ios_file_player.dart';
import 'package:noramusic/infrastructure/audio/track_edge_analyzer.dart';
import 'package:noramusic/features/player/domain/track_transition.dart';

part 'track_overlap_playback.dart';

const _mediaArtworkHeaders = <String, String>{
  'user-agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
};

bool _isAdaptiveStream(Uri uri) {
  final path = uri.path.toLowerCase();
  return path.endsWith('.m3u8') || path.endsWith('.mpd');
}

/// 进程级唯一的音频 handler，由 [main] 创建，以便 Android 应用退到后台后
/// 仍能重连到同一个 handler。
final audioHandlerProvider = Provider<NoraAudioHandler>(
  (ref) => throw StateError('Audio handler has not been initialized'),
);

/// 全局播放服务 provider：把 handler 与诊断、曲目解析器、文件缓存绑定后，
/// 组装出供 UI 使用的 [PlaybackService] 实例。
final audioPlaybackServiceProvider = Provider<PlaybackService>((ref) {
  final handler = ref.watch(audioHandlerProvider);
  final lx = ref.watch(trackResolverProvider);
  final PlaybackUrlResolver resolver = isIOS
      ? IosPlaybackResolver(demo: ref.watch(demoPlaybackResolverProvider), lx: lx)
      : lx;
  handler.bindDiagnostics(ref.watch(sourceDiagnosticsProvider));
  handler.bindResolver(resolver);
  if (isIOS) {
    handler.resolveLocalArtwork = ref
        .watch(localMusicRepositoryProvider)
        .mediaArtwork;
  }
  handler.bindCache(
    ref.watch(audioFileCacheProvider),
    () => ref.read(settingsProvider).autoCache,
  );
  ref.listen(
    settingsProvider.select(
      (settings) => (settings.crossfade, settings.trackTransition),
    ),
    (_, preference) {
      handler.setTrackFadesEnabled(preference.$1);
      handler.setTrackTransitionMode(preference.$2);
    },
    fireImmediately: true,
  );
  final service = AudioPlaybackService(
    handler,
    ref.watch(musicCatalogRepositoryProvider),
    resolver: resolver,
    preferredQuality: () => ref.read(audioEffectsProvider).settings.quality,
    resolveLocal: ref.watch(localMusicRepositoryProvider).resolve,
    resolveDownloaded: ref
        .watch(localMusicRepositoryProvider)
        .resolveDownloaded,
    coordinator: ref.watch(sourceSwitchCoordinatorProvider),
    allowSwitch: () => ref.read(settingsProvider).autoSourceSwitchEnabled,
  );
  ref.onDispose(service.dispose);
  return service;
});

/// 播放服务对外接口：暴露播放状态与曲目标媒体条目的读取流，并提供播放、
/// 暂停、恢复、跳转、停止、倍速与音量控制。
abstract interface class PlaybackService {
  /// 当前播放状态快照。
  PlaybackState get currentPlaybackState;

  /// 播放状态变更流。
  Stream<PlaybackState> get playbackStates;

  /// 当前媒体会话条目（供系统通知/锁屏展示）。
  MediaItem? get currentMediaItem;

  /// 媒体条目变更流。
  Stream<MediaItem?> get mediaItems;

  /// 播放指定曲目；`preferred` 为期望音质，`offlineOnly` 表示仅允许离线资源。
  Future<void> play(
    Track track, {
    AudioQuality? preferred,
    bool offlineOnly = false,
  });

  /// 暂停播放。
  Future<void> pause();

  /// 恢复播放。
  Future<void> resume();

  /// 跳转到指定播放位置。
  Future<void> seek(Duration position);

  /// 停止播放并作废当前资源加载。
  Future<void> stop();

  /// 设置播放倍速。
  Future<void> setSpeed(double speed);

  /// 设置播放音量（0.0–1.0）。
  Future<void> setVolume(double volume);
}

/// 在不触碰音频引擎的前提下准备的曲目资源，供切歌时复用。
final class PlaybackPreparation {
  /// 构造预准备结果；`cacheLease` 保留已定位的缓存文件。
  PlaybackPreparation({
    required this.originalTrack,
    required this.resourceTrack,
    this.localUri,
    this.resolvedResource,
    this.qualityCeiling,
    this.cacheLease,
  });

  /// 用户请求的原始曲目。
  final Track originalTrack;

  /// 实际送入播放引擎的曲目标资源（可能是切换后的其他音源曲目）。
  final Track resourceTrack;

  /// 已定位到的本地文件（下载或缓存）URI。
  final Uri? localUri;

  /// 已解析出的远端资源 URL。
  final ResolvedTrackUrl? resolvedResource;

  /// 解析远端资源时使用的音质上限。上限变化后重新选择音质。
  final AudioQuality? qualityCeiling;

  /// 缓存文件租约，预取结果释放时归还。
  AudioCacheLease? cacheLease;

  /// 释放缓存租约；重复调用安全。
  void release() {
    cacheLease?.release();
    cacheLease = null;
  }
}

/// 真实播放服务可选实现的预取能力。与 [PlaybackService] 分离，可保留
/// 不需要预加载的轻量测试与目录播放替身。
abstract interface class PrefetchPlaybackService {
  /// 提前解析曲目标资源（本地/下载/缓存/远端 URL），不触碰音频引擎；
  /// `cancellation` 允许调用方在队列变化时中止预取。
  Future<PlaybackPreparation?> prepareNext(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  });

  /// 当前曲目播放期间，为预取到的在线地址预热音频缓存。
  Future<void> preloadAudio(
    PlaybackPreparation preparation,
    CancellationSignal cancellation,
  );

  /// 使用已预准备的资源播放曲目，避免重复解析；`startPlaying` 控制是否立即开播。
  Future<void> playPrepared(
    Track track,
    PlaybackPreparation preparation, {
    bool startPlaying = true,
  });
}

/// 一起听房间模式的播放接口：仅预加载房间曲目，并把播放控制转发给房间。
abstract interface class RoomAudioService {
  /// 预加载房间指定曲目但不立即播放，等待房间的统一播放指令。
  Future<void> prepareRoomTrack(Track track);

  /// 绑定房间控制回调；传 null 表示恢复本机直接控制。
  void bindRoomControl(Future<void> Function(String, Duration?)? control);
}

/// 曲目标资源变更事件：某次播放代际确定了实际资源曲目后发出。
final class PlaybackResourceEvent {
  /// 以原始曲目 key、播放代际与实际资源曲目构造事件。
  const PlaybackResourceEvent(this.originalKey, this.generation, this.track);

  /// 用户请求的原始曲目 key。
  final SongKey originalKey;

  /// 产生该事件的播放代际。
  final int generation;

  /// 实际送入播放引擎的资源曲目。
  final Track track;
}

/// 音频引擎状态事件：携带原始曲目 key 与代际，供上层过滤过期状态。
final class PlaybackEngineEvent {
  /// 以原始曲目 key、播放代际、引擎操作序号和状态构造事件。
  const PlaybackEngineEvent(
    this.originalKey,
    this.generation,
    this.operation,
    this.state,
  );

  /// 用户请求的原始曲目 key。
  final SongKey originalKey;

  /// 产生该事件的播放代际。
  final int generation;

  /// 引擎当前的操作序号（每次换源/停止递增）。
  final int operation;

  /// 引擎发布的播放状态快照。
  final PlaybackState state;
}

/// 播放资源扩展接口：暴露当前资源曲目、播放代际与事件流，并提供本地控制
/// 绑定、收藏同步和播放错误恢复能力。
abstract interface class ResourcePlaybackService {
  /// 实际送入播放引擎的资源曲目（可能是切换音源后的曲目）。
  Track? get currentResourceTrack;

  /// 当前播放代际，每次新加载或停止递增。
  int get playbackGeneration;

  /// 音频引擎当前操作序号。
  int get resourceOperation;

  /// 资源曲目变更事件流。
  Stream<PlaybackResourceEvent> get resourceEvents;

  /// 引擎状态事件流（携带代际标记）。
  Stream<PlaybackEngineEvent> get engineEvents;

  /// 绑定本地播放控制回调；传 null 表示媒体会话直接操作引擎。
  void bindLocalControl(Future<void> Function(String, Duration?)? control);

  /// 将收藏状态同步到媒体会话条目。
  void setFavorite(bool favorite);

  /// 播放出错时尝试恢复：降低音质或更换音源后从 `position` 继续播放。
  Future<void> recover(Object error, Duration position);
}

/// 核心播放服务：管理播放代际与取消信号，按“下载 → 缓存 → 音源切换会话 →
/// 在线解析”的优先级定位曲目标资源，并把播放/暂停/跳转等指令转发给
/// [NoraAudioHandler] 驱动的音频引擎。
final class AudioPlaybackService
    implements
        PlaybackService,
        PrefetchPlaybackService,
        RoomAudioService,
        ResourcePlaybackService {
  /// 构造播放服务；除 handler 与目录仓库外的依赖均可为空，
  /// 以便在测试或轻量场景中省略音源切换、缓存与本地解析能力。
  AudioPlaybackService(
    this.handler,
    this.catalog, {
    this.resolver,
    this.preferredQuality,
    this.resolveLocal,
    this.resolveDownloaded,
    this.coordinator,
    this.allowSwitch,
  });

  /// 底层音频 handler（just_audio 适配层）。
  final NoraAudioHandler handler;

  /// 音乐目录仓库，用于补齐详情与封面元数据。
  final MusicCatalogRepository catalog;

  /// 曲目标资源解析器（远端 URL 解析）。
  final PlaybackUrlResolver? resolver;

  /// 读取用户设置的最大音质上限。
  final AudioQuality Function()? preferredQuality;

  /// 按 SongKey 定位本地音乐文件。
  final Future<Uri> Function(SongKey)? resolveLocal;

  /// 查询曲目是否已下载并返回其文件 URI。
  final Future<Uri?> Function(Track)? resolveDownloaded;

  /// 音源切换协调器（跨平台匹配与换源）。
  final SourceSwitchCoordinator? coordinator;

  /// 是否允许自动切换音源（读自设置）。
  final bool Function()? allowSwitch;
  CancellationSignal? _pending;
  int _generation = 0;
  bool _loading = false;
  bool _room = false;
  bool _paused = false;
  SourceSwitchSession? _session;
  final _resources = StreamController<PlaybackResourceEvent>.broadcast();

  /// 实际送入播放引擎的资源曲目，可能因换源而与请求曲目不同。
  @override
  Track? currentResourceTrack;

  /// 当前播放代际，每次新加载或停止时递增。
  @override
  int get playbackGeneration => _generation;

  /// 音频引擎当前操作序号。
  @override
  int get resourceOperation => handler.operation;

  /// 资源曲目变更事件流。
  @override
  Stream<PlaybackResourceEvent> get resourceEvents => _resources.stream;

  /// 引擎状态事件流（携带代际标记，供上层丢弃过期状态）。
  @override
  Stream<PlaybackEngineEvent> get engineEvents => handler.engineEvents;

  /// 发布资源曲目；仅当代际仍是最新且事件流未关闭时才生效，防止过期结果外泄。
  void _publishResource(Track original, Track resource, int generation) {
    if (generation != _generation || _resources.isClosed) return;
    currentResourceTrack = resource;
    _resources.add(PlaybackResourceEvent(original.key, generation, resource));
  }

  SourceSwitchCoordinator? _coordinatorFor(Track track) {
    final source = track.key.sourceCode;
    return source == SourceCode.local || source == SourceCode.demo
        ? null
        : coordinator;
  }

  /// 先查已下载文件，避免因缓存查询更快而错过用户主动完成的下载。
  Future<Uri?> _lookupDownloaded(
    Track track,
    CancellationSignal cancellation,
  ) async {
    final resolve = resolveDownloaded;
    if (resolve == null || cancellation.isCancelled) return null;
    return Future.any<Uri?>([
      Future<Uri?>.sync(() => resolve(track))
          .timeout(const Duration(seconds: 5), onTimeout: () => null)
          .catchError((Object _) => null),
      cancellation.whenCancelled.then((_) => null),
    ]);
  }

  Future<AudioCacheLease?> _lookupCached(
    Track track,
    AudioQuality? quality,
    CancellationSignal cancellation, {
    bool includeOriginal = true,
  }) async {
    if (cancellation.isCancelled) return null;
    final cacheFuture = handler.acquireCached(
      track,
      quality,
      includeOriginal: includeOriginal,
    );
    final lease = await Future.any<AudioCacheLease?>([
      cacheFuture,
      cancellation.whenCancelled.then((_) => null),
    ]);
    if (cancellation.isCancelled) {
      unawaited(cacheFuture.then((lease) => lease?.release()));
      return null;
    }
    return lease;
  }

  /// 当前播放状态快照。
  @override
  PlaybackState get currentPlaybackState => handler._appState;

  /// 播放状态变更流。
  @override
  Stream<PlaybackState> get playbackStates => handler._appPlaybackStates;

  /// 当前媒体会话条目。
  @override
  MediaItem? get currentMediaItem => handler.mediaItem.value;

  /// 媒体条目变更流。
  @override
  Stream<MediaItem?> get mediaItems => handler.mediaItem;

  /// 播放指定曲目，等价于以默认参数发起一次完整加载。
  @override
  Future<void> play(
    Track track, {
    AudioQuality? preferred,
    bool offlineOnly = false,
  }) async {
    await _load(track, preferred: preferred, offlineOnly: offlineOnly);
  }

  /// 资源就绪后再次确认外部请求仍然有效。
  Future<void> playWhenReady(
    Track track, {
    required Future<bool> Function() canStart,
    bool offlineOnly = false,
  }) async {
    final loading = _load(track, offlineOnly: offlineOnly, prepareOnly: true);
    final generation = _generation;
    await loading;
    if (generation != _generation || _paused || !handler._trackLoaded) return;
    final allowed = await canStart();
    if (allowed && generation == _generation && !_paused) {
      await handler.localPlay();
    }
  }

  /// 预取下一首曲目的资源而不触碰音频引擎：依次尝试下载文件、缓存、
  /// 音源切换会话与在线解析；期望音质会被用户设置的音质上限压制。
  /// 调用方未提供取消信号时使用临时信号并在结束时取消，避免泄漏。
  @override
  Future<PlaybackPreparation?> prepareNext(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
    bool offlineOnly = false,
  }) async {
    final signal = cancellation ?? CancellationSignal();
    try {
      final ceiling = preferredQuality?.call();
      final quality =
          preferred == null ||
              (ceiling != null && preferred.index > ceiling.index)
          ? ceiling
          : preferred;
      final session = offlineOnly
          ? null
          : _coordinatorFor(track)?.session(
              track,
              allowSwitch: allowSwitch?.call() ?? false,
              cancellation: signal,
              preferred: quality,
              priority: RequestPriority.preload,
              playbackResolver: isIOS ? resolver : null,
            );
      final preferOriginal = session?.prefersOriginalQishui == true;
      if (track.key.sourceCode != SourceCode.local) {
        final downloaded = await _lookupDownloaded(track, signal);
        if (signal.isCancelled) return null;
        if (downloaded != null) {
          return PlaybackPreparation(
            originalTrack: track,
            resourceTrack: track,
            localUri: downloaded,
          );
        }
        final cacheTrack = preferOriginal
            ? withQishuiPlaybackMetadata(track)
            : track;
        final cached = await _lookupCached(
          cacheTrack,
          quality,
          signal,
          includeOriginal: !preferOriginal,
        );
        if (signal.isCancelled) {
          cached?.release();
          return null;
        }
        if (cached != null) {
          return PlaybackPreparation(
            originalTrack: track,
            resourceTrack: cached.resourceTrack ?? cacheTrack,
            localUri: cached.file.uri,
            cacheLease: cached,
          );
        }
      }

      if (offlineOnly && track.key.sourceCode != SourceCode.local) return null;
      if (session != null) {
        final resource = await session.run<ResolvedTrackResource>(
          (resource, _) async => resource,
        );
        final cached = await _lookupCached(
          resource.resourceTrack,
          quality,
          signal,
        );
        if (signal.isCancelled) {
          cached?.release();
          return null;
        }
        if (cached != null) {
          return PlaybackPreparation(
            originalTrack: track,
            resourceTrack: cached.resourceTrack ?? resource.resourceTrack,
            localUri: cached.file.uri,
            cacheLease: cached,
          );
        }
        return PlaybackPreparation(
          originalTrack: track,
          resourceTrack: resource.resourceTrack,
          resolvedResource: resource.resolvedUrl,
          qualityCeiling: quality,
        );
      }

      var playable = track;
      if (resolver?.requiresProviderPayload != false &&
          track.key.sourceCode != SourceCode.local &&
          track.key.sourceCode != SourceCode.demo &&
          track.providerPayload?.completeness != PayloadCompleteness.complete) {
        final scope = RequestScope(
          requestId: 'preload-detail-${track.key}',
          generation: 0,
          deadline: DateTime.now().toUtc().add(const Duration(seconds: 8)),
          cancellation: signal,
          priority: RequestPriority.preload,
        );
        playable = await playbackTrackMetadata(
          catalog,
          track,
          scope: scope,
        ).timeout(const Duration(seconds: 8));
      }
      if (track.key.sourceCode == SourceCode.local) {
        final uri =
            await (resolveLocal ??
                    (_) => Future<Uri>.error(
                      StateError('Local music repository unavailable'),
                    ))(track.key)
                .timeout(const Duration(seconds: 8));
        return PlaybackPreparation(
          originalTrack: track,
          resourceTrack: playable,
          localUri: uri,
        );
      }
      final resolved =
          await (resolver?.resolve(
                    playable,
                    preferred: quality,
                    cancellation: signal,
                  ) ??
                  Future<ResolvedTrackUrl>.error(
                    StateError('Track resolver has not been bound'),
                  ))
              .timeout(const Duration(seconds: 8));
      return PlaybackPreparation(
        originalTrack: track,
        resourceTrack: playable,
        resolvedResource: resolved,
        qualityCeiling: quality,
      );
    } finally {
      if (cancellation == null) signal.cancel();
    }
  }

  @override
  Future<void> preloadAudio(
    PlaybackPreparation preparation,
    CancellationSignal cancellation,
  ) => handler._preloadAudio(preparation, cancellation);

  /// 用预准备结果播放；若准备的曲目与目标不符则释放租约并抛出参数错误。
  @override
  Future<void> playPrepared(
    Track track,
    PlaybackPreparation preparation, {
    bool startPlaying = true,
    bool offlineOnly = false,
  }) async {
    if (preparation.originalTrack.key != track.key) {
      preparation.release();
      throw ArgumentError('Prepared resource does not belong to this track');
    }
    await _load(
      track,
      startPlaying: startPlaying,
      prepared: preparation,
      offlineOnly: offlineOnly,
    );
  }

  /// 预先加载下一首的本地资源，在合适的曲尾位置请求上层认领。
  Future<void> prepareTrackTransition(
    PlaybackPreparation preparation, {
    required bool Function() stillExpected,
    required VoidCallback requestNext,
  }) async {
    if (!handler._overlap._eligible || !stillExpected()) return;
    AudioCacheLease? warmed;
    try {
      // The ordinary prefetch may have finished writing the full file after it
      // first handed back an online resource.
      if (preparation.localUri == null &&
          preparation.resolvedResource != null) {
        warmed = await handler.acquireCached(
          preparation.resourceTrack,
          preparation.qualityCeiling,
        );
        if (warmed?.resourceTrack case final resource?
            when resource.key != preparation.resourceTrack.key) {
          return;
        }
      }
      final file = preparation.localUri ?? warmed?.file.uri;
      if (file == null || !stillExpected()) return;
      await handler._overlap.prepare(
        preparation,
        file,
        stillExpected,
        requestNext,
      );
    } catch (_) {
      handler._diagnostic('准备交叉淡化失败');
    } finally {
      warmed?.release();
    }
  }

  /// 房间模式：仅加载曲目但不立即开播，等待房间统一播放指令。
  @override
  Future<void> prepareRoomTrack(Track track) =>
      _load(track, startPlaying: false);

  /// 把房间控制回调安装到 handler，播放指令将转发给房间而非本机引擎。
  @override
  void bindRoomControl(Future<void> Function(String, Duration?)? control) {
    handler.roomControl = control;
  }

  /// 把本地播放控制回调安装到 handler，媒体会话指令改由状态控制器处理。
  @override
  void bindLocalControl(Future<void> Function(String, Duration?)? control) {
    handler.localControl = control;
  }

  /// 同步收藏状态到媒体会话（通知/锁屏按钮图标）。
  @override
  void setFavorite(bool favorite) => handler.setFavorite(favorite);

  /// 播放状态机核心：优先尝试已下载文件和完整缓存，再使用已预取的在线地址。
  /// 每次加载递增代际并取消上一次请求，过期结果会释放持有的缓存租约。
  Future<void> _load(
    Track track, {
    AudioQuality? preferred,
    bool startPlaying = true,
    PlaybackPreparation? prepared,
    bool offlineOnly = false,
    bool prepareOnly = false,
  }) async {
    final playNow = startPlaying && !prepareOnly;
    final changingTrack =
        startPlaying && !_room && (handler._trackLoaded || _loading);
    _pending?.cancel();
    final generation = ++_generation;
    final cancellation = _pending = CancellationSignal();
    _loading = true;
    _paused = false;
    _room = !startPlaying;
    _session = null;
    currentResourceTrack = null;
    final artwork = offlineOnly
        ? null
        : _trackWithArtwork(
            track,
            cancellation: cancellation,
            generation: generation,
          );
    try {
      if (prepared != null &&
          playNow &&
          await handler._overlap.promote(prepared, generation, cancellation)) {
        _publishResource(track, prepared.resourceTrack, generation);
        return;
      }
      if (cancellation.isCancelled) return;
      await handler.localStop(fadeOut: changingTrack);
      if (cancellation.isCancelled) return;
      final mediaTrack = track;
      var playable = mediaTrack;
      final ceiling = preferredQuality?.call();
      final quality =
          preferred == null ||
              (ceiling != null && preferred.index > ceiling.index)
          ? ceiling
          : preferred;
      final session = offlineOnly
          ? null
          : _coordinatorFor(track)?.session(
              mediaTrack,
              allowSwitch: allowSwitch?.call() ?? false,
              cancellation: cancellation,
              preferred: quality,
              forceOriginal: !startPlaying,
              playbackResolver: isIOS ? resolver : null,
            );
      final preparedTrack = prepared?.resourceTrack;
      if (track.key.sourceCode != SourceCode.local) {
        final downloaded = await _lookupDownloaded(track, cancellation);
        if (cancellation.isCancelled) return;
        if (downloaded != null &&
            await _tryPlayLocalAsset(
              mediaTrack,
              mediaTrack,
              downloaded,
              cancellation: cancellation,
              generation: generation,
              startPlaying: playNow,
              fadeIn: changingTrack,
            )) {
          return;
        }
        // 汽水支持直连时先查同源缓存，旧的跨平台记录留给换源流程。
        final preferOriginal = session?.prefersOriginalQishui == true;
        final mapped = offlineOnly
            ? null
            : preparedTrack != null && preparedTrack.key != track.key
            ? preparedTrack
            : !preferOriginal &&
                  session?.allowSwitch == true &&
                  mediaTrack.requiresSourceMatching
            ? coordinator!.matches.get(mediaTrack)
            : null;
        _session = session;
        final cacheTrack = preferOriginal
            ? withQishuiPlaybackMetadata(mediaTrack)
            : mediaTrack;
        for (final candidate in [cacheTrack, ?mapped]) {
          final cached = await _lookupCached(
            candidate,
            quality,
            cancellation,
            includeOriginal: !preferOriginal,
          );
          if (cancellation.isCancelled) {
            cached?.release();
            return;
          }
          if (cached != null &&
              await _tryPlayLocalAsset(
                mediaTrack,
                cached.resourceTrack ?? candidate,
                cached.file.uri,
                cancellation: cancellation,
                generation: generation,
                startPlaying: playNow,
                fadeIn: changingTrack,
                cacheLease: cached,
              )) {
            return;
          }
        }
        if (cancellation.isCancelled) return;
        if (offlineOnly) throw const OfflinePlaybackException();
      }

      final selected = switch (prepared) {
        PlaybackPreparation(
          :final resourceTrack,
          resolvedResource: final url?,
          :final qualityCeiling,
        )
            when qualityCeiling == quality =>
          ResolvedTrackResource(
            originalTrack: mediaTrack,
            resourceTrack: resourceTrack,
            resolvedUrl: url,
          ),
        _ => null,
      };
      if (session != null && (isIOS || selected == null)) {
        await _playSession(
          session,
          generation,
          startPlaying: playNow,
          fadeIn: changingTrack,
          prepared: selected,
        );
        return;
      }
      if (selected != null) {
        await handler.playTrack(
          selected.resourceTrack,
          originalTrack: mediaTrack,
          resolvedResource: selected.resolvedUrl,
          cancellation: cancellation,
          startPlaying: playNow,
          fadeIn: changingTrack,
          generation: generation,
        );
        _publishResource(track, selected.resourceTrack, generation);
        return;
      }
      if (resolver?.requiresProviderPayload != false &&
          track.key.sourceCode != SourceCode.local &&
          track.key.sourceCode != SourceCode.demo &&
          track.providerPayload?.completeness != PayloadCompleteness.complete) {
        final scope = RequestScope(
          requestId: 'playback-detail-$generation',
          generation: generation,
          deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
          cancellation: cancellation,
        );
        playable = await playbackTrackMetadata(
          catalog,
          mediaTrack,
          scope: scope,
        ).timeout(const Duration(seconds: 12));
      }
      if (playable.coverUrl == null && mediaTrack.coverUrl != null) {
        playable = playable.withCoverUrl(mediaTrack.coverUrl);
      }
      if (cancellation.isCancelled || generation != _generation) return;
      final localUri = track.key.sourceCode == SourceCode.local
          ? prepared?.localUri ??
                await (resolveLocal ??
                        (_) => Future<Uri>.error(
                          StateError('Local music repository unavailable'),
                        ))(track.key)
                    .timeout(const Duration(seconds: 20))
          : null;
      if (cancellation.isCancelled || generation != _generation) return;
      await handler.playTrack(
        playable,
        preferred: quality,
        localUri: localUri,
        cancellation: cancellation,
        startPlaying: playNow,
        fadeIn: changingTrack,
        originalTrack: mediaTrack,
        generation: generation,
      );
      _publishResource(track, playable, generation);
    } finally {
      prepared?.release();
      if (generation == _generation) {
        _loading = false;
        if (artwork != null) {
          unawaited(
            artwork.then((withCover) {
              if (!cancellation.isCancelled && generation == _generation) {
                handler._updateMediaArtwork(withCover, generation);
              }
            }),
          );
        }
      }
    }
  }

  Future<bool> _tryPlayLocalAsset(
    Track original,
    Track resource,
    Uri uri, {
    required CancellationSignal cancellation,
    required int generation,
    required bool startPlaying,
    required bool fadeIn,
    AudioCacheLease? cacheLease,
  }) async {
    try {
      await handler.playTrack(
        resource,
        originalTrack: original,
        localUri: uri,
        cacheLease: cacheLease,
        cancellation: cancellation,
        startPlaying: startPlaying,
        fadeIn: fadeIn,
        generation: generation,
      );
    } catch (_) {
      cacheLease?.release();
      // 文件被删除或无法打开时，继续检查其他资源。
      return false;
    }
    _publishResource(original, resource, generation);
    return true;
  }

  /// 尝试为缺少封面的曲目补齐封面 URI；封面是可选信息，
  /// 音源无封面或其封面接口暂时不可用时必须继续播放。
  Future<Track> _trackWithArtwork(
    Track track, {
    required CancellationSignal cancellation,
    required int generation,
  }) async {
    if (track.coverUrl != null || track.key.sourceCode == SourceCode.local) {
      return track;
    }
    final scope = RequestScope(
      requestId: 'playback-cover-$generation',
      generation: generation,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 6)),
      cancellation: cancellation,
      priority: RequestPriority.metadata,
    );
    try {
      final cover = await catalog
          .cover(track, scope: scope)
          .timeout(const Duration(seconds: 6));
      if (cover != null && !cancellation.isCancelled) {
        return track.withCoverUrl(cover.uri);
      }
    } catch (_) {
      // 封面是可选信息；音源没有封面或其封面接口暂时不可用时，播放应继续。
    }
    return track;
  }

  /// 执行一次音源切换会话：加载解析出的资源，失败且平台声明了更低音质时
  /// 自动降级重试；就绪后恢复播放位置、发布资源事件并按需开播。
  /// 每次加载前后都校验取消信号与代际，防止过期会话污染当前播放。
  Future<void> _playSession(
    SourceSwitchSession session,
    int generation, {
    bool startPlaying = true,
    bool fadeIn = false,
    Duration position = Duration.zero,
    ResolvedTrackResource? prepared,
  }) async {
    await session.run<void>((resource, scope) async {
      try {
        var selected = resource.resolvedUrl;
        while (true) {
          try {
            await handler.playTrack(
              resource.resourceTrack,
              originalTrack: resource.originalTrack,
              resolvedResource: selected,
              cancellation: scope.cancellation,
              startPlaying: false,
              generation: generation,
            );
            session.current = ResolvedTrackResource(
              originalTrack: resource.originalTrack,
              resourceTrack: resource.resourceTrack,
              resolvedUrl: selected,
            );
            break;
          } catch (_) {
            if (scope.isCancelled || generation != _generation) rethrow;
            final lower = _nextLowerQuality(selected);
            if (lower == null) rethrow;
            await handler.localStop();
            if (scope.isCancelled || generation != _generation) rethrow;
            session.owner.resolver.invalidate(resource.resourceTrack.key);
            final downgraded = await session.playbackResolver.resolve(
              resource.resourceTrack,
              preferred: lower,
              cancellation: scope.cancellation,
            );
            if (TrackResolver.qualityRank(downgraded.quality) >=
                TrackResolver.qualityRank(selected.quality)) {
              rethrow;
            }
            selected = downgraded;
          }
        }
        if (scope.isCancelled) throw requestFailure('Cancelled');
        session.check();
        if (generation != _generation) throw requestFailure('Cancelled');
        final duration = handler.mediaItem.value?.duration;
        if (position > Duration.zero) {
          await handler.localSeek(
            duration != null && position > duration ? duration : position,
          );
        }
        if (scope.isCancelled) throw requestFailure('Cancelled');
        session.check();
        if (generation != _generation) throw requestFailure('Cancelled');
        _publishResource(
          resource.originalTrack,
          resource.resourceTrack,
          generation,
        );
        if (startPlaying && !_paused) {
          unawaited(
            handler.localPlay(fadeIn: fadeIn).catchError((Object _) {}),
          );
        }
      } catch (_) {
        if (generation == _generation && !scope.isCancelled) {
          await handler.localStop();
        }
        rethrow;
      }
    }, prepared: prepared);
  }

  AudioQuality? _nextLowerQuality(ResolvedTrackUrl resolved) {
    final declared =
        coordinator?.resolver.runtime.active.capabilities[resolved.platform]
            ?.qualities ??
        const <String>{};
    return TrackResolver.nextLowerQuality(resolved.quality, declared);
  }

  /// 播放错误恢复：仅对本机非加载中的普通播放生效。先否决当前资源，
  /// 若平台声明了更低音质则降级并排除失败平台，再通过切换会话重新播放。
  @override
  Future<void> recover(Object error, Duration position) async {
    final session = _session;
    if (_room || _paused || session == null || _loading) throw error;
    final generation = _generation;
    session.check();
    final current = session.current;
    if (current != null) {
      final lower = _nextLowerQuality(current.resolvedUrl);
      if (lower != null) {
        session.preferred = lower;
        session.attemptedPlatforms.remove(current.resolvedUrl.platform);
      }
    }
    session.rejectCurrent(error);
    _loading = true;
    try {
      await _playSession(session, generation, position: position);
    } finally {
      if (generation == _generation) _loading = false;
    }
  }

  /// 暂停播放；若资源仍在加载中则直接停止该次加载。
  @override
  Future<void> pause() {
    _paused = true;
    if (_loading) return stop();
    return handler.localPause();
  }

  /// 恢复播放。
  @override
  Future<void> resume() {
    _paused = false;
    return handler.localPlay();
  }

  /// 跳转到指定播放位置。
  @override
  Future<void> seek(Duration position) => handler.localSeek(position);

  /// 设置播放倍速。
  @override
  Future<void> setSpeed(double speed) => handler.setSpeed(speed);

  /// 设置播放音量（0.0–1.0）。
  @override
  Future<void> setVolume(double volume) => handler.setVolume(volume);

  /// 停止播放：递增代际并取消挂起的加载，使所有在途结果作废。
  @override
  Future<void> stop() {
    ++_generation;
    _pending?.cancel();
    _pending = null;
    _session = null;
    _loading = false;
    _paused = true;
    return handler.localStop();
  }

  /// 释放服务：取消挂起请求、解绑本地控制回调并关闭资源事件流。
  void dispose() {
    _pending?.cancel();
    handler._overlap.cancelPrepared();
    handler.localControl = null;
    unawaited(_resources.close());
  }
}

/// 离线模式下没有可用本地资源时抛出的异常。
final class OfflinePlaybackException implements Exception {
  const OfflinePlaybackException();
}

/// just_audio 适配层，同时服务于 Flutter UI 与 Android 系统媒体控制
/// （通知/锁屏/媒体会话），负责发布播放状态、处理系统指令并管理缓存源生命周期。
final class NoraAudioHandler extends BaseAudioHandler with QueueHandler {
  /// 一起听房间控制回调；非空时播放指令转发给房间而非本机引擎。
  Future<void> Function(String, Duration?)? roomControl;

  /// 本地播放控制回调；非空时系统指令优先委托给 Riverpod 状态控制器。
  Future<void> Function(String, Duration?)? localControl;
  Future<bool> Function()? restorePlayback;

  /// 构造 handler：订阅音频引擎各流，把位置、时长、状态与错误映射为
  /// 对外发布的播放状态与媒体条目。
  NoraAudioHandler({
    AudioPlayer? player,
    bool manageIosSession = false,
    this.createStandbyPlayer,
    this.edgeAnalyzer = analyzeTrackEdge,
  }) : _manageIosSession = manageIosSession {
    _primaryLane = _activeLane = _AudioLane(
      player ?? _newPlayer(),
      manageIosSession ? IosFilePlayer() : null,
    );
    _volume = _player.volume;
    ratingStyle.add(RatingStyle.heart);
    _subscribe(_primaryLane);
  }

  AudioPlayer _newPlayer() => AudioPlayer(
    handleInterruptions: !_manageIosSession,
    handleAudioSessionActivation: !_manageIosSession,
  );

  _AudioLane _standbyLane() {
    if (!identical(_activeLane, _primaryLane)) return _primaryLane;
    if (_secondaryLane case final existing?) return existing;
    final lane = _secondaryLane = _AudioLane(
      createStandbyPlayer?.call() ?? _newPlayer(),
      _manageIosSession ? IosFilePlayer(secondary: true) : null,
    );
    _subscribe(lane);
    return lane;
  }

  void _subscribe(_AudioLane lane) {
    final player = lane.player;
    bool activeStream() => identical(lane, _activeLane) && !_usesIosFilePlayer;
    _subscriptions.addAll([
      player.positionStream.listen((position) {
        if (!activeStream()) return;
        _position = position;
        if (_overlap.armed) _overlap.update();
        final current = _appState;
        final buffered = _player.bufferedPosition;
        if (_playbackError == null &&
            (current.updatePosition != position ||
                current.bufferedPosition != buffered)) {
          _emitAppState(
            current.copyWith(
              updatePosition: position,
              bufferedPosition: buffered,
            ),
          );
        }
      }),
      player.durationStream.listen((_) {
        if (!activeStream()) return;
        // 使用引擎当前快照，而不是队列里的旧时长。
        if (_trackLoaded) _updateMediaDuration(_player.duration);
        _publishState();
      }),
      player.playerStateStream.listen((state) {
        if (!activeStream()) return;
        _position = _player.position;
        _onPlayerState(state);
      }),
      player.playbackEventStream.listen((_) {
        if (!activeStream()) return;
        _position = _player.position;
        _publishState();
      }),
      player.errorStream.listen((error) {
        if (!_trackLoaded || !activeStream()) return;
        _overlap.cancel();
        if (_manageIosSession) {
          _diagnostic(
            'iOS 流媒体播放出错',
            details: 'code=${error.code}; positionMs=${_position.inMilliseconds}',
          );
        }
        _playbackError = '音频加载失败（${error.code}），请重试或更换音源';
        _emitState(
          _appState.copyWith(
            processingState: AudioProcessingState.error,
            playing: false,
            updatePosition: _position,
            errorMessage: _playbackError,
          ),
        );
      }),
      if (lane.file case final filePlayer?)
        filePlayer.changes.listen((state) {
          if (state == null ||
              !identical(lane, _activeLane) ||
              state.operation != _operation) {
            return;
          }
          _position = state.position;
          if (_trackLoaded) _updateMediaDuration(state.duration);
          _onPlayerState(state.player);
          switch (state.event) {
            case 'configurationChanged':
              unawaited(_recoverIosFilePlayback(state.operation));
            case 'routeLost' when _wantsIosPlayback:
              unawaited(_handleSessionEvent('routeLost'));
          }
        }),
      (lane.file?.effectSessions ?? player.androidAudioSessionIdStream).listen((
        _,
      ) {
        if (identical(lane, _activeLane)) {
          _effectSessionChanges.add(_effectSession);
        }
      }),
    ]);
  }

  SourceDiagnosticsService? _diagnostics;
  Stopwatch? _loadElapsed;
  bool _readyLogged = false;
  bool _playingLogged = false;

  /// 绑定诊断服务，用于记录播放链路关键节点及耗时。
  void bindDiagnostics(SourceDiagnosticsService diagnostics) {
    _diagnostics = diagnostics;
  }

  /// 写入一条播放器诊断记录，默认附带本次加载的耗时。
  void _diagnostic(String message, {String details = '', int? elapsedMs}) {
    _diagnostics?.record(
      '播放器',
      message,
      elapsedMs: elapsedMs ?? _loadElapsed?.elapsedMilliseconds,
      details: details,
    );
  }

  /// 引擎状态变化：发布状态并记录首次就绪和出声。
  void _onPlayerState(PlayerState state) {
    _publishState();
    final elapsed = _loadElapsed?.elapsedMilliseconds;
    if (state.processingState == ProcessingState.ready && !_readyLogged) {
      _readyLogged = true;
      _diagnostic('player ready', elapsedMs: elapsed);
    }
    if (state.playing && !_playingLogged) {
      _playingLogged = true;
      _diagnostic('player playing', elapsedMs: elapsed);
    }
  }

  late final _AudioLane _primaryLane;
  late _AudioLane _activeLane;
  _AudioLane? _secondaryLane;
  final AudioPlayer Function()? createStandbyPlayer;
  final Future<List<double>?> Function(Uri, {required bool tail}) edgeAnalyzer;
  late final _TrackOverlap _overlap = _TrackOverlap(this);
  Uri? _loadedLocalFile;
  AudioPlayer get _player => _activeLane.player;
  IosFilePlayer? get _iosFilePlayer => _activeLane.file;
  bool get _usesIosFilePlayer => _iosFilePlayer?.active == true;
  IosFileState? get _iosFileState => _iosFilePlayer?.state;
  bool get _playing => _iosFileState?.player.playing ?? _player.playing;
  ProcessingState get _processing =>
      _iosFileState?.player.processingState ?? _player.processingState;
  bool get _readyAndPlaying => _playing && _processing == ProcessingState.ready;
  PlaybackState _appState = PlaybackState();
  final _appStates = StreamController<PlaybackState>.broadcast();
  late final _appPlaybackStates = Stream<PlaybackState>.multi((listener) {
    final subscription = _appStates.stream.listen(
      listener.add,
      onDone: listener.close,
    );
    listener.onCancel = subscription.cancel;
    listener.add(_appState);
  }, isBroadcast: true);
  final _engineEvents = StreamController<PlaybackEngineEvent>.broadcast();

  /// 引擎状态事件流：每次发布的状态都附带原始曲目 key 与播放代际。
  Stream<PlaybackEngineEvent> get engineEvents => _engineEvents.stream;
  SongKey? _originalKey;
  int? _playbackGeneration;

  /// 系统从位置时间戳和倍速推算进度，只有控制状态或时间锚点变化时同步。
  void _emitState(PlaybackState state, {bool forceSystem = false}) {
    final published = playbackState.value;
    if (forceSystem ||
        published.playing != state.playing ||
        published.processingState != state.processingState ||
        published.speed != state.speed ||
        published.errorMessage != state.errorMessage ||
        !listEquals(published.controls, state.controls) ||
        !setEquals(published.systemActions, state.systemActions)) {
      playbackState.add(state);
    }
    _emitAppState(state);
  }

  /// 应用侧持续接收实际进度与引擎代际，歌词和进度条可独立跟随。
  void _emitAppState(PlaybackState state) {
    _appState = state;
    _appStates.add(state);
    final key = _originalKey;
    final generation = _playbackGeneration;
    if (key != null && generation != null && !_engineEvents.isClosed) {
      _engineEvents.add(
        PlaybackEngineEvent(key, generation, _operation, state),
      );
    }
  }

  /// 当前能应用音效的播放会话。
  int? get _effectSession => _manageIosSession
      ? _iosFileState?.operation
      : _player.androidAudioSessionId;
  final _effectSessionChanges = StreamController<int?>.broadcast();
  Stream<int?> get audioSessionIds => Stream<int?>.multi((listener) {
    listener.add(_effectSession);
    final subscription = _effectSessionChanges.stream.listen(
      listener.add,
      onDone: listener.close,
    );
    listener.onCancel = subscription.cancel;
  }, isBroadcast: true).distinct();
  final _subscriptions = <StreamSubscription<Object?>>[];
  PlaybackUrlResolver? _resolver;
  Future<Uri?> Function(SongKey)? resolveLocalArtwork;
  AudioFileCache? _cache;
  bool Function()? _autoCache;
  CachingAudioSource? _cacheSource;
  AudioCacheLease? _cacheLease;
  ResolvedTrackResource? _completedCacheCandidate;
  int? _firstAudibleAt;

  /// 绑定音频文件缓存及“自动缓存”开关读取器。
  void bindCache(AudioFileCache cache, bool Function() enabled) {
    _cache = cache;
    _autoCache = enabled;
  }

  Future<void> _preloadAudio(
    PlaybackPreparation preparation,
    CancellationSignal cancellation,
  ) async {
    final cache = _cache;
    final resolved = preparation.resolvedResource;
    if (!_manageIosSession ||
        _autoCache?.call() != true ||
        cache == null ||
        resolved == null) {
      return;
    }
    final uri = Uri.tryParse(resolved.url);
    if (uri == null ||
        _isAdaptiveStream(uri) ||
        !(uri.isScheme('http') || uri.isScheme('https'))) {
      return;
    }
    await cache.cacheStream(
      preparation.resourceTrack,
      resolved,
      originalTrack: preparation.originalTrack,
      cancellation: cancellation,
    );
  }

  void _cacheCompletedTrack() {
    final candidate = _completedCacheCandidate;
    _completedCacheCandidate = null;
    final cache = _cache;
    if (candidate == null || cache == null || _autoCache?.call() != true) {
      return;
    }
    final duration = _player.duration ?? Duration.zero;
    final track = candidate.resourceTrack;
    final catalogDuration = track.duration ?? Duration.zero;
    // 已播完曲目的独立缓存不会阻塞自动切歌。
    unawaited(
      cache
          .cacheStream(
            track,
            candidate.resolvedUrl,
            originalTrack: candidate.originalTrack,
            expectedDuration: duration > catalogDuration
                ? duration
                : catalogDuration,
            playedAt: _firstAudibleAt,
          )
          .catchError((Object _) => _diagnostic('音频缓存写入失败')),
    );
  }

  /// 查询曲目对应的缓存文件租约；缓存缺失或异常时返回 null，不阻塞播放。
  Future<AudioCacheLease?> acquireCached(
    Track track,
    AudioQuality? quality, {
    bool includeOriginal = true,
  }) async {
    try {
      return await _cache?.acquire(
        track,
        quality,
        includeOriginal: includeOriginal,
      );
    } catch (_) {
      return null;
    }
  }

  /// 原子地接管当前缓存源与租约，把生命周期移交给调用方，
  /// 避免换源过程中被重复释放或提前释放。
  (CachingAudioSource?, AudioCacheLease?) _takeCache() {
    final taken = (_cacheSource, _cacheLease);
    _cacheSource = null;
    _cacheLease = null;
    return taken;
  }

  /// 释放租约并关闭缓存源；关闭失败必须被吞掉，否则无法继续切换播放源。
  Future<void> _releaseTaken(
    (CachingAudioSource?, AudioCacheLease?) taken,
  ) async {
    taken.$2?.release();
    try {
      await taken.$1?.close();
    } catch (_) {
      /* 必须始终保持可以切换播放源。 */
    }
  }

  /// 释放当前持有的缓存源与租约。
  Future<void> _releaseCache() => _releaseTaken(_takeCache());

  Duration _position = Duration.zero;
  int _operation = 0;

  /// 引擎当前操作序号，每次换源/停止递增，用于作废在途结果。
  int get operation => _operation;
  String? _playbackError;
  bool _trackLoaded = false;
  bool _favorite = false;
  CancellationSignal? _resolutionCancellation;

  /// 更新收藏状态并同步到媒体条目的 heart 评分与按钮图标。
  void setFavorite(bool favorite) {
    if (_favorite == favorite) return;
    _favorite = favorite;
    final item = mediaItem.value;
    if (item != null) {
      mediaItem.add(item.copyWith(rating: Rating.newHeartRating(favorite)));
    }
    _publishState();
  }

  /// 绑定曲目标资源解析器（远端 URL 解析）。
  void bindResolver(PlaybackUrlResolver resolver) {
    _resolver = resolver;
  }

  /// 把系统音频会话配置为音乐播放场景，决定与其他应用的打断/共存策略。
  Future<void> configureSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    if (_manageIosSession) {
      _iosSession = session;
      _subscriptions.add(
        const EventChannel('noramusic/ios_audio_session')
            .receiveBroadcastStream()
            .cast<String>()
            .listen(
              (event) => unawaited(_handleSessionEvent(event)),
              onError: (Object _) => _diagnostic('iOS 音频会话事件不可用'),
            ),
      );
    }
  }

  final bool _manageIosSession;
  AudioSession? _iosSession;
  int _playIntent = 0;
  int? _interruptedOperation;
  bool _wantsIosPlayback = false;
  Stopwatch? _iosFileRestart;

  Future<void> _handleSessionEvent(String event) async {
    _diagnostic(
      'iOS 音频会话变化',
      details: 'event=$event; positionMs=${_position.inMilliseconds}',
    );
    try {
      switch (event) {
        case 'interrupted':
          if (_wantsIosPlayback && _trackLoaded) {
            _interruptedOperation = _operation;
            _playIntent++;
            await _pauseEngine();
          }
        case 'resume':
          if (_interruptedOperation == _operation && _trackLoaded) {
            _interruptedOperation = null;
            await localPlay();
          }
        case 'routeLost':
          await pause();
        case 'reset':
          await pause();
          await _iosSession?.configure(const AudioSessionConfiguration.music());
        case 'stayPaused':
          if (_interruptedOperation == _operation) {
            _wantsIosPlayback = false;
            _interruptedOperation = null;
          }
      }
    } catch (_) {
      _diagnostic('iOS 音频会话切换失败');
    }
  }

  Future<void> _recoverIosFilePlayback(int operation) async {
    _diagnostic(
      'iOS 本地音频输出配置变化',
      details: 'positionMs=${_position.inMilliseconds}',
    );
    final intent = _playIntent;
    // Allow the audio-session channel to deliver a concurrent suspension or route loss.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (operation != _operation ||
        intent != _playIntent ||
        !_trackLoaded ||
        !_wantsIosPlayback ||
        _interruptedOperation != null) {
      return;
    }
    // Avoid a restart loop if the output keeps changing before audio can resume.
    final lastRestart = _iosFileRestart;
    if (lastRestart == null || lastRestart.elapsed >= const Duration(seconds: 1)) {
      _iosFileRestart = Stopwatch()..start();
      try {
        await _activateAndPlay(operation);
        return;
      } catch (_) {
        if (operation != _operation || _playIntent != intent + 1) return;
      }
    }
    _wantsIosPlayback = false;
    _diagnostic('iOS 本地音频恢复失败');
    _playbackError = '音频输出发生变化，请重试';
    _publishState();
  }

  Future<void> _activateAndPlay(int operation, {bool fadeIn = false}) async {
    final session = _iosSession;
    final intent = ++_playIntent;
    if (session != null) {
      _wantsIosPlayback = true;
      try {
        final activated = await session.setActive(true);
        if (operation != _operation || intent != _playIntent) return;
        if (!activated) throw StateError('iOS audio session unavailable');
      } catch (_) {
        if (operation != _operation || intent != _playIntent) return;
        _wantsIosPlayback = false;
        rethrow;
      }
    }
    if (fadeIn && _trackFadesEnabled && roomControl == null) {
      await _setFadeGain(0);
      if (operation != _operation || intent != _playIntent) return;
      _fadeInWhenReady = _trackFadesEnabled;
    }
    unawaited(
      (_usesIosFilePlayer ? _iosFilePlayer!.play() : _player.play()).catchError(
        (Object error) {
          if (operation != _operation || intent != _playIntent) return;
          _cancelTrackFades();
          unawaited(_setFadeGain(1));
          if (_manageIosSession) {
            _wantsIosPlayback = false;
            _diagnostic(
              'iOS 音频引擎启动失败',
              details: 'engine=${_usesIosFilePlayer ? 'file' : 'stream'}',
            );
          }
          _playbackError = error is PlayerException
              ? '音频播放失败（${error.code}），请重试'
              : '音频播放失败，请重试';
          _publishState();
        },
      ),
    );
  }

  Future<void> _pauseEngine() async {
    final operation = _operation;
    final intent = _playIntent;
    _cancelTrackFades();
    _overlap.cancel();
    try {
      await (_usesIosFilePlayer ? _iosFilePlayer!.pause() : _player.pause());
    } finally {
      if (operation == _operation && intent == _playIntent) {
        await _setFadeGain(1);
      }
    }
  }

  Future<void> _stopEngines(int operation) async {
    await _activeLane.stop(operation);
  }

  /// 加载并播放曲目标资源：优先使用本地 URI（下载或缓存文件），
  /// 否则使用已解析资源或调用解析器获取远端 URL；负责缓存租约交接、
  /// 操作序号与取消校验，并在就绪后发布媒体条目与播放状态。
  /// `startPlaying=false` 用于预加载/房间场景，仅加载不播出。
  Future<void> playTrack(
    Track track, {
    AudioQuality? preferred,
    Uri? localUri,
    CancellationSignal? cancellation,
    AudioCacheLease? cacheLease,
    bool startPlaying = true,
    bool fadeIn = false,
    Track? originalTrack,
    ResolvedTrackUrl? resolvedResource,
    int? generation,
  }) async {
    final resolver = _resolver;
    if (localUri == null && resolver == null && resolvedResource == null) {
      throw StateError('Track resolver has not been bound');
    }
    final operation = ++_operation;
    _cancelTrackFades();
    _overlap.cancel();
    _loadedLocalFile = null;
    _interruptedOperation = null;
    _wantsIosPlayback = false;
    _iosFileRestart = null;
    _completedCacheCandidate = null;
    _firstAudibleAt = null;
    _originalKey = (originalTrack ?? track).key;
    _playbackGeneration = generation;
    _resolutionCancellation?.cancel();
    final resolutionCancellation = _resolutionCancellation =
        cancellation ?? CancellationSignal();
    _playbackError = null;
    _trackLoaded = false;
    if (cancellation != null) {
      unawaited(
        cancellation.whenCancelled.then((_) {
          if (operation == _operation && !_trackLoaded) {
            final stopped = ++_operation;
            unawaited(_stopEngines(stopped).catchError((Object _) {}));
          }
        }),
      );
    }
    mediaItem.add(null);
    final Uri uri;
    ResolvedTrackUrl? resolved;
    final previousCache = _takeCache();
    try {
      await _stopEngines(operation);
      await _releaseTaken(previousCache);
      if (operation != _operation) {
        cacheLease?.release();
        return;
      }
      await _setFadeGain(1);
      if (operation != _operation) {
        cacheLease?.release();
        return;
      }
      final lease =
          cacheLease ??
          (localUri == null ? null : await _cache?.acquireFile(localUri));
      if (operation != _operation) {
        lease?.release();
        return;
      }
      _cacheLease = lease;
      if (localUri != null) {
        uri = localUri;
      } else {
        resolved =
            resolvedResource ??
            await resolver!.resolve(
              track,
              preferred: preferred,
              cancellation: resolutionCancellation,
            );
        uri = Uri.parse(resolved.url);
      }
    } finally {
      if (identical(_resolutionCancellation, resolutionCancellation)) {
        _resolutionCancellation = null;
      }
      if (cancellation == null) resolutionCancellation.cancel();
    }
    if (operation != _operation) return;
    if (localUri != null &&
        (!uri.isScheme('file') || !await File.fromUri(uri).exists())) {
      await _releaseCache();
      throw FileSystemException('本地音频已移动或被清理');
    }
    if (operation != _operation) return;

    _position = Duration.zero;
    final original = originalTrack ?? track;
    final cover = track.coverUrl ?? original.coverUrl;
    mediaItem.add(_trackItem(track, original, generation));
    if (_manageIosSession) {
      unawaited(
        _publishIosArtwork(
          original.key,
          operation,
          remoteCover: cover,
          hasLocalAudio: localUri?.isScheme('file') == true,
        ),
      );
    }
    // 一旦确定媒体会话身份就立即发布。部分 Android 版本依据第一对
    // 自洽的“媒体条目 + 播放状态”创建通知/锁屏卡片；若等待 ExoPlayer
    // 的源回调，在资源解析或缓冲期间可能导致卡片不出现。
    _publishState(forceSystem: true);
    try {
      final cache = _cache;
      final isAdaptiveStream = _isAdaptiveStream(uri);
      // 汽水缓冲期间切歌会截断本地缓存代理的 Content-Length 响应。
      // 用原生播放器读取在线地址，播完后再单独校验并写入缓存。
      final cacheAfterCompletion =
          _manageIosSession || resolved?.platform == SourceCode.qs;
      // LX 可能返回 HTTP 音频文件。回环代理保留原始 URL，并向服务器
      // 请求未压缩的响应，以保留 AVPlayer 的字节范围读取。
      final uriSource = AudioSource.uri(
        uri,
        headers:
            _manageIosSession &&
                resolved != null &&
                !isAdaptiveStream &&
                uri.isScheme('http')
            ? const {HttpHeaders.acceptEncodingHeader: 'identity'}
            : null,
      );
      AudioSource source = uriSource;
      if (resolved != null &&
          cache != null &&
          _autoCache?.call() == true) {
        if (uri.isScheme('file')) {
          AudioCacheLease? lease;
          try {
            lease = await cache.cacheFile(
              track,
              resolved,
              originalTrack: original,
              canWrite: () => operation == _operation &&
                  cancellation?.isCancelled != true &&
                  _autoCache?.call() == true,
            );
          } catch (_) {
            _diagnostic('本机音频缓存写入失败');
          }
          if (operation != _operation) {
            lease?.release();
            return;
          }
          if (lease != null) {
            _cacheLease = lease;
            source = AudioSource.uri(lease.file.uri);
          }
        } else if (!cacheAfterCompletion && !isAdaptiveStream) {
          final cachedSource = _cacheSource = cache.source(
            track,
            resolved,
            originalTrack: original,
          );
          final ready = await cachedSource.prepareForPlayback();
          if (operation != _operation || !ready) {
            if (identical(_cacheSource, cachedSource)) _cacheSource = null;
            await _releaseTaken((cachedSource, null));
            if (operation != _operation) return;
          } else {
            source = cachedSource;
          }
        }
      }
      Duration? duration;
      _loadElapsed = Stopwatch()..start();
      _readyLogged = false;
      _playingLogged = false;
      // 首次播放时让 ExoPlayer 立即开始消费缓冲。若开启 preload，
      // 调用 play() 前会先等待媒体探测；房间/预准备播放保持 preload
      // 开启，以便提前进入就绪状态。
      final preload = source is! CachingAudioSource || !startPlaying;
      final scheme = source is UriAudioSource ? source.uri.scheme : uri.scheme;
      _diagnostic(
        'setAudioSource 开始',
        details:
            'source=${source is CachingAudioSource ? 'cache' : 'uri'}; '
            'scheme=$scheme; preload=$preload',
      );
      try {
        final filePlayer = _iosFilePlayer;
        if (filePlayer != null && source is UriAudioSource && source.uri.isScheme('file')) {
          try {
            duration = await filePlayer.load(source.uri, operation);
          } on PlatformException {
            _diagnostic('iOS 本地音效引擎无法读取此文件');
          }
        }
        if (operation != _operation) return;
        duration ??= await _player
            .setAudioSource(source, preload: preload)
            .timeout(const Duration(seconds: 15));
        _diagnostic(
          'setAudioSource 结束',
          details: _manageIosSession
              ? 'result=success; engine=${_usesIosFilePlayer ? 'file' : 'stream'}'
              : 'result=success',
        );
      } catch (error) {
        _diagnostic(
          'setAudioSource 结束',
          details: error is PlayerException
              ? 'result=failure; code=${error.code}'
              : 'result=failure',
        );
        if (operation != _operation ||
            source is! CachingAudioSource ||
            !_isStreamSourceCompatibilityError(error)) {
          rethrow;
        }
        await _releaseCache();
        _playbackError = null;
        _diagnostic('自定义音源兼容性回退', details: 'source=uri');
        _diagnostic(
          'setAudioSource 开始',
          details: 'source=uri; fallback=true; preload=$startPlaying',
        );
        try {
          duration = await _player
              .setAudioSource(uriSource, preload: startPlaying)
              .timeout(const Duration(seconds: 15));
          _diagnostic('setAudioSource 结束', details: 'result=success');
        } catch (_) {
          _diagnostic('setAudioSource 结束', details: 'result=failure');
          rethrow;
        }
      }
      if (operation != _operation) return;
      _loadedLocalFile = localUri;
      _trackLoaded = true;
      _updateMediaDuration(duration ?? _player.duration);
      if (cacheAfterCompletion &&
          cache != null &&
          resolved != null &&
          !isAdaptiveStream &&
          (uri.isScheme('http') || uri.isScheme('https'))) {
        _completedCacheCandidate = ResolvedTrackResource(
          originalTrack: original,
          resourceTrack: track,
          resolvedUrl: resolved,
        );
      }
      if (startPlaying) {
        await _activateAndPlay(operation, fadeIn: fadeIn);
      }
    } catch (_) {
      if (operation == _operation) {
        _completedCacheCandidate = null;
        final previousCache = _takeCache();
        await _stopEngines(operation);
        await _releaseTaken(previousCache);
        rethrow;
      }
    }
  }

  MediaItem _trackItem(Track track, Track original, int? generation) {
    final cover = track.coverUrl ?? original.coverUrl;
    return MediaItem(
      id: original.key.toString(),
      title: original.title,
      artist: original.artists.map((artist) => artist.name).join(' / '),
      album: original.album?.title,
      duration: track.duration,
      artUri: cover,
      artHeaders: cover == null ? null : _mediaArtworkHeaders,
      rating: Rating.newHeartRating(_favorite),
      extras: {
        'resourceKey': track.key.toString(),
        'playbackGeneration': ?generation,
      },
    );
  }

  void _updateMediaArtwork(Track track, int generation) {
    final item = mediaItem.value;
    final cover = track.coverUrl;
    if (item == null ||
        item.id != track.key.toString() ||
        item.extras?['playbackGeneration'] != generation ||
        item.artUri != null ||
        cover == null) {
      return;
    }
    mediaItem.add(
      item.copyWith(artUri: cover, artHeaders: _mediaArtworkHeaders),
    );
    if (_manageIosSession) {
      unawaited(
        _publishIosArtwork(
          track.key,
          _operation,
          remoteCover: cover,
          hasLocalAudio: _usesIosFilePlayer,
        ),
      );
    }
  }

  Future<void> _publishIosArtwork(
    SongKey key,
    int operation, {
    required Uri? remoteCover,
    required bool hasLocalAudio,
  }) async {
    try {
      final local = hasLocalAudio ? await resolveLocalArtwork?.call(key) : null;
      if (operation != _operation) return;
      final cover =
          local ?? await _loadKuwoOriginalArtwork(remoteCover, operation);
      final item = mediaItem.value;
      if (cover != null &&
          operation == _operation &&
          item?.id == key.toString()) {
        mediaItem.add(item!.copyWith(artUri: cover, artHeaders: null));
      }
    } catch (_) {
      // 取图失败时保留已经发布的封面和媒体条目。
    }
  }

  Future<Uri?> _loadKuwoOriginalArtwork(Uri? cover, int operation) async {
    final original = CatalogCoverParser.kuwoOriginalCoverUri(cover);
    if (original == null) return null;
    final candidates = [
      original,
      if (original.isScheme('https') &&
          original.path.startsWith('/star/albumcover/') &&
          !original.hasQuery &&
          const {
            'img1.kuwo.cn',
            'img3.kuwo.cn',
            'img4.kuwo.cn',
          }.contains(original.host))
        original.replace(host: 'img2.kuwo.cn'),
    ];
    for (final uri in candidates) {
      if (operation != _operation) return null;
      try {
        final file = await AudioService.cacheManager
            .getSingleFile(uri.toString(), headers: _mediaArtworkHeaders)
            .timeout(const Duration(seconds: 5));
        if (operation != _operation) return null;
        if (await file.length() <= maximumDownloadCoverBytes &&
            hasCoverMinimumDimension(
              await file.readAsBytes(),
              minimum: minimumEmbeddedCoverDimension,
            )) {
          return file.uri;
        }
      } catch (_) {
        // 主节点不可用时尝试同一张图的备用地址。
      }
    }
    return null;
  }

  /// 判断是否为自定义流式音源的兼容错误（部分设备/版本不支持
  /// CachingAudioSource 的流实现），用于决定是否回退为纯 URI 音源。
  bool _isStreamSourceCompatibilityError(Object error) {
    if (error is! PlayerException) return false;
    final message = error.message?.toLowerCase() ?? '';
    return message.contains('streamaudiosource') ||
        message.contains('custom stream audio source');
  }

  /// 媒体会话“播放”指令：优先转发给房间或本地状态控制器，
  /// 无回调时直接操作引擎。
  @override
  Future<void> play() async {
    final room = roomControl;
    if (room != null) {
      await room('room.play', null);
      return;
    }
    if (_playing) return;
    final restore = restorePlayback;
    if (!_trackLoaded && restore != null) {
      await restore();
      return;
    }
    final control = localControl;
    if (control != null) {
      await control('play', null);
      // 正常路径下 Flutter 状态控制器会通过该回调恢复引擎。
      // 当控制器已被重建或暂时不同步、但当前资源仍在已加载状态时，
      // 让媒体会话指令保持自愈能力。
      if (_trackLoaded && !_playing) await localPlay();
      return;
    }
    await localPlay();
  }

  /// 直接让引擎播放；仅在曲目已加载后生效，错误写入播放状态。
  Future<void> localPlay({bool fadeIn = false}) async {
    if (!_trackLoaded) return;
    final operation = _operation;
    _interruptedOperation = null;
    _iosFileRestart = null;
    try {
      await _activateAndPlay(operation, fadeIn: fadeIn);
    } catch (_) {
      if (operation != _operation) return;
      _playbackError = '当前无法启动音频会话，请重试';
      _publishState();
    }
  }

  /// 媒体会话“暂停”指令：优先转发给房间或本地状态控制器。
  @override
  Future<void> pause() async {
    final room = roomControl;
    if (room != null) {
      await room('room.pause', null);
      return;
    }
    final control = localControl;
    if (control != null) {
      await control('pause', null);
      return;
    }
    await localPause();
  }

  /// 直接暂停引擎。
  Future<void> localPause() async {
    _playIntent++;
    _interruptedOperation = null;
    _wantsIosPlayback = false;
    await _pauseEngine();
  }

  /// 媒体会话“跳转”指令：房间 → 本地控制器 → 直接引擎跳转。
  @override
  Future<void> seek(Duration position) =>
      roomControl?.call('room.seek', position) ??
      localControl?.call('seek', position) ??
      localSeek(position);

  /// 直接让引擎跳转到指定位置。
  Future<void> localSeek(Duration position) async {
    final operation = _operation;
    _cancelTrackFades();
    _overlap.timelineChanging = true;
    _overlap.finishTail();
    try {
      await _setFadeGain(1);
      if (operation != _operation) return;
      if (_usesIosFilePlayer) {
        await _iosFilePlayer!.seek(position);
      } else {
        await _player.seek(position);
      }
      if (operation != _operation) return;
      _cancelTrackEndTimer();
      _position = _iosFileState?.position ?? _player.position;
    } finally {
      _overlap.timelineChanging = false;
      if (operation == _operation) _publishState(forceSystem: true);
    }
  }

  /// 媒体会话“停止”指令：优先委托本地状态控制器。
  @override
  Future<void> stop() => localControl?.call('stop', null) ?? localStop();

  /// 媒体会话“上一首”指令：无本地控制器时走 QueueHandler 默认实现。
  @override
  Future<void> skipToPrevious() async {
    final control = localControl;
    if (control != null) {
      await control('previous', null);
      return;
    }
    await super.skipToPrevious();
  }

  /// 媒体会话“下一首”指令：无本地控制器时走 QueueHandler 默认实现。
  @override
  Future<void> skipToNext() async {
    final control = localControl;
    if (control != null) {
      await control('next', null);
      return;
    }
    await super.skipToNext();
  }

  /// 收藏按钮入口：兼容各 Android 版本渲染快进动作的位置。
  @override
  Future<void> fastForward() async {
    // audio_service 在 Android 12 及以下把快进控件渲染为原生通知动作，
    // 在 Android 13+ 渲染为媒体会话自定义槽位。NoraMusic 不对外提供
    // 快进功能，因此在所有 Android 世代把该兼容动作复用为收藏按钮。
    await _requestFavorite('favorite', null);
  }

  /// 媒体会话自定义动作：处理“favorite”，其余交给父类。
  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    if (name == 'favorite') {
      await _requestFavorite('favorite', extras);
      return null;
    }
    return super.customAction(name, extras);
  }

  /// 系统媒体会话的 heart 评分变更：映射为收藏添加/移除动作。
  @override
  Future<void> setRating(Rating rating, [Map<String, dynamic>? extras]) async {
    if (!rating.isRated() || rating.getRatingStyle() != RatingStyle.heart) {
      return;
    }
    await _requestFavorite(
      rating.hasHeart() ? 'favorite.add' : 'favorite.remove',
      extras,
    );
  }

  /// 把收藏操作委托给本地状态控制器；校验 mediaId 防止跨曲目误操作。
  Future<void> _requestFavorite(
    String action,
    Map<String, dynamic>? extras,
  ) async {
    final item = mediaItem.value;
    final control = localControl;
    if (item == null || control == null) return;
    // 为上一首曲目创建的通知不得收藏当前曲目。
    final requestedId = extras?['mediaId'];
    if (requestedId != null && requestedId != item.id) return;
    // 收藏库才是权威来源，它通过 setFavorite 发布最终状态；
    // 不要在音频 handler 里再翻转一份乐观副本。
    await control(action, null);
  }

  /// 停止引擎并清理：递增操作序号、取消在途解析、释放缓存并复位位置。
  Future<void> localStop({bool fadeOut = false}) async {
    final fade =
        fadeOut && _trackFadesEnabled && _trackLoaded && _readyAndPlaying;
    final operation = ++_operation;
    _cancelTrackFades();
    _overlap.cancel();
    _loadedLocalFile = null;
    _playIntent++;
    _interruptedOperation = null;
    _wantsIosPlayback = false;
    _playbackError = null;
    _resolutionCancellation?.cancel();
    _resolutionCancellation = null;
    _completedCacheCandidate = null;
    _firstAudibleAt = null;
    _trackLoaded = false;
    if (fade) {
      await _rampFadeGain(0, _fadeOutDuration);
      if (operation != _operation) return;
    }
    final previousCache = _takeCache();
    await _stopEngines(operation);
    await _releaseTaken(previousCache);
    if (operation != _operation) return;
    await _setFadeGain(1);
    final session = _iosSession;
    if (session != null && operation == _operation) {
      mediaItem.add(null);
      try {
        await session.setActive(
          false,
          avAudioSessionSetActiveOptions:
              AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation,
        );
      } catch (_) {
        _diagnostic('iOS 音频会话释放失败');
      }
    }
    if (operation != _operation) return;
    _position = Duration.zero;
    _publishState();
  }

  /// 设置播放倍速。
  @override
  Future<void> setSpeed(double speed) async {
    await _iosFilePlayer?.setSpeed(speed);
    await _player.setSpeed(speed);
    _position = _iosFileState?.position ?? _player.position;
    _cancelTrackEndTimer();
    _overlap.cancelTimer();
    _publishState();
  }

  /// 设置播放音量，钳制到 0.0–1.0。
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0).toDouble();
    await _applyVolume();
  }

  static const _fadeOutDuration = Duration(milliseconds: 250);
  static const _fadeInDuration = Duration(milliseconds: 350);
  static const _fadeStep = Duration(milliseconds: 20);
  bool _trackFadesEnabled = false;
  bool _fadeInWhenReady = false;
  bool _fadingAtEnd = false;
  Timer? _trackEndTimer;
  int _fadeRevision = 0;
  double _fadeGain = 1;
  late double _volume;
  TrackTransitionMode _transitionMode = TrackTransitionMode.shortFade;

  /// 更换自动过渡方式，正在播放的曲目可以重新准备下一首。
  void setTrackTransitionMode(TrackTransitionMode mode) {
    if (_transitionMode == mode) return;
    _transitionMode = mode;
    _overlap.cancelPrepared();
    _updateTrackFades();
  }

  /// 立即应用淡入淡出的本机偏好。
  void setTrackFadesEnabled(bool enabled) {
    if (_trackFadesEnabled == enabled) return;
    _trackFadesEnabled = enabled;
    if (enabled) {
      _updateTrackFades();
    } else {
      _cancelTrackFades();
      _overlap.cancel();
      if (_trackLoaded) unawaited(_setFadeGain(1));
    }
  }

  Future<void> _applyVolume() async {
    await Future.wait([
      _activeLane.setVolume(_volume * _fadeGain),
      if (_overlap.tail case final tail?)
        tail.lane.setVolume(_volume * tail.gain),
    ]);
  }

  Future<void> _setFadeGain(double gain) async {
    if (gain == _fadeGain) return;
    _fadeGain = gain;
    try {
      await _applyVolume();
    } catch (_) {
      _diagnostic('切歌音量更新失败');
    }
  }

  Future<void> _rampFadeGain(double target, Duration duration) async {
    final revision = ++_fadeRevision;
    final start = _fadeGain;
    if (start == target) return;
    final clock = Stopwatch()..start();
    var remaining = duration;
    while (revision == _fadeRevision) {
      await Future<void>.delayed(remaining < _fadeStep ? remaining : _fadeStep);
      if (revision != _fadeRevision) return;
      remaining = duration - clock.elapsed;
      if (remaining <= Duration.zero) {
        await _setFadeGain(target);
        return;
      }
      final fraction = 1 - remaining.inMicroseconds / duration.inMicroseconds;
      await _setFadeGain(start + (target - start) * fraction);
    }
  }

  void _cancelTrackEndTimer() {
    _trackEndTimer?.cancel();
    _trackEndTimer = null;
  }

  void _cancelTrackFades() {
    _cancelTrackEndTimer();
    _fadeRevision++;
    _fadeInWhenReady = false;
    _fadingAtEnd = false;
  }

  void _updateTrackFades() {
    _overlap.update();
    if (!_trackLoaded || !_trackFadesEnabled || roomControl != null) return;
    if (!_readyAndPlaying) {
      _cancelTrackEndTimer();
      if (_fadingAtEnd && _processing != ProcessingState.completed) {
        _cancelTrackFades();
        unawaited(_setFadeGain(1));
      }
      return;
    }
    if (_fadeInWhenReady) {
      _fadeInWhenReady = false;
      unawaited(_rampFadeGain(1, _fadeInDuration));
    }
    if (_overlap.armed || _trackEndTimer != null || _fadingAtEnd) return;
    final remaining = _timeToTrackEnd(
      _iosFileState?.position ?? _player.position,
    );
    if (remaining != null) _scheduleTrackEndFade(remaining);
  }

  Duration? _timeToTrackEnd(Duration position) {
    final duration = _iosFileState?.duration ?? _player.duration;
    final speed = _player.speed;
    if (duration == null || speed <= 0 || !speed.isFinite) return null;
    final timeScale = 1 / speed;
    if (duration * timeScale <= _fadeInDuration + _fadeOutDuration ||
        position >= duration) {
      return null;
    }
    return (duration - position) * timeScale;
  }

  void _scheduleTrackEndFade(Duration remaining) {
    _trackEndTimer = Timer(remaining - _fadeOutDuration, () {
      unawaited(_fadeAtTrackEnd());
    });
  }

  Future<void> _fadeAtTrackEnd() async {
    final timer = _trackEndTimer;
    Duration? position;
    try {
      position = _usesIosFilePlayer
          ? await _iosFilePlayer!.currentPosition()
          : _player.position;
    } catch (_) {
      _diagnostic('读取曲尾位置失败');
    }
    if (timer != _trackEndTimer) return;
    _trackEndTimer = null;
    if (!_trackLoaded ||
        !_readyAndPlaying ||
        roomControl != null ||
        position == null) {
      return;
    }
    // 后台的 iOS 文件引擎不推送进度。淡出前读取实际位置，确认歌曲将结束。
    final remaining = _timeToTrackEnd(position);
    if (remaining == null) return;
    if (remaining > _fadeOutDuration + _fadeStep) {
      _scheduleTrackEndFade(remaining);
    } else {
      _fadingAtEnd = true;
      await _rampFadeGain(0, remaining);
    }
  }

  /// 把引擎探测到的有效时长同步到媒体条目（跳过空或非法时长）。
  void _updateMediaDuration(Duration? duration) {
    final item = mediaItem.value;
    if (item == null || duration == null || duration <= Duration.zero) return;
    if (item.duration != duration) {
      mediaItem.add(item.copyWith(duration: duration));
    }
  }

  /// 把引擎状态映射为媒体会话的 PlaybackState 并发布；
  /// 存在播放错误时优先发布错误态。
  void _publishState({bool forceSystem = false}) {
    if (_playbackError case final message?) {
      _emitState(
        _appState.copyWith(
          processingState: AudioProcessingState.error,
          playing: false,
          errorMessage: message,
        ),
        forceSystem: forceSystem,
      );
      return;
    }
    final ios = _iosFileState;
    final playing = _playing;
    final processing = switch (_processing) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
    _updateTrackFades();
    if (_trackLoaded &&
        playing &&
        processing == AudioProcessingState.ready &&
        _firstAudibleAt == null) {
      final playedAt = _firstAudibleAt = DateTime.now().millisecondsSinceEpoch;
      _cacheSource?.markPlayed(playedAt);
      final file = _cacheLease?.file;
      final cache = _cache;
      if (file != null && cache != null) {
        unawaited(cache.recordPlayed(file, playedAt).catchError((Object _) {}));
      }
    }
    // 包括只先发 PlaybackEvent 的引擎，在通知上层切歌之前交接缓存。
    if (_trackLoaded && processing == AudioProcessingState.completed) {
      _cacheCompletedTrack();
    }
    _emitState(
      PlaybackState(
        controls: [
          if (!_manageIosSession)
            MediaControl(
              androidIcon: _favorite
                  ? 'drawable/ic_favorite'
                  : 'drawable/ic_favorite_border',
              label: _favorite ? '取消收藏' : '收藏歌曲',
              action: MediaAction.fastForward,
            ),
          MediaControl.skipToPrevious,
          // audio_service 在 Android 上把 play 动作映射为 KEYCODE_MUTE，
          // 部分设备会在其到达媒体会话前直接丢弃。保留与状态匹配的图标，
          // 但派发标准的切换按键。
          if (_manageIosSession)
            playing ? MediaControl.pause : MediaControl.play
          else
            (playing ? MediaControl.pause : MediaControl.play).copyWith(
              action: MediaAction.playPause,
            ),
          MediaControl.skipToNext,
        ],
        systemActions: {
          MediaAction.skipToPrevious,
          MediaAction.skipToNext,
          if (!_manageIosSession ||
              (mediaItem.value?.duration ?? Duration.zero) > Duration.zero)
            MediaAction.seek,
          if (!_manageIosSession) ...const {
            MediaAction.seekForward,
            MediaAction.seekBackward,
          },
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processing,
        playing: playing,
        updatePosition: _position,
        bufferedPosition: ios?.duration ?? _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: 0,
      ),
      forceSystem: forceSystem,
    );
  }

  /// 销毁 handler：作废旧操作、取消全部订阅，释放引擎、事件流与缓存。
  Future<void> dispose() async {
    ++_operation;
    _cancelTrackFades();
    _trackLoaded = false;
    _completedCacheCandidate = null;
    _resolutionCancellation?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _overlap.dispose();
    await _primaryLane.dispose(_operation);
    await _secondaryLane?.dispose(_operation);
    await _effectSessionChanges.close();
    await _appStates.close();
    await _engineEvents.close();
    await _releaseCache();
  }
}
