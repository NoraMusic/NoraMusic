import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/animations/nora_hero.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/playlist_playback_actions.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart'
    show PanelCard, SettingsSectionHeader;
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/designsystem/track_selection.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/designsystem/animations/pressable_widget.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/features/library/application/collect_playlist.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/features/library/application/download_rules.dart';

export 'favorites_page.dart';
export 'recent_page.dart';
import 'package:noramusic/features/library/application/download_metadata.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/features/library/presentation/download_rules_panel.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';
import 'package:noramusic/features/library/presentation/library_playlist_menu.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/playlist_import.dart';
import 'package:noramusic/features/library/application/json_playlist_import.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/routing/route_pages.dart';

export 'package:noramusic/features/library/application/offline_library.dart'
    show offlineTracksProvider;

/// 曲库中的歌单条目，聚合本地创建、发现收藏、平台导入等来源的曲目列表。
final class LibraryPlaylist {
  /// 创建一个曲库歌单；[origins] 标记该歌单的来源渠道，[platform] 为平台来源编码。
  const LibraryPlaylist({
    required this.id,
    required this.title,
    this.tracks = const [],
    this.coverUrl,
    this.origins = const {PlaylistOrigin.local},
    this.platform,
    this.createdAtMs,
  });

  factory LibraryPlaylist._fromStored(
    StoredPlaylist item, {
    Uri? previousCover,
    int? previousCreatedAtMs,
  }) => LibraryPlaylist(
    id: item.id,
    title: item.title,
    tracks: item.tracks,
    coverUrl: item.coverUrl?.toString().isNotEmpty == true
        ? item.coverUrl
        : previousCover,
    origins: item.origins,
    platform: item.platform,
    createdAtMs: item.createdAtMs ?? previousCreatedAtMs,
  );

  final String id;
  final String title;
  final List<Track> tracks;
  final Uri? coverUrl;
  final Set<PlaylistOrigin> origins;
  final String? platform;
  final int? createdAtMs;

  /// 歌单来源的展示文案，把平台名与各来源标签拼接为「平台 · 来源」形式。
  String get originLabel => [
    if (platform != null) SourceChip.nameOf(platform!),
    if (origins.contains(PlaylistOrigin.collected)) '发现收藏',
    if (origins.contains(PlaylistOrigin.imported)) '平台导入',
    if (origins.contains(PlaylistOrigin.jsonImported)) 'JSON 导入',
    if (origins.contains(PlaylistOrigin.local)) '本地创建',
    if (origins.contains(PlaylistOrigin.legacyPlatform)) '收藏/导入（旧记录）',
  ].join(' · ');

  /// 复制歌单并更新指定的曲目、封面或来源集合。
  LibraryPlaylist copyWith({
    List<Track>? tracks,
    Uri? coverUrl,
    Set<PlaylistOrigin>? origins,
    int? createdAtMs,
  }) => LibraryPlaylist(
    id: id,
    title: title,
    tracks: tracks ?? this.tracks,
    coverUrl: coverUrl ?? this.coverUrl,
    origins: origins ?? this.origins,
    platform: platform,
    createdAtMs: createdAtMs ?? this.createdAtMs,
  );

  LibraryPlaylist _withFirstTrackCover() {
    final firstTrack = tracks.firstOrNull;
    if (coverUrl != null || firstTrack == null) return this;
    final cover = CatalogCoverParser.parse(
      firstTrack.coverUrl,
      source: firstTrack.key.sourceCode,
    );
    return cover == null ? this : copyWith(coverUrl: cover);
  }

  StoredPlaylist _toStored() => StoredPlaylist(
    id: id,
    title: title,
    tracks: tracks,
    coverUrl: coverUrl,
    origins: origins,
    platform: platform,
    createdAtMs: createdAtMs,
  );
}

// 内嵌封面借用本地歌曲的稳定标识。现有同步规则只投影 HTTP(S) 封面。
const _localPlaylistCoverScheme = 'nora-playlist-cover';

final _missingPlaylistCoverProvider = Provider.autoDispose
    .family<Uri?, LibraryPlaylist>((ref, playlist) {
      final firstTrack = playlist.tracks.firstOrNull;
      if (firstTrack == null) return null;

      final key = firstTrack.key;
      var cover = CatalogCoverParser.parse(
        firstTrack.coverUrl,
        source: key.sourceCode,
      );
      if (cover == null && key.sourceCode == SourceCode.local) {
        final tags = ref.watch(localEmbeddedTagsProvider(key)).asData?.value;
        if (localCover(tags?.artwork) != null) {
          cover = Uri(
            scheme: _localPlaylistCoverScheme,
            pathSegments: [key.remoteSongId],
          );
        }
      } else {
        cover ??= ref.watch(
          catalogArtworkProvider((track: firstTrack, preferResolved: false)),
        );
      }
      if (cover != null) {
        final resolved = cover;
        scheduleMicrotask(() {
          if (!ref.mounted) return;
          unawaited(
            ref
                .read(libraryProvider.notifier)
                ._rememberFirstTrackCover(playlist.id, key, resolved),
          );
        });
      }
      return cover;
    });

/// 读取歌单已保存的封面，缺图时解析并保存首曲封面。
ImageProvider? libraryPlaylistCover(
  WidgetRef ref,
  LibraryPlaylist playlist, {
  bool preferHighResolution = false,
}) {
  final cover =
      playlist.coverUrl ?? ref.watch(_missingPlaylistCoverProvider(playlist));
  if (cover == null) return null;
  if (cover.scheme == _localPlaylistCoverScheme) {
    final id = cover.pathSegments.singleOrNull;
    if (cover.hasAuthority || id == null || id.trim().isEmpty) return null;
    final key = SongKey(sourceCode: SourceCode.local, remoteSongId: id);
    final tags = ref.watch(localEmbeddedTagsProvider(key)).asData?.value;
    return localCover(tags?.artwork);
  }
  final platform = playlist.platform;
  return catalogCover(
    ref,
    cover,
    platform == null ? null : SourceCode(platform),
    preferHighResolution: preferHighResolution,
  );
}

/// 下载任务的生命周期状态：排队、解析链接、下载中、完成、失败、已取消。
enum DownloadTaskStatus {
  queued,
  resolving,
  downloading,
  completed,
  failed,
  cancelled,
}

/// 单个曲库下载任务，记录目标曲目、下载状态、落地路径与元数据写入进度。
final class DownloadTask {
  /// 创建一个下载任务；[quality] 为用户指定的目标音质，[resourceTrack] 为实际解析用的曲目。
  const DownloadTask({
    required this.id,
    required this.track,
    this.status = DownloadTaskStatus.queued,
    this.message = '等待下载',
    this.progress,
    this.path,
    this.rules = const DownloadRules(),
    this.createdAt,
    this.quality,
    this.resourceTrack,
    this.resolvedQuality,
    this.metadataStatus = 'idle',
    this.metadataMessage = '',
  });

  final String id;
  final Track track;
  final DownloadTaskStatus status;
  final String message;
  final double? progress;
  final String? path;
  final DownloadRules rules;
  final DateTime? createdAt;
  final AudioQuality? quality;
  final Track? resourceTrack;
  final String? resolvedQuality;
  final String metadataStatus;
  final String metadataMessage;

  /// 复制任务并更新状态相关字段；[clearQuality] 为 true 时强制采用传入的 [quality]（含传 null 清除）。
  DownloadTask copyWith({
    DownloadTaskStatus? status,
    String? message,
    double? progress,
    String? path,
    String? metadataStatus,
    String? metadataMessage,
    Track? resourceTrack,
    String? resolvedQuality,
    AudioQuality? quality,
    bool clearQuality = false,
  }) => DownloadTask(
    id: id,
    track: track,
    status: status ?? this.status,
    message: message ?? this.message,
    progress: (status ?? this.status) == DownloadTaskStatus.downloading
        ? progress ?? this.progress
        : null,
    path: path ?? this.path,
    rules: rules,
    createdAt: createdAt,
    quality: clearQuality ? quality : (quality ?? this.quality),
    resourceTrack: resourceTrack ?? this.resourceTrack,
    resolvedQuality: resolvedQuality ?? this.resolvedQuality,
    metadataStatus: metadataStatus ?? this.metadataStatus,
    metadataMessage: metadataMessage ?? this.metadataMessage,
  );
}

/// 曲库页业务状态容器：管理歌单集合、下载任务队列与收藏/同步进度，
/// 并通过 LibraryPersistence 将歌单和下载记录持久化到本地。
class LibraryNotifier extends Notifier<PageState<void>> {
  Future<void>? _remoteDocumentWrite;

  /// 构建初始状态：注册销毁时的任务取消逻辑，并从本地文档恢复歌单与下载记录。
  @override
  PageState<void> build() {
    ref.onDispose(() {
      for (final call in _downloadCalls.values) {
        call.cancel();
      }
      _downloadCalls.clear();
      for (final call in _metadataCalls.values) {
        call.cancel();
      }
      _metadataCalls.clear();
      for (final cancellation in _collections.values) {
        cancellation.cancel();
      }
      _collections.clear();
    });
    _restore();
    return const PageContent(null);
  }

  // 曲库歌单列表
  final _playlists = <LibraryPlaylist>[];
  // 下载任务队列
  final _downloads = <DownloadTask>[];
  // 进行中的下载服务调用，按任务 id 索引
  final _downloadCalls = <String, ServiceCall>{};
  // 进行中的元数据写入调用，按任务 id 索引
  final _metadataCalls = <String, ServiceCall>{};
  // 进行中的收藏/同步请求的取消信号，按歌单 id 索引
  final _collections = <String, CancellationSignal>{};
  // 各歌单收藏/同步已拉取的曲目数
  final _collectionProgress = <String, int>{};
  // 各歌单收藏/同步的最近一次错误信息
  final _collectionErrors = <String, String>{};
  // 正在写入持久化的歌单 id，防止取消时误删半成品
  final _savingCollections = <String>{};
  /// 指定歌单是否正在收藏或同步中。
  bool collecting(String id) => _collections.containsKey(id);
  /// 指定歌单是否正在写入持久化结果。
  bool savingCollection(String id) => _savingCollections.contains(id);
  /// 指定歌单收藏/同步已拉取的曲目数。
  int collectionProgress(String id) => _collectionProgress[id] ?? 0;
  /// 指定歌单收藏/同步的最近一次错误信息。
  String? collectionError(String id) => _collectionErrors[id];

  /// 取消指定歌单的收藏/同步请求；正在落盘时不允许取消，避免写入中断留下脏数据。
  void cancelCollection(String id) {
    if (_savingCollections.contains(id)) return;
    _collections.remove(id)?.cancel();
    _collectionProgress.remove(id);
    state = PageContent<void>(null);
  }

  /// 把平台歌单整体收藏为本地曲库歌单：拉取全部曲目、带进度回调，
  /// 完成后写入持久化；取消或超时则回滚并记录错误。
  Future<void> collectPlaylist(Playlist playlist, String source) async {
    final id = collectedPlaylistId(source, playlist.id);
    if (collecting(id) || byId(id) != null) return;
    final cancellation = CancellationSignal();
    _collections[id] = cancellation;
    _collectionErrors.remove(id);
    _collectionProgress[id] = 0;
    state = PageContent<void>(null);
    final scope = RequestScope(
      requestId: 'collect-$id-${DateTime.now().microsecondsSinceEpoch}',
      generation: 0,
      cancellation: cancellation,
      deadline: DateTime.now().toUtc().add(const Duration(minutes: 2)),
    );
    bool current() =>
        ref.mounted &&
        _collections[id] == cancellation &&
        !cancellation.isCancelled;
    var inserted = false;
    try {
      final tracks = await collectPlaylistTracks(
        ref.read(musicCatalogRepositoryProvider),
        CatalogEntityKey(
          source: SourceCode(source),
          remoteId: playlist.id,
          kind: CatalogEntityKind.playlist,
        ),
        scope,
        onProgress: (count, _) {
          if (!current()) return;
          _collectionProgress[id] = count;
          state = PageContent<void>(null);
        },
      );
      if (!current() || byId(id) != null) return;
      _savingCollections.add(id);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      _playlists.insert(
        0,
        LibraryPlaylist(
          id: id,
          title: playlist.title,
          tracks: tracks,
          coverUrl: playlist.coverUrl,
          origins: const {PlaylistOrigin.collected},
          platform: source,
          createdAtMs: nowMs,
        )._withFirstTrackCover(),
      );
      _playlistOrderUpdatedAtMs = nowMs;
      inserted = true;
      state = PageContent<void>(null);
      await _persistence.write(LibraryPersistence.id, _document().toJson());
    } catch (error) {
      if (!current()) return;
      if (inserted) {
        _playlists.removeWhere((item) => item.id == id);
        // 写入超时后回滚排队，同时保留并发场景下的其他修改。
        _persist();
      }
      _collectionErrors[id] = error is CatalogException
          ? error.error.message
          : '收藏失败，请重试';
    } finally {
      cancellation.cancel();
      if (ref.mounted && _collections[id] == cancellation) {
        _collections.remove(id);
        _collectionProgress.remove(id);
        _savingCollections.remove(id);
        state = PageContent<void>(null);
      }
    }
  }

  /// 重新拉取平台来源的本地歌单并替换其曲目列表；
  /// 纯本地创建的歌单没有同步目标，不做处理。
  Future<int?> syncPlaylist(String id) async {
    final index = _playlists.indexWhere((item) => item.id == id);
    if (index < 0 || _collections.containsKey(id)) return null;
    final playlist = _playlists[index];
    final source = playlist.platform ?? legacyPlaylistPlatform(id);
    final remoteId = _playlistRemoteId(id);
    if (source == null || remoteId == null) {
      _collectionErrors[id] = '本地歌单不支持同步';
      state = PageContent<void>(null);
      return null;
    }
    final cancellation = CancellationSignal();
    _collections[id] = cancellation;
    _collectionErrors.remove(id);
    _collectionProgress[id] = 0;
    state = PageContent<void>(null);
    final scope = RequestScope(
      requestId: 'sync-$id-${DateTime.now().microsecondsSinceEpoch}',
      generation: 0,
      cancellation: cancellation,
      deadline: DateTime.now().toUtc().add(const Duration(minutes: 2)),
    );
    bool current() =>
        ref.mounted &&
        _collections[id] == cancellation &&
        !cancellation.isCancelled;
    LibraryPlaylist? previous;
    try {
      final tracks = source == 'qs'
          ? (await ref
                    .read(playlistImportServiceProvider)
                    .preview(
                      'https://music.douyin.com/qishui/share/playlist?playlist_id=$remoteId',
                      source,
                      scope,
                      onProgress: (count) {
                        if (!current()) return;
                        _collectionProgress[id] = count;
                        state = PageContent<void>(null);
                      },
                    ))
                .tracks
          : await collectPlaylistTracks(
              ref.read(musicCatalogRepositoryProvider),
              CatalogEntityKey(
                source: SourceCode(source),
                remoteId: remoteId,
                kind: CatalogEntityKind.playlist,
              ),
              scope,
              onProgress: (count, _) {
                if (!current()) return;
                _collectionProgress[id] = count;
                state = PageContent<void>(null);
              },
            );
      if (!current()) return null;
      final currentIndex = _playlists.indexWhere((item) => item.id == id);
      if (currentIndex < 0) return null;
      _savingCollections.add(id);
      previous = _playlists[currentIndex];
      _playlists[currentIndex] = previous
          .copyWith(tracks: tracks)
          ._withFirstTrackCover();
      state = PageContent<void>(null);
      await _persistence.write(LibraryPersistence.id, _document().toJson());
      return tracks.length;
    } catch (error) {
      if (!current()) return null;
      final currentIndex = _playlists.indexWhere((item) => item.id == id);
      if (previous != null && currentIndex >= 0) {
        _playlists[currentIndex] = previous;
        _persist();
      }
      _collectionErrors[id] = error is CatalogException
          ? error.error.message
          : error is FormatException
          ? error.message
          : '同步歌单失败，请重试';
      state = PageContent<void>(null);
      return null;
    } finally {
      cancellation.cancel();
      if (ref.mounted && _collections[id] == cancellation) {
        _collections.remove(id);
        _collectionProgress.remove(id);
        _savingCollections.remove(id);
        state = PageContent<void>(null);
      }
    }
  }

  // 曲库文档的本地持久化入口
  late final LibraryPersistence _persistence = ref.read(
    libraryPersistenceProvider,
  );
  /// 下载并发数上限，可在下载规则面板中调整。
  int downloadParallel = 2;
  /// 曲库歌单列表的只读快照。
  List<LibraryPlaylist> get playlists => List.unmodifiable(_playlists);
  int? _playlistOrderUpdatedAtMs;
  /// 下载任务队列的只读快照。
  List<DownloadTask> get downloads => List.unmodifiable(_downloads);

  /// 判断曲目是否已完成下载且本地文件存在。
  bool isDownloaded(Track track) => _downloads.any(
    (item) =>
        item.status == DownloadTaskStatus.completed &&
        item.path != null &&
        item.track.key == track.key,
  );

  Future<void> playDownloaded(Track track) => ref
      .read(playerProvider.notifier)
      .playCatalogQueue([track], startTrack: track, offlineOnly: true);

  /// 从持久化文档恢复歌单与下载记录；中断的下载任务标记为失败以便重试。
  void _restore() {
    final document = _persistence.load();
    _playlistOrderUpdatedAtMs = document.playlistOrderUpdatedAtMs;
    var coversChanged = false;
    _playlists
      ..clear()
      ..addAll(
        document.playlists.map((item) {
          final playlist = LibraryPlaylist._fromStored(item)
              ._withFirstTrackCover();
          coversChanged = coversChanged || playlist.coverUrl != item.coverUrl;
          return playlist;
        }),
      );
    final storedDownloads = document.downloads.where((item) {
      // 本地文件已由本地音乐索引管理；下载队列里的 local 来源条目是残留任务，
      // 重启后不应再作为可下载项展示。
      if (item.track.key.sourceCode == SourceCode.local) return false;
      // 文件可能在系统文件管理器中被删除而下载记录仍在。不要让用户已失去的
      // 孤儿记录重新出现在下载列表中。
      if (item.status == 'completed' &&
          item.path != null &&
          item.path!.startsWith('/')) {
        return File(item.path!).existsSync();
      }
      return true;
    }).toList();
    _downloads
      ..clear()
      ..addAll(
        storedDownloads.map(
          (item) => DownloadTask(
            id: item.id,
            track: item.track,
            status: {'queued', 'resolving', 'downloading'}.contains(item.status)
                ? DownloadTaskStatus.failed
                : DownloadTaskStatus.values.byName(item.status),
            message:
                {'queued', 'resolving', 'downloading'}.contains(item.status)
                ? '上次下载已中断，点击重试'
                : item.message,
            path: item.path,
            rules: item.rules,
            createdAt: item.createdAt,
            quality: item.quality == null
                ? null
                : AudioQuality.values.byName(item.quality!),
            resourceTrack: item.resourceTrack,
            resolvedQuality: item.resolvedQuality,
            metadataStatus: item.metadataStatus == 'writing'
                ? 'pending'
                : item.metadataStatus,
            metadataMessage: item.metadataStatus == 'writing'
                ? '上次标签处理已中断'
                : item.metadataMessage,
          ),
        ),
      );
    if (coversChanged || storedDownloads.length != document.downloads.length) {
      _persist();
    }
  }

  /// 将当前歌单与下载记录异步写入本地存储。
  void _persist() {
    _persistence.save(_document());
  }

  /// 将另一台设备的歌单快照回灌本地，保留本机下载任务与文件路径。
  /// 远端回灌直接写持久化层，不经过 [_persist]，避免再次产生同步操作。
  Future<void> applyRemoteDocument(
    Map<String, dynamic> payload, {
    VoidCallback? check,
  }) async {
    // 收藏/刷新歌单期间本地列表仍在组装或落盘，延后远端回灌，避免
    // 用尚未包含本次操作的快照覆盖用户刚刚收藏的歌单。
    if (_collections.isNotEmpty || _savingCollections.isNotEmpty) {
      check?.call();
      return;
    }
    final current = _persistence.load();
    final incoming = LibraryDocument.fromJson({
      'version': 1,
      'playlists': payload['playlists'] as List? ?? const [],
    });
    final savedCovers = {
      for (final item in current.playlists) item.id: item.coverUrl,
    };
    final savedCreatedAt = {
      for (final item in current.playlists) item.id: item.createdAtMs,
    };
    final previousIds = [for (final item in current.playlists) item.id];
    final previousIdSet = previousIds.toSet();
    final incomingById = <String, LibraryPlaylist>{};
    for (final item in incoming.playlists) {
      incomingById[item.id] = LibraryPlaylist._fromStored(
        item,
        previousCover: savedCovers[item.id],
        previousCreatedAtMs: savedCreatedAt[item.id],
      )._withFirstTrackCover();
    }

    final rawOrder = payload['playlistOrder'];
    final remoteOrderIds = rawOrder is Map && rawOrder['ids'] is List
        ? (rawOrder['ids'] as List).whereType<String>().toList()
        : null;
    final remoteOrderUpdatedAtMs = rawOrder is Map && rawOrder['updatedAtMs'] is int
        ? rawOrder['updatedAtMs'] as int
        : 0;
    final localOrderUpdatedAtMs = current.playlistOrderUpdatedAtMs ?? 0;
    final useRemoteOrder = remoteOrderIds != null &&
        remoteOrderIds.isNotEmpty &&
        remoteOrderUpdatedAtMs >= localOrderUpdatedAtMs;
    final baseIds = useRemoteOrder ? remoteOrderIds : previousIds;
    final baseIdSet = baseIds.toSet();

    // Newly synced playlists from other devices not yet in baseIds appear first (newest first)
    final freshlyAdded = [
      for (final item in incomingById.values)
        if (!previousIdSet.contains(item.id) && !baseIdSet.contains(item.id)) item,
    ]..sort((a, b) => (b.createdAtMs ?? 0).compareTo(a.createdAtMs ?? 0));

    final playlists = <LibraryPlaylist>[];
    final placed = <String>{};
    void addById(String id) {
      final item = incomingById[id];
      if (item != null && placed.add(id)) {
        playlists.add(item);
      }
    }

    for (final item in freshlyAdded) {
      addById(item.id);
    }
    for (final id in baseIds) {
      addById(id);
    }
    for (final id in previousIds) {
      addById(id);
    }
    for (final item in incoming.playlists) {
      addById(item.id);
    }

    final mergedOrderUpdatedAtMs = remoteOrderUpdatedAtMs > localOrderUpdatedAtMs
        ? remoteOrderUpdatedAtMs
        : (localOrderUpdatedAtMs > 0 ? localOrderUpdatedAtMs : null);
    final document = LibraryDocument(
      playlists: [for (final item in playlists) item._toStored()],
      downloads: current.downloads,
      playlistOrderUpdatedAtMs: mergedOrderUpdatedAtMs,
    );
    if (jsonEncode(current.toJson()) == jsonEncode(document.toJson())) {
      check?.call();
      return;
    }
    final write = _persistence.writeConfirmed(
      LibraryPersistence.id,
      document.toJson(),
      fromSync: true,
      check: check,
    );
    _remoteDocumentWrite = write;
    try {
      await write;
      if (!ref.mounted) return;
      check?.call();
      // 不重新恢复下载任务：运行中的下载与元数据处理必须继续使用原有状态。
      _playlistOrderUpdatedAtMs = mergedOrderUpdatedAtMs;
      _playlists
        ..clear()
        ..addAll(playlists);
      state = PageContent<void>(null);
    } finally {
      if (_remoteDocumentWrite == write) _remoteDocumentWrite = null;
    }
  }

  /// 把内存状态序列化为可持久化的曲库文档。
  LibraryDocument _document() => LibraryDocument(
    playlists: [for (final item in _playlists) item._toStored()],
    playlistOrderUpdatedAtMs: _playlistOrderUpdatedAtMs,
    downloads: [
      for (final item in _downloads)
        StoredDownload(
          id: item.id,
          track: item.track,
          status: item.status.name,
          message: item.message,
          path: item.path,
          rules: item.rules,
          createdAt: item.createdAt,
          quality: item.quality?.name,
          resourceTrack: item.resourceTrack,
          resolvedQuality: item.resolvedQuality,
          metadataStatus: item.metadataStatus,
          metadataMessage: item.metadataMessage,
        ),
    ],
  );

  // 进行中的歌单导入写入，按本地歌单 id 索引，用于去重并发导入
  final _importWrites = <String, Future<void>>{};

  /// 导入平台歌单预览为曲库歌单：不存在则新增，已存在则合并来源；
  /// 同一歌单的并发导入共享同一次写入。
  Future<void> importPlaylist(ImportedPlaylist preview) {
    if (collecting(preview.localId)) {
      return Future.error(
        StateError('Playlist collection is still in progress'),
      );
    }
    return _importWrites.putIfAbsent(preview.localId, () async {
      try {
        if (!_playlists.any((item) => item.id == preview.localId)) {
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          _playlists.insert(
            0,
            LibraryPlaylist(
              id: preview.localId,
              title: preview.playlist.title,
              tracks: preview.tracks,
              coverUrl: preview.playlist.coverUrl,
              origins: const {PlaylistOrigin.imported},
              platform: preview.key.source.value,
              createdAtMs: nowMs,
            )._withFirstTrackCover(),
          );
          _playlistOrderUpdatedAtMs = nowMs;
        } else {
          final index = _playlists.indexWhere(
            (item) => item.id == preview.localId,
          );
          final existing = _playlists[index];
          _playlists[index] = existing
              .copyWith(
                tracks: preview.key.source.value == 'qs'
                    ? preview.tracks
                    : null,
                coverUrl: existing.coverUrl ?? preview.playlist.coverUrl,
                origins: Set.unmodifiable({
                  ...existing.origins.where(
                    (origin) => origin != PlaylistOrigin.legacyPlatform,
                  ),
                  PlaylistOrigin.imported,
                }),
              )
              ._withFirstTrackCover();
        }
        // 歌单数据存放在 notifier 上，每次变更后都需要发布新状态触发重建。
        state = PageContent<void>(null);
        await _persistence.write(LibraryPersistence.id, _document().toJson());
      } finally {
        _importWrites.remove(preview.localId);
      }
    });
  }

  /// 批量保存 JSON 歌单；以内容指纹去重，歌单不绑定平台同步来源。
  Future<JsonImportSaveSummary> importJsonPlaylists(
    List<JsonImportedPlaylist> previews,
  ) async {
    final before = List<LibraryPlaylist>.of(_playlists);
    final beforeUpdatedAt = _playlistOrderUpdatedAtMs;
    final addedItems = <LibraryPlaylist>[];
    var skipped = 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < previews.length; i++) {
      final preview = previews[i];
      final id = 'json:${preview.fingerprint}';
      if (_playlists.any((item) => item.id == id) ||
          addedItems.any((item) => item.id == id)) {
        skipped++;
        continue;
      }
      addedItems.add(
        LibraryPlaylist(
          id: id,
          title: preview.title,
          tracks: preview.tracks,
          origins: const {PlaylistOrigin.jsonImported},
          createdAtMs: nowMs - i,
        )._withFirstTrackCover(),
      );
    }
    final added = addedItems.length;
    if (added > 0) {
      _playlists.insertAll(0, addedItems);
      _playlistOrderUpdatedAtMs = nowMs;
      state = PageContent<void>(null);
      try {
        await _persistence.write(LibraryPersistence.id, _document().toJson());
      } catch (_) {
        _playlists
          ..clear()
          ..addAll(before);
        _playlistOrderUpdatedAtMs = beforeUpdatedAt;
        state = PageContent<void>(null);
        rethrow;
      }
    }
    return JsonImportSaveSummary(added: added, skipped: skipped);
  }

  /// 新建本地空白歌单；标题为空或与现有歌单重名时返回 false。
  bool createPlaylist(String title) {
    final value = title.trim();
    if (value.isEmpty || _playlists.any((item) => item.title == value)) {
      return false;
    }
    final now = DateTime.now();
    _playlists.insert(
      0,
      LibraryPlaylist(
        id: 'local-${now.microsecondsSinceEpoch}',
        title: value,
        createdAtMs: now.millisecondsSinceEpoch,
      ),
    );
    _playlistOrderUpdatedAtMs = now.millisecondsSinceEpoch;
    state = PageContent<void>(null);
    _persist();
    return true;
  }

  /// 拖拽调整歌单顺序并持久化（同步仅增量上传 playlist-order 实体）。
  /// [oldIndex] 与 [newIndex] 均为移除前/插入后的目标下标（对齐 Flutter onReorderItem）。
  void reorderPlaylists(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _playlists.length ||
        newIndex < 0 ||
        newIndex >= _playlists.length ||
        oldIndex == newIndex) {
      return;
    }
    final moved = _playlists.removeAt(oldIndex);
    _playlists.insert(newIndex, moved);
    _playlistOrderUpdatedAtMs = DateTime.now().millisecondsSinceEpoch;
    state = PageContent<void>(null);
    _persist();
  }

  /// 将指定歌单一键置顶到列表首位。
  void pinPlaylistToTop(String id) {
    final index = _playlists.indexWhere((item) => item.id == id);
    if (index <= 0) return;
    reorderPlaylists(index, 0);
  }

  /// 删除曲库歌单；导入写入中或收藏落盘中的歌单不可删除。
  void removePlaylist(String id) {
    if (_importWrites.containsKey(id)) return;
    if (savingCollection(id)) return;
    cancelCollection(id);
    _collectionErrors.remove(id);
    _playlists.removeWhere((item) => item.id == id);
    _playlistOrderUpdatedAtMs = DateTime.now().millisecondsSinceEpoch;
    state = PageContent<void>(null);
    _persist();
  }

  /// 向指定歌单添加曲目（最新添加的曲目排在最前面）；歌单不存在或已含同 key 曲目时返回 false。
  bool addTrack(String playlistId, Track track) =>
      addTracks(playlistId, [track]) > 0;

  /// 向指定歌单批量添加曲目（新增曲目置顶在前并保持选中顺序），返回实际新增数量。
  int addTracks(String playlistId, Iterable<Track> tracks) {
    final index = _playlists.indexWhere((item) => item.id == playlistId);
    if (index < 0) return 0;
    final playlist = _playlists[index];
    final existing = playlist.tracks.map((item) => item.key).toSet();
    final incoming = <Track>[];
    final seen = <SongKey>{};
    for (final track in tracks) {
      if (!existing.contains(track.key) && seen.add(track.key)) {
        incoming.add(track);
      }
    }
    if (incoming.isEmpty) return 0;
    _playlists[index] = playlist
        .copyWith(tracks: [...incoming, ...playlist.tracks])
        ._withFirstTrackCover();
    state = PageContent<void>(null);
    _persist();
    return incoming.length;
  }

  /// 批量移除歌单内歌曲。返回实际移除的数量（0 表示没有匹配到任何歌曲）。
  int removeTracks(String playlistId, Set<String> keys) {
    final index = _playlists.indexWhere((item) => item.id == playlistId);
    if (index < 0 || keys.isEmpty) return 0;
    final remaining = _playlists[index].tracks
        .where((track) => !keys.contains(track.key.toString()))
        .toList(growable: false);
    final removed = _playlists[index].tracks.length - remaining.length;
    if (removed == 0) return 0;
    _playlists[index] = _playlists[index]
        .copyWith(tracks: remaining)
        ._withFirstTrackCover();
    state = PageContent<void>(null);
    _persist();
    return removed;
  }

  Future<void> _rememberFirstTrackCover(
    String id,
    SongKey firstTrack,
    Uri cover,
  ) async {
    // 回灌期间先等新快照生效，避免旧歌单列表覆盖远端变更。
    var write = _remoteDocumentWrite;
    while (write != null) {
      await write.catchError((Object _) {});
      if (!ref.mounted) return;
      write = _remoteDocumentWrite;
    }
    final index = _playlists.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final playlist = _playlists[index];
    // 异步解析返回时，歌单可能已换了首曲或已经有了封面。
    if (playlist.coverUrl != null ||
        playlist.tracks.firstOrNull?.key != firstTrack) {
      return;
    }
    _playlists[index] = playlist.copyWith(coverUrl: cover);
    state = PageContent<void>(null);
    _persist();
  }

  /// 查询包含指定曲目的所有歌单，用于「添加到歌单」等操作入口。
  List<LibraryPlaylist> playlistsForTrack(Track track) => _playlists
      .where((playlist) => playlist.tracks.any((item) => item.key == track.key))
      .toList(growable: false);

  /// 为单曲创建下载任务；已有失败/已取消任务时转为重试，进行中或已完成则忽略。
  bool createDownloadTask(Track track, {AudioQuality? quality}) {
    if (!canDownloadTrack(track)) return false;
    final existing = _downloads
        .where((item) => item.track.key == track.key)
        .firstOrNull;
    if (existing != null) {
      if (existing.status == DownloadTaskStatus.failed ||
          existing.status == DownloadTaskStatus.cancelled) {
        _updateDownload(
          existing.id,
          existing.copyWith(
            quality: quality,
            clearQuality: quality == null,
            status: DownloadTaskStatus.queued,
            message: '等待下载',
          ),
        );
        _pumpDownloads();
        return true;
      }
      return false;
    }
    final task = DownloadTask(
      id: 'download-${DateTime.now().microsecondsSinceEpoch}',
      track: track,
      rules: ref.read(downloadRulesProvider).rules,
      createdAt: DateTime.now(),
      quality: quality,
    );
    _downloads.add(task);
    state = PageContent<void>(null);
    _persist();
    _pumpDownloads();
    return true;
  }

  /// 批量创建下载任务。返回去重后的新建数与跳过数（已在下载中/已完成/重复）。
  /// 不可下载的曲目会跳过。失败或已取消的既有任务会被重试。
  ({int created, int skipped}) createDownloadTasks(
    List<Track> tracks, {
    AudioQuality? quality,
  }) {
    var created = 0;
    var skipped = 0;
    var changed = false;
    final seen = <String>{};
    final micros = DateTime.now().microsecondsSinceEpoch;
    var index = 0;
    for (final track in tracks) {
      final key = track.key.toString();
      if (!canDownloadTrack(track) || !seen.add(key)) {
        skipped++;
        continue;
      }
      final existing = _downloads
          .where((item) => item.track.key == track.key)
          .firstOrNull;
      if (existing != null) {
        if (existing.status == DownloadTaskStatus.failed ||
            existing.status == DownloadTaskStatus.cancelled) {
          _updateDownload(
            existing.id,
            existing.copyWith(
              quality: quality,
              clearQuality: quality == null,
              status: DownloadTaskStatus.queued,
              message: '等待下载',
            ),
          );
          created++;
          changed = true;
        } else {
          skipped++;
        }
        continue;
      }
      _downloads.add(
        DownloadTask(
          id: 'download-$micros-${index++}',
          track: track,
          rules: ref.read(downloadRulesProvider).rules,
          createdAt: DateTime.now(),
          quality: quality,
        ),
      );
      created++;
      changed = true;
    }
    if (changed) {
      state = PageContent<void>(null);
      _persist();
      _pumpDownloads();
    }
    return (created: created, skipped: skipped);
  }

  /// 执行单个下载任务：解析音源、下载文件、更新进度；完成后再触发标签写入。
  /// 任务被取消或替换时丢弃结果并删除已下载的文件。
  Future<void> _runDownload(DownloadTask task) async {
    if (_downloadCalls.containsKey(task.id)) return;
    final call = ServiceCall(
      timeout:
          SourceSwitchCoordinator.maxResolutionBudget +
          const Duration(minutes: 5),
    );
    _downloadCalls[task.id] = call;
    bool active() => ref.mounted && identical(_downloadCalls[task.id], call);
    _updateDownload(
      task.id,
      task.copyWith(status: DownloadTaskStatus.resolving, message: '正在解析音源'),
    );
    try {
      final result = await call.wait(
        ref
            .read(trackDownloadServiceProvider)
            .download(
              task.track,
              call,
              rules: task.rules,
              createdAt: task.createdAt,
              quality: task.quality,
              onProgress: (received, total) {
                if (!active() || call.cancelled) return;
                final ratio = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
                final progress = ratio != null
                    ? '${(ratio * 100).floor()}%'
                    : '${received ~/ 1024} KB';
                _updateDownload(
                  task.id,
                  task.copyWith(
                    status: DownloadTaskStatus.downloading,
                    message: '正在下载 $progress',
                    progress: ratio,
                  ),
                );
              },
            ).then((result) async {
              if (!active() || call.cancelled) {
                final file = File(result.path);
                await file.delete().catchError((Object _) => file);
                throw const ServiceFailure('CANCELLED');
              }
              return result;
            }),
      );
      final path = result.path;
      if (!active()) {
        await File(path).delete().catchError((Object _) => File(path));
        return;
      }
      final completed = task.copyWith(
        status: DownloadTaskStatus.completed,
        message: '下载完成',
        path: path,
        resourceTrack: result.resourceTrack,
        resolvedQuality: result.quality,
        metadataStatus: task.rules.needsMetadata ? 'pending' : 'complete',
        metadataMessage: task.rules.needsMetadata ? '标签待处理' : '',
      );
      _updateDownload(task.id, completed);
      if (task.rules.needsMetadata) {
        unawaited(_runMetadata(completed, cachedLyrics: result.cachedLyrics));
      }
    } catch (error) {
      if (!active()) return;
      _updateDownload(
        task.id,
        task.copyWith(
          status: DownloadTaskStatus.failed,
          message: switch (error) {
            SourceException() ||
            CatalogException() => playbackFailureMessage(error),
            TimeoutException() => '音源解析超时，请重试',
            ServiceFailure(code: 'TIMEOUT') => '下载超时，请重试',
            FormatException() => '下载内容不是完整的受支持音频，请重试或更换音源',
            _ => '下载失败，请检查网络或存储空间后重试',
          },
        ),
      );
    } finally {
      call.finish();
      if (active()) {
        _downloadCalls.remove(task.id);
        _pumpDownloads();
      }
    }
  }

  /// 重试指定的下载任务；正在下载或已完成的任务不受影响。
  void retryDownload(String id) {
    final task = _downloads.where((item) => item.id == id).firstOrNull;
    if (task == null ||
        _downloadCalls.containsKey(id) ||
        task.status == DownloadTaskStatus.completed) {
      return;
    }
    _updateDownload(
      id,
      task.copyWith(status: DownloadTaskStatus.queued, message: '等待下载'),
    );
    _pumpDownloads();
  }

  /// 重试已完成下载但标签仍处于待处理状态的任务。
  void retryMetadata(String id) {
    final task = _downloads.where((item) => item.id == id).firstOrNull;
    if (task == null ||
        task.status != DownloadTaskStatus.completed ||
        task.metadataStatus != 'pending' ||
        task.path == null ||
        _metadataCalls.containsKey(id)) {
      return;
    }
    unawaited(_runMetadata(task));
  }

  /// 为已下载文件写入音频标签与封面；结果按是否遗留待处理原因更新任务状态。
  Future<void> _runMetadata(
    DownloadTask task, {
    LyricsDocument? cachedLyrics,
  }) async {
    if (_metadataCalls.containsKey(task.id) || task.path == null) return;
    final call = ServiceCall(timeout: const Duration(minutes: 2));
    _metadataCalls[task.id] = call;
    bool active() => ref.mounted && identical(_metadataCalls[task.id], call);
    _updateDownload(
      task.id,
      task.copyWith(metadataStatus: 'writing', metadataMessage: '正在写入下载标签'),
    );
    try {
      final outcome = await call.wait(
        ref
            .read(downloadMetadataServiceProvider)
            .process(
              task.resourceTrack ?? task.track,
              task.path!,
              task.rules,
              call,
              cachedLyrics: cachedLyrics,
            ),
      );
      if (!active()) return;
      _updateDownload(
        task.id,
        task.copyWith(
          metadataStatus: outcome.pendingReason == null
              ? 'complete'
              : 'pending',
          metadataMessage: outcome.pendingReason == null
              ? (isIOS ? '离线资料已保存' : '标签已写入')
              : '标签待处理：${outcome.pendingReason}',
        ),
      );
      // 标签是在音频发布之后才写入的。若本地音乐页正好在那个时间窗完成扫描，
      // 其标签/封面 provider 可能仍持有未写标签的旧文件。此处主动刷新已加载的
      // 库存，让本地播放立即用上内嵌的高清封面。
      ref.read(localMusicRepositoryProvider).invalidate();
      ref.invalidate(localAudioTagsProvider);
      ref.invalidate(localEmbeddedTagsProvider);
      ref.invalidate(localTrackArtworkProvider);
      final localState = ref.read(localMusicProvider);
      if (localState.scanned) {
        unawaited(ref.read(localMusicProvider.notifier).refresh());
      }
    } catch (error, stackTrace) {
      debugPrint(
        'NoraMusic metadata failed for ${task.track.key}: $error\n$stackTrace',
      );
      final diagnostics = ref.read(sourceDiagnosticsProvider);
      final platformDetails =
          error is PlatformException && error.details != null
          ? '\n平台详情：${error.details}'
          : '';
      diagnostics.recordException(
        '下载标签',
        '歌曲标签写入失败',
        error,
        stackTrace: stackTrace,
        details: '歌曲：${task.track.key}\n任务：${task.id}$platformDetails',
      );
      unawaited(diagnostics.flush());
      if (active()) {
        _updateDownload(
          task.id,
          task.copyWith(
            metadataStatus: 'pending',
            metadataMessage: '标签待处理：${metadataFailureCode(error)}，请重试',
          ),
        );
      }
    } finally {
      call.finish();
      if (active()) _metadataCalls.remove(task.id);
    }
  }

  /// 把标签写入失败的异常转换为可展示的错误码。
  String metadataFailureCode(Object error) => switch (error) {
    PlatformException(:final code) => code,
    ServiceFailure(:final code) => code,
    FileSystemException(:final osError) =>
      '文件操作失败${osError == null ? '' : '(${osError.errorCode})'}',
    _ => error.runtimeType.toString(),
  };

  /// 取消指定下载任务并释放并发额度，供后续任务补位。
  void cancelDownload(String id) {
    final call = _downloadCalls.remove(id);
    final task = _downloads.where((item) => item.id == id).firstOrNull;
    if (task == null ||
        (call == null && task.status != DownloadTaskStatus.queued)) {
      return;
    }
    call?.cancel();
    _updateDownload(
      id,
      task.copyWith(status: DownloadTaskStatus.cancelled, message: '已取消'),
    );
    _pumpDownloads();
  }

  /// 移除与某个本地文件关联的下载记录。
  /// 文件本身由 [LocalMusicRepository] 负责删除。
  int removeDownloadForPath(String path) {
    final normalized = File(path).absolute.path;
    final before = _downloads.length;
    _downloads.removeWhere(
      (item) =>
          item.path != null && File(item.path!).absolute.path == normalized,
    );
    final removed = before - _downloads.length;
    if (removed == 0) return 0;
    state = PageContent<void>(null);
    _persist();
    return removed;
  }

  /// 移除已删除本地歌曲对应的所有下载记录，
  /// 包括从未获得落地路径的失败记录。
  int removeDownloadForTrack(SongKey key) {
    final before = _downloads.length;
    _downloads.removeWhere((item) => item.track.key == key);
    final removed = before - _downloads.length;
    if (removed == 0) return 0;
    state = PageContent<void>(null);
    _persist();
    return removed;
  }

  /// 清空指定状态的下载任务记录,只移除记录,不删除已下载的文件。
  int clearDownloadsByStatus(Set<DownloadTaskStatus> statuses) {
    final before = _downloads.length;
    _downloads.removeWhere((item) => statuses.contains(item.status));
    final removed = before - _downloads.length;
    if (removed == 0) return 0;
    state = PageContent<void>(null);
    _persist();
    return removed;
  }

  /// 设置下载并发数（限制在 1-5）并立即调度排队任务。
  void setDownloadParallel(int value) {
    downloadParallel = value.clamp(1, 5);
    state = PageContent<void>(null);
    _pumpDownloads();
  }

  /// 调度下载队列：在并发上限内启动所有排队任务。
  void _pumpDownloads() {
    if (!ref.mounted) return;
    for (final task in List<DownloadTask>.of(_downloads)) {
      if (_downloadCalls.length >= downloadParallel) break;
      if (task.status == DownloadTaskStatus.queued &&
          !_downloadCalls.containsKey(task.id)) {
        unawaited(_runDownload(task));
      }
    }
  }

  /// 更新指定下载任务；关键字段变化时发布新状态并持久化，
  /// 下载完成后让本地音乐库存失效以便重新扫描。
  void _updateDownload(String id, DownloadTask next) {
    if (!ref.mounted) return;
    final index = _downloads.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final statusChanged =
        _downloads[index].status != next.status ||
        _downloads[index].metadataStatus != next.metadataStatus ||
        _downloads[index].metadataMessage != next.metadataMessage ||
        _downloads[index].path != next.path ||
        _downloads[index].quality != next.quality;
    _downloads[index] = next;
    if (statusChanged && next.status == DownloadTaskStatus.completed) {
      ref.read(localMusicRepositoryProvider).invalidate();
    }
    state = PageContent<void>(null);
    if (statusChanged) _persist();
  }

  /// 按 id 查找曲库歌单，不存在时返回 null。
  LibraryPlaylist? byId(String id) =>
      _playlists.where((item) => item.id == id).firstOrNull;

  /// 从「catalog-playlist:来源:远端id」形式的本地歌单 id 中解析远端歌单 id。
  String? _playlistRemoteId(String id) {
    const prefix = 'catalog-playlist:';
    if (!id.startsWith(prefix)) return null;
    final separator = id.indexOf(':', prefix.length);
    if (separator < 0 || separator == id.length - 1) return null;
    return id.substring(separator + 1);
  }
}

/// 曲库状态的全局 provider，供曲库页及各歌单/下载视图监听。
final libraryProvider = NotifierProvider<LibraryNotifier, PageState<void>>(
  LibraryNotifier.new,
);

/// 曲库主页：入口卡片（收藏/本地/最近播放/下载/导入/离线）加「我的歌单」列表。
class LibraryPage extends ConsumerWidget {
  /// 创建曲库主页。
  const LibraryPage({super.key});

  /// 组装曲库主页：入口区为收藏高亮卡 + 2x2 功能网格 + 离线入口，下方为歌单列表。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final libraryState = ref.watch(libraryProvider);
    final local = ref.watch(localMusicProvider);
    final localCount = local.files.length;
    final player = ref.watch(playerProvider);
    final favorites = player.favorites.length;
    final playlists = ref.watch(libraryProvider.notifier).playlists;
    final tokens = NoraTokens.of(context);

    return LibraryScaffold.root(
      key: const ValueKey('route-library'),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
        children: [
          PageHead(
            '音乐库',
            sub: '收藏、歌单与本地音乐',
            trailing: PressableWidget(
              onTap: () => showCreatePlaylistDialog(context, ref),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [tokens.colors.accent, tokens.colors.accentSubtle],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: tokens.colors.accent.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(Icons.add, color: Colors.white, size: 22),
              ),
            ),
          ),
          const SizedBox(height: 6),
          // 我的收藏 - 高亮大卡片
          AnimatedListItem(
            index: 0,
            child: _GlassEntry(
              icon: Icons.favorite,
              colors: const [Color(0xFFF43F5E), Color(0xFFEF4444)],
              title: '我的收藏',
              subtitle: '$favorites 首歌曲',
              watermark: Icons.favorite,
              onTap: () => context.push('/library/favorites'),
            ),
          ),
          const SizedBox(height: 12),
          // 功能网格 - 2x2布局
          Row(
            children: [
              Expanded(
                child: AnimatedGridItem(
                  index: 0,
                  child: _GlassTile(
                    '本地音乐',
                    '$localCount 首歌曲',
                    Icons.library_music,
                    const [Color(0xFF22D3EE), Color(0xFF0EA5E9)],
                    () => context.push('/library/local'),
                    loadingSubtitle: local.scanning && local.files.isEmpty,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AnimatedGridItem(
                  index: 1,
                  child: _GlassTile(
                    '最近播放',
                    '${player.recentTracks.length} 首歌曲',
                    Icons.history,
                    const [Color(0xFFFBBF24), Color(0xFFF97316)],
                    () => context.push('/library/recent'),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 功能网格第二行：下载管理与导入歌单
          Row(
            children: [
              Expanded(
                child: AnimatedGridItem(
                  index: 2,
                  child: _GlassTile(
                    '下载管理',
                    '${ref.read(libraryProvider.notifier).downloads.length} 个任务',
                    Icons.download,
                    const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                    () => context.push('/library/downloads'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AnimatedGridItem(
                  index: 3,
                  child: _GlassTile('导入歌单', '平台导入', Icons.upload, const [
                    Color(0xFFA855F7),
                    Color(0xFFEC4899),
                  ], () => context.push('/library/playlists/import')),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 离线随身听入口
          AnimatedListItem(
            index: 4,
            child: _GlassEntry(
              icon: Icons.offline_bolt_rounded,
              colors: [tokens.colors.success, tokens.colors.accent],
              title: '离线随身听',
              subtitle: '播放本地文件和缓存的歌曲',
              watermark: Icons.offline_bolt_rounded,
              onTap: () => context.push('/library/offline'),
            ),
          ),
          const SizedBox(height: 24),
          // 我的歌单区块：新建/管理入口 + 歌单列表
          SectionTitle(
            '我的歌单',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '新建本地歌单',
                  onPressed: () => showCreatePlaylistDialog(context, ref),
                  icon: const Icon(Icons.add, size: 20),
                ),
                TextButton(
                  onPressed: () => context.push('/library/playlists'),
                  child: const Text('管理 ›'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          NoraSkeletonTransition(
            loading: libraryState is PageLoading<void> && playlists.isEmpty,
            skeleton: const SettingsListSkeleton(padding: EdgeInsets.zero),
            child: playlists.isEmpty
                ? const InlineEmpty(
                    icon: Icons.queue_music_outlined,
                    title: '还没有歌单',
                    description: '暂无收藏、导入或本地创建的歌单。',
                  )
                : PlaylistGroupCard(
                    children: [
                      for (var index = 0; index < playlists.length; index++)
                        AnimatedListItem(
                          index: index,
                          staggerDelay: const Duration(milliseconds: 50),
                          child: PlaylistRow(
                            playlist: playlists[index],
                            grouped: true,
                            onTap: () => context.push(
                              '/library/playlists/${Uri.encodeComponent(playlists[index].id)}',
                            ),
                            onMore: () => _showPlaylistActions(
                              context,
                              ref,
                              playlists[index],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// 歌单行右侧「⋮」菜单:重命名之外的轻量操作。
  Future<void> _showPlaylistActions(
    BuildContext context,
    WidgetRef ref,
    LibraryPlaylist playlist,
  ) async {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final canSync =
        playlist.platform != null ||
        legacyPlaylistPlatform(playlist.id) != null;
    final syncing = ref.read(libraryProvider.notifier).collecting(playlist.id);
    final playlists = ref.read(libraryProvider.notifier).playlists;
    final canPinTop = playlists.indexWhere((item) => item.id == playlist.id) > 0;
    await showNoraSheet(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: Icon(
              Icons.playlist_play,
              color: tokens.colors.textPrimary,
            ),
            title: Text(
              playlist.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${playlist.tracks.length} 首 · ${playlist.originLabel}',
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: Icon(Icons.queue_music, color: tokens.colors.textPrimary),
            title: const Text('查看歌单'),
            onTap: () {
              Navigator.of(context, rootNavigator: true).pop();
              context.push(
                '/library/playlists/${Uri.encodeComponent(playlist.id)}',
              );
            },
          ),
          if (canPinTop)
            ListTile(
              leading: Icon(
                Icons.vertical_align_top_rounded,
                color: tokens.colors.textPrimary,
              ),
              title: const Text('置顶歌单'),
              onTap: () {
                Navigator.of(context, rootNavigator: true).pop();
                ref.read(libraryProvider.notifier).pinPlaylistToTop(playlist.id);
              },
            ),
          if (canSync)
            ListTile(
              leading: Icon(Icons.sync_rounded, color: tokens.colors.accent),
              title: const Text('手动同步'),
              subtitle: syncing ? const Text('正在同步歌单…') : null,
              enabled: !syncing,
              onTap: syncing
                  ? null
                  : () async {
                      Navigator.of(context, rootNavigator: true).pop();
                      final count = await ref
                          .read(libraryProvider.notifier)
                          .syncPlaylist(playlist.id);
                      if (!context.mounted) return;
                      final controller = ref.read(libraryProvider.notifier);
                      final message = count == null
                          ? controller.collectionError(playlist.id) ??
                                '同步歌单失败，请重试'
                          : '已同步 $count 首歌曲';
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(message)));
                    },
            ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: tokens.colors.danger),
            title: Text('删除歌单', style: TextStyle(color: tokens.colors.danger)),
            onTap: () async {
              Navigator.of(context, rootNavigator: true).pop();
              final ok = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => NoraGlassDialog(
                  title: const Text('删除歌单？'),
                  content: Text('将删除「${playlist.title}」，不会影响收藏和播放历史。'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('取消'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('删除'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                ref.read(libraryProvider.notifier).removePlaylist(playlist.id);
              }
            },
          ),
        ],
      ),
    );
  }
}

/// 歌单管理页：列出全部曲库歌单，支持新建与删除。
class UserPlaylistsPage extends ConsumerWidget {
  /// 创建歌单管理页。
  const UserPlaylistsPage({super.key});

  /// 组装歌单列表；顶部提供新建入口，每行支持删除。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(libraryProvider);
    final playlists = ref.watch(libraryProvider.notifier).playlists;
    return LibraryScaffold(
      title: '我的歌单',
      trailing: NoraGlassIconButton(
        icon: Icons.add,
        tooltip: '新建歌单',
        minTapSize: kMinInteractiveDimension,
        onTap: () => showCreatePlaylistDialog(context, ref),
      ),
      bodyBuilder: (topPadding) {
        if (playlists.isEmpty) {
          return ListView(
            padding: EdgeInsets.fromLTRB(18, topPadding, 18, 190),
            children: const [
              InlineEmpty(
                icon: Icons.queue_music_outlined,
                title: '还没有歌单',
                description: '暂无收藏、导入或本地创建的歌单。',
              ),
            ],
          );
        }
        final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
        return ReorderableListView.builder(
          padding: EdgeInsets.fromLTRB(18, topPadding, 18, 190),
          buildDefaultDragHandles: false,
          onReorderStart: (_) => HapticFeedback.mediumImpact(),
          onReorderItem: (oldIndex, newIndex) {
            ref.read(libraryProvider.notifier).reorderPlaylists(oldIndex, newIndex);
          },
          proxyDecorator: (child, index, animation) {
            final scale = Tween<double>(begin: 1.0, end: 1.02).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            );
            return ScaleTransition(
              scale: scale,
              child: Material(
                color: Colors.transparent,
                elevation: 8,
                shadowColor: Colors.black.withValues(alpha: 0.18),
                borderRadius: tokens.shape.rMd,
                child: child,
              ),
            );
          },
          itemCount: playlists.length,
          itemBuilder: (context, index) {
            final playlist = playlists[index];
            return ReorderableDelayedDragStartListener(
              key: ValueKey('reorder-playlist-${playlist.id}'),
              index: index,
              child: PlaylistRow(
                playlist: playlist,
                onTap: () => context.push(
                  '/library/playlists/${Uri.encodeComponent(playlist.id)}',
                ),
                onDelete: () => _delete(context, ref, playlist),
                dragHandle: playlists.length > 1
                    ? ReorderableDragStartListener(
                        index: index,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                          child: Icon(
                            Icons.drag_handle_rounded,
                            size: 20,
                            color: tokens.colors.textTertiary,
                          ),
                        ),
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }

  /// 删除歌单前弹出确认对话框，确认后从曲库移除。
  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    LibraryPlaylist playlist,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => NoraGlassDialog(
        title: const Text('删除歌单？'),
        content: Text('将删除「${playlist.title}」，不会影响收藏和播放历史。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      ref.read(libraryProvider.notifier).removePlaylist(playlist.id);
    }
  }
}

/// 导入歌单页：粘贴平台分享链接或 ID，预览后保存为曲库歌单。
class PlaylistImportPage extends ConsumerStatefulWidget {
  /// 创建导入歌单页。
  const PlaylistImportPage({super.key});

  @override
  ConsumerState<PlaylistImportPage> createState() => _PlaylistImportPageState();
}

/// 导入歌单页状态：管理来源选择、链接校验（可取消）与保存流程。
class _PlaylistImportPageState extends ConsumerState<PlaylistImportPage> {
  bool _jsonMode = false;
  PlatformFile? _jsonFile;
  JsonPlaylistImportResult? _jsonPreview;
  bool _jsonParsing = false;
  bool _jsonSaving = false;
  String? _jsonMessage;
  // JSON 导入成功后的结果文案，与失败分开展示
  String? _jsonResult;
  // 链接/ID 输入框控制器
  final _controller = TextEditingController();
  // 当前选择的来源平台编码
  String _source = 'kw';
  // 酷狗来源是否按「酷狗码」数字解析
  bool _kugouCode = false;
  // 是否正在校验/拉取预览
  bool _checking = false;
  // 校验或保存的失败信息（红色语义）
  String? _message;
  // 需要用户补输入的中性提示（灰色语义，不占用红色告警语义）
  String? _notice;
  // 当前预览请求的取消信号
  CancellationSignal? _cancellation;
  // 校验成功后得到的歌单预览
  ImportedPlaylist? _preview;
  // 是否正在保存到曲库
  bool _saving = false;
  // 是否已保存成功
  bool _saved = false;
  // 预览拉取到的曲目数（进度展示）
  int _count = 0;
  // 预览拉取的当前阶段文案
  String? _stage;
  // 输入修订号：粘贴等操作自增，用于丢弃过期的异步回调
  int _inputRevision = 0;

  /// 重置校验/预览状态并取消进行中的请求。
  void _reset() {
    _inputRevision++;
    _stage = null;
    _cancellation?.cancel();
    _cancellation = null;
    _checking = false;
    _preview = null;
    _saved = false;
    _message = null;
    _notice = null;
  }

  Future<void> _pickJson() async {
    setState(() {
      _jsonParsing = true;
      _jsonMessage = null;
      _jsonResult = null;
      _jsonPreview = null;
    });
    try {
      final file = await ref.read(jsonPlaylistImportProvider).pickFile();
      if (!mounted || file == null) return;
      final preview = await ref.read(jsonPlaylistImportProvider).parseFile(file);
      if (mounted) setState(() { _jsonFile = file; _jsonPreview = preview; });
    } on JsonPlaylistImportError catch (error) {
      if (mounted) setState(() => _jsonMessage = error.message);
    } catch (_) {
      if (mounted) setState(() => _jsonMessage = '读取 JSON 文件失败，请检查文件后重试');
    } finally {
      if (mounted) setState(() => _jsonParsing = false);
    }
  }

  Future<void> _saveJson() async {
    final preview = _jsonPreview;
    if (_jsonSaving || preview == null || preview.playlists.isEmpty) return;
    setState(() { _jsonSaving = true; _jsonMessage = null; _jsonResult = null; });
    try {
      final result = await ref.read(libraryProvider.notifier).importJsonPlaylists(preview.playlists);
      if (mounted) {
        setState(() => _jsonResult =
            '已新增 ${result.added} 个歌单，跳过 ${result.skipped} 个重复歌单');
      }
    } catch (_) {
      if (mounted) setState(() => _jsonMessage = '保存失败，请重试');
    } finally {
      if (mounted) setState(() => _jsonSaving = false);
    }
  }

  /// 「JSON 文件」模式的滚动内容：标题栏、可点的选择卡、预览与结果反馈。
  /// 主操作统一交给页面底部固定主按钮，这里不再出现第二颗主按钮。
  List<Widget> _buildJsonItems(BuildContext context, NoraThemeTokens tokens) {
    final preview = _jsonPreview;
    return [
      // 标题栏：左标题 + 右侧轻量文字按钮，与「歌单链接 / ID」分区同构。
      Row(
        children: [
          Expanded(
            child: Text(
              '选择备份文件',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: tokens.colors.textPrimary,
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => context.push('/library/playlists/import/json-help'),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '? 格式说明',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: tokens.colors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),

      // 选择卡本身即点击区，不再另设描边按钮，避免与底部主按钮抢焦点。
      _JsonPickCard(
        parsing: _jsonParsing,
        saving: _jsonSaving,
        fileName: _jsonFile?.name,
        onTap: _jsonParsing || _jsonSaving ? null : _pickJson,
      ),
      const SizedBox(height: 10),
      Text(
        _jsonParsing
            ? '正在读取文件…'
            : '支持本应用导出的 playList_v2 备份，或含 name 与 tracks 字段的通用 JSON。',
        style: TextStyle(
          fontSize: 12,
          height: 1.5,
          color: tokens.colors.textSecondary,
        ),
      ),

      if (preview case final result?) ...[
        const SizedBox(height: 18),
        _Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '将导入 ${result.playlists.length} 个歌单 · ${result.validTrackCount} 首有效歌曲',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              for (final playlist in result.playlists)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text('• ${playlist.title}  ${playlist.tracks.length} 首'),
                ),
              if (result.issues.isNotEmpty) ...[
                const Divider(height: 20),
                Text(
                  '已跳过 ${result.issues.length} 条异常歌曲',
                  style: TextStyle(
                    color: tokens.colors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                for (final issue in result.issues.take(8))
                  Text(
                    '${issue.playlist} · 第 ${issue.index} 首：${issue.message}',
                    style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                  ),
                if (result.issues.length > 8)
                  Text(
                    '还有 ${result.issues.length - 8} 条异常未展开',
                    style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                  ),
              ],
            ],
          ),
        ),
      ],

      // 成功与失败分开着色：成功用绿色，红色只留给真正的失败。
      if (_jsonResult case final done?) ...[
        const SizedBox(height: 14),
        _FeedbackLine(text: done, tone: _FeedbackTone.success),
      ],
      if (_jsonMessage case final failure?) ...[
        const SizedBox(height: 14),
        _FeedbackLine(text: failure, tone: _FeedbackTone.failure),
      ],
    ];
  }

  /// 页面销毁时取消进行中的预览请求并释放输入控制器。
  @override
  void dispose() {
    _cancellation?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// 读取剪贴板并填入输入框，同时自动识别来源平台；
  /// 用修订号丢弃粘贴期间发生的更新输入产生的过期结果。
  Future<void> _paste() async {
    final revision = ++_inputRevision;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain)
          .timeout(const Duration(seconds: 5));
      if (!mounted || _saving || revision != _inputRevision) return;
      final text = data?.text?.trim() ?? '';
      setState(() {
        if (text.isEmpty) {
          _notice = '剪贴板为空，请先复制歌单链接。';
        } else {
          _reset();
          _controller.text = text;
          _source = detectPlaylistSource(text) ?? _source;
          if (detectPlaylistSource(text) != null) _kugouCode = false;
        }
      });
    } catch (_) {
      if (mounted && !_saving && revision == _inputRevision) {
        setState(() => _message = '无法读取剪贴板，请手动粘贴或重试');
      }
    }
  }

  /// 校验输入并拉取歌单预览：带阶段与进度回调，可被取消或重新触发。
  Future<void> _check() async {
    if (_checking) return;
    if (_controller.text.trim().isEmpty) {
      setState(() => _notice = '请先粘贴分享链接或输入歌单 ID。');
      return;
    }
    setState(() {
      _reset();
      _checking = true;
      _count = 0;
    });
    final cancel = _cancellation = CancellationSignal();
    bool active() =>
        mounted && identical(_cancellation, cancel) && !cancel.isCancelled;
    try {
      final preview = await ref
          .read(playlistImportServiceProvider)
          .preview(
            _source == 'kg' &&
                    _kugouCode &&
                    RegExp(r'^\d+$').hasMatch(_controller.text.trim())
                ? '酷狗码：${_controller.text.trim()}'
                : _controller.text,
            _source,
            RequestScope(
              requestId: 'playlist-import',
              generation: 0,
              deadline: DateTime.now().toUtc().add(const Duration(minutes: 2)),
              cancellation: cancel,
            ),
            onStage: (message) {
              if (active()) setState(() => _stage = message);
            },
            onProgress: (count) {
              if (active()) setState(() => _count = count);
            },
          );
      if (active()) setState(() => _preview = preview);
    } catch (error) {
      if (active()) {
        setState(
          () => _message = switch (error) {
            FormatException() => error.message,
            CatalogException() => error.error.message,
            _ => '读取歌单失败，请重试',
          },
        );
      }
    } finally {
      if (active()) setState(() => _checking = false);
      cancel.cancel();
    }
  }

  /// 把预览结果保存为曲库歌单，防止重复保存。
  Future<void> _save() async {
    if (_saving || _preview == null || _saved) return;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await ref.read(libraryProvider.notifier).importPlaylist(_preview!);
      if (mounted) setState(() => _saved = true);
    } catch (_) {
      if (mounted) setState(() => _message = '本地保存失败，请重试保存');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 组装导入页：说明、平台选择、输入框、解析/取消按钮、预览卡片与错误提示。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return LibraryScaffold(
      title: '导入歌单',
      bodyBuilder: (topPadding) => Stack(
        fit: StackFit.expand,
        children: [
          ListView(
            // 底部预留给固定的主按钮与渐隐层，避免内容被遮挡。
            padding: EdgeInsets.fromLTRB(20, topPadding, 20, 140),
            children: [
              // 分段控制器：浅灰轨道 + 白色滑动胶囊
              _ImportSegmented(
                jsonMode: _jsonMode,
                onChanged: (value) => setState(() {
                  _jsonMode = value;
                  _jsonMessage = null;
                  _jsonResult = null;
                }),
              ),
              const SizedBox(height: 20),
              // 两种模式共用同一页面骨架与同一颗底部主按钮。
              if (_jsonMode)
                ..._buildJsonItems(context, tokens)
              else ...[
              // 来源平台：标题栏 + 3×2 选择网格
              _buildSourceHeader(tokens),
              const SizedBox(height: 12),
              _SourceGrid(
                value: _source,
                onChanged: (value) {
                  if (_saving) return;
                  setState(() {
                    _reset();
                    _source = value;
                  });
                },
              ),
              const SizedBox(height: 24),

              // 歌单链接 / ID：标题栏 + 输入卡片 + 动态辅助文案
              _buildInputHeader(context, tokens),
              const SizedBox(height: 10),
              _buildInputCard(tokens),
              if (_source == 'kg')
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('输入的是酷狗分享码'),
                  subtitle: const Text('数字歌单 ID 请关闭此项；分享码可在酷狗歌单分享中复制'),
                  value: _kugouCode,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() {
                          _reset();
                          _kugouCode = value;
                        }),
                ),
              const SizedBox(height: 10),
              Text(
                _helperText(),
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: tokens.colors.textSecondary,
                ),
              ),

              // 取消按钮
              if (_checking)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextButton(
                    onPressed: () => setState(_reset),
                    child: const Text('取消解析'),
                  ),
                ),

          // 预览结果
          if (_preview case final preview?) ...[
            if (preview.key.source.value == 'qs')
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text('已读取 ${preview.tracks.length} 首歌曲'),
              ),
            const SizedBox(height: 24),
            GlassCard(
              intensity: GlassIntensity.medium,
              padding: const EdgeInsets.all(16),
              borderRadius: tokens.shape.rMd,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              tokens.colors.accent,
                              tokens.colors.accentSubtle,
                            ],
                          ),
                          borderRadius: tokens.shape.rSm,
                        ),
                        child: Icon(
                          Icons.playlist_play,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              preview.playlist.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: tokens.colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '共 ${preview.tracks.length} 首歌曲',
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (preview.tracks.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Divider(height: 1, color: tokens.colors.hairline),
                    const SizedBox(height: 8),
                    Text(
                      '预览前 ${preview.tracks.take(5).length} 首：',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final track in preview.tracks.take(5))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 4,
                              height: 4,
                              decoration: BoxDecoration(
                                color: tokens.colors.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: tokens.colors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],

          // 成功用绿色、失败用红色、需要用户补输入的用中性灰，语义不再混用。
          if (_saved) ...[
            const SizedBox(height: 14),
            _FeedbackLine(
              text: '已保存到「我的歌单」',
              tone: _FeedbackTone.success,
            ),
          ],
          if (_notice != null) ...[
            const SizedBox(height: 12),
            _FeedbackLine(text: _notice!, tone: _FeedbackTone.neutral),
          ],
          if (_message != null) ...[
            const SizedBox(height: 14),
            _FeedbackLine(
              text: '导入未完成：${_message!}',
              tone: _FeedbackTone.failure,
            ),
          ],

          const SizedBox(height: 20),

          // 底部说明
          GlassCard(
            intensity: GlassIntensity.light,
            padding: const EdgeInsets.all(14),
            borderRadius: tokens.shape.rMd,
            child: Row(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 16,
                  color: tokens.colors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '仅用于读取公开歌单信息，不保存你的账号密码',
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
              ],
            ],
          ),
          _buildBottomBar(tokens),
        ],
      ),
    );
  }

  // 平台编码 → 显示名
  static const _sourceNames = {
    'kw': '酷我',
    'kg': '酷狗',
    'tx': 'QQ音乐',
    'wy': '网易云',
    'mg': '咪咕',
    'qs': '汽水',
  };

  /// 输入框下方的一行动态辅助文案，随所选平台切换。
  String _helperText() => switch (_source) {
    'kw' => '支持数字 ID，或公开歌单链接 / 含链接的分享文案',
    'kg' => '支持歌单 ID、gcid 或公开分享链接；数字分享码请打开上方开关',
    'qs' => '支持汽水官方歌单分享链接与短链',
    _ => '支持歌单 ID，或${_sourceNames[_source]}公开歌单分享链接',
  };

  /// 「选择来源平台」标题栏：左标题 + 右侧浅灰副文案。
  Widget _buildSourceHeader(NoraThemeTokens tokens) {
    return Row(
      children: [
        Expanded(
          child: Text(
            '选择来源平台',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: tokens.colors.textPrimary,
            ),
          ),
        ),
        Text(
          '粘贴链接可自动识别',
          style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
        ),
      ],
    );
  }

  /// 「歌单链接 / ID」标题栏：纯文字标题 + 右侧「? 获取教程」文字按钮。
  Widget _buildInputHeader(BuildContext context, NoraThemeTokens tokens) {
    return Row(
      children: [
        Expanded(
          child: Text(
            '歌单链接 / ID',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: tokens.colors.textPrimary,
            ),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _showTutorial(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              '? 获取教程',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: tokens.colors.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 白色圆角多行输入卡片：上方输入区，底部操作条（识别徽章 / 清空 / 粘贴）。
  Widget _buildInputCard(NoraThemeTokens tokens) {
    final text = _controller.text;
    final detected = detectPlaylistSource(text);
    final showBadge = detected != null && detected == _source;
    return GlassCard(
      intensity: GlassIntensity.medium,
      padding: EdgeInsets.zero,
      borderRadius: BorderRadius.circular(14),
      child: Column(
        children: [
          TextField(
            controller: _controller,
            enabled: !_saving,
            onChanged: (value) => setState(() {
              _reset();
              final source = detectPlaylistSource(value);
              if (source != null) {
                _source = source;
                _kugouCode = false;
              }
            }),
            minLines: 3,
            maxLines: 4,
            textAlignVertical: TextAlignVertical.top,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: tokens.colors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: '粘贴分享链接或输入歌单 ID',
              hintStyle: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: tokens.colors.textSecondary,
              ),
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: showBadge
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.colors.success.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 13,
                                  color: tokens.colors.success,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    '已自动识别：${_sourceNames[detected]}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: tokens.colors.success,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                if (text.isNotEmpty)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _saving
                        ? null
                        : () => setState(() {
                            _reset();
                            _controller.clear();
                          }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Text(
                        '清空',
                        style: TextStyle(
                          fontSize: 13,
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                // 粘贴：浅粉底红字的轻量次级胶囊，避免与底部主按钮抢焦点
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _saving ? null : _paste,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.colors.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '粘贴',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: tokens.colors.accent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 「如何获取歌单链接」底部教程抽屉。
  void _showTutorial(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    const steps = [
      '在对应音乐 App 中打开要导入的歌单',
      '点击「分享」，选择「复制链接」',
      '回到这里点击「粘贴」，平台会自动识别',
    ];
    showNoraSheet<void>(
      context,
      title: '如何获取歌单链接',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tokens.colors.accent.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: tokens.colors.accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        steps[i],
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              '汽水音乐请使用官方歌单分享链接或短链。',
              style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  /// 固定在底部安全区的唯一主按钮：两种模式共用，上方带渐隐过渡。
  /// 无论「平台链接」还是「JSON 文件」，页面任何时刻都只有这一颗主按钮。
  Widget _buildBottomBar(NoraThemeTokens tokens) {
    final String label;
    final VoidCallback? onPressed;
    final bool loading;
    IconData? icon;
    if (_jsonMode) {
      if (_jsonPreview case final preview?) {
        label = _jsonSaving
            ? '正在保存…'
            : preview.playlists.isEmpty
            ? '没有可导入的歌单'
            : '确认全部导入';
        onPressed = _jsonSaving || preview.playlists.isEmpty ? null : _saveJson;
        loading = _jsonSaving;
        icon = _jsonResult != null ? Icons.check_circle : null;
      } else {
        label = _jsonParsing ? '正在读取文件…' : '选择 JSON 文件';
        onPressed = _jsonParsing || _jsonSaving ? null : _pickJson;
        loading = _jsonParsing;
      }
    } else if (_preview != null) {
      label = _saved
          ? '已保存到音乐库'
          : _saving
          ? '正在保存…'
          : '确认导入';
      onPressed = _saving || _saved ? null : _save;
      loading = _saving;
      icon = _saved ? Icons.check_circle : null;
    } else {
      label = _checking ? (_stage ?? '已读取 $_count 首…') : '解析歌单';
      onPressed = _checking || _saving ? null : _check;
      loading = _checking;
    }
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              tokens.colors.canvas.withValues(alpha: 0),
              tokens.colors.canvas.withValues(alpha: 0.92),
              tokens.colors.canvas,
            ],
            stops: const [0.0, 0.4, 1.0],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
          child: NoraPrimaryButton(
            label: label,
            icon: icon,
            loading: loading,
            fullWidth: true,
            // 纯品牌红，不使用渐变。
            gradientColors: [tokens.colors.accent, tokens.colors.accent],
            onPressed: onPressed,
          ),
        ),
      ),
    );
  }
}

/// 导入方式分段控件：浅灰圆角轨道 + 白色悬浮滑动胶囊。
class _ImportSegmented extends StatelessWidget {
  const _ImportSegmented({required this.jsonMode, required this.onChanged});

  /// 当前是否为「JSON 文件」模式。
  final bool jsonMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    Widget label(String text, bool value) => Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(value),
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              fontSize: 14,
              fontWeight: jsonMode == value ? FontWeight.w700 : FontWeight.w500,
              color: jsonMode == value
                  ? tokens.colors.textPrimary
                  : tokens.colors.textSecondary,
            ),
            child: Text(text),
          ),
        ),
      ),
    );
    return NoraLiquidGlassSurface(
      intensity: GlassIntensity.light,
      borderRadius: BorderRadius.circular(14),
      height: 44,
      padding: const EdgeInsets.all(4),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: jsonMode ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: NoraLiquidGlassSurface(
                intensity: GlassIntensity.medium,
                enableBlur: false,
                borderRadius: BorderRadius.circular(11),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          Row(children: [label('平台链接', false), label('JSON 文件', true)]),
        ],
      ),
    );
  }
}

/// JSON 文件选择卡：整张虚线卡片即点击区，选中后卡片自身转为已选状态。
/// 不使用描边/实心按钮，避免与底部固定主按钮抢焦点。
class _JsonPickCard extends StatelessWidget {
  const _JsonPickCard({
    required this.parsing,
    required this.saving,
    required this.fileName,
    required this.onTap,
  });

  final bool parsing;
  final bool saving;
  final String? fileName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final selected = fileName != null;
    return GlassCard(
      intensity: GlassIntensity.light,
      borderRadius: BorderRadius.circular(14),
      tint: selected ? tokens.colors.accent.withValues(alpha: 0.08) : null,
      border: selected
          ? Border.all(
              color: tokens.colors.accent.withValues(alpha: 0.55),
              width: 1.5,
            )
          : null,
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
              child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selected
                      ? tokens.colors.accent.withValues(alpha: 0.1)
                      : tokens.colors.surfaceVariant,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  parsing
                      ? Icons.hourglass_top
                      : (selected ? Icons.description : Icons.upload),
                  size: 20,
                  color: selected ? tokens.colors.accent : tokens.colors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                parsing
                    ? '正在读取文件…'
                    : (fileName ?? '点击选择 JSON 歌单文件'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected ? tokens.colors.accent : tokens.colors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                saving ? '正在导入，请稍候…' : '支持本应用导出的备份文件，最大 10MB',
                style: TextStyle(
                  fontSize: 12,
                  color: tokens.colors.textSecondary,
                ),
              ),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 结果反馈的语义色调：成功绿、失败红、待补输入中性灰。
enum _FeedbackTone { success, failure, neutral }

/// 一行轻量结果反馈：小图标 + 文案，替代整块大提示卡，避免红绿语义混淆。
class _FeedbackLine extends StatelessWidget {
  const _FeedbackLine({required this.text, required this.tone});

  final String text;
  final _FeedbackTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<NoraThemeTokens>()!.colors;
    final (icon, color) = switch (tone) {
      _FeedbackTone.success => (Icons.check_circle_rounded, colors.success),
      _FeedbackTone.failure => (Icons.error_outline, colors.danger),
      _FeedbackTone.neutral => (Icons.info_outline, colors.textSecondary),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              fontWeight: tone == _FeedbackTone.failure ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

/// 「检查更新」页占位：展示与平台比对的歌单差异概览，功能尚未接入。
class PlaylistRefreshPage extends ConsumerWidget {
  /// 创建检查更新页。
  const PlaylistRefreshPage({super.key});

  /// 组装检查更新页：差异指标、未接入提示与本地歌单列表。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    ref.watch(libraryProvider);
    final playlists = ref.watch(libraryProvider.notifier).playlists;
    return LibraryScaffold(
      title: '检查更新',
      trailing: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
      bodyBuilder: (topPadding) => ListView(
        padding: EdgeInsets.fromLTRB(18, topPadding, 18, 190),
        children: [
          _Notice(text: playlists.isEmpty ? '暂无平台歌单可供比较' : '正在对比本地歌单与平台最新版本'),
          Row(
            children: [
              _Metric('+0', '新增歌曲', tokens.colors.success),
              const SizedBox(width: 10),
              _Metric('-0', '下架歌曲', tokens.colors.danger),
              const SizedBox(width: 10),
              _Metric('0', '保持不变', tokens.colors.textPrimary),
            ],
          ),
          const SizedBox(height: 18),
          const _Unavailable(
            title: '平台刷新尚未接入',
            description: '当前不会请求平台、比较差异或覆盖本地歌单。',
          ),
          if (playlists.isNotEmpty) ...[
            const SizedBox(height: 18),
            const SectionTitle('本地歌单'),
            for (final playlist in playlists)
              PlaylistRow(
                playlist: playlist,
                onTap: () => context.push(
                  '/library/playlists/${Uri.encodeComponent(playlist.id)}',
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// 本地音乐页：展示下载目录扫描出的本地歌曲，支持扫描、搜索与播放。
class LocalMusicPage extends ConsumerStatefulWidget {
  /// 创建本地音乐页。
  const LocalMusicPage({super.key});

  @override
  ConsumerState<LocalMusicPage> createState() => _LocalMusicPageState();
}

/// 本地音乐页状态：维护搜索关键词，进入时确保本地索引已加载。
class _LocalMusicPageState extends ConsumerState<LocalMusicPage> {
  // 当前搜索关键词
  String _query = '';

  /// 初始化时后台确保本地音乐库存已加载。
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        unawaited(ref.read(localMusicProvider.notifier).ensureLoaded());
      }
    });
  }

  /// 组装本地音乐页：扫描面板、搜索框、播放全部与本地曲目列表。
  @override
  Widget build(BuildContext context) {
    final local = ref.watch(localMusicProvider);
    ref.watch(libraryProvider);
    final completedDownloads = {
      for (final task in ref.read(libraryProvider.notifier).downloads)
        if (task.status == DownloadTaskStatus.completed && task.path != null)
          task.path!: task.track,
    };
    final playingKey = ref.watch(
      playerProvider.select((state) => state.catalogTrack?.key),
    );
    final query = _query.toLowerCase();
    final files = local.files.where((file) {
      final track = file.withDownloadMetadata(completedDownloads[file.path]);
      return track.title.toLowerCase().contains(query) ||
          track.artists.any(
            (artist) => artist.name.toLowerCase().contains(query),
          );
    }).toList();
    return LibraryScaffold(
      title: '本地音乐',
      bodyBuilder: (topPadding) => ListView.builder(
        padding: EdgeInsets.fromLTRB(18, topPadding, 18, 190),
        itemCount: files.length + 1,
        itemBuilder: (context, index) {
          if (index > 0) {
            final file = files[index - 1];
            final track = file.withDownloadMetadata(
              completedDownloads[file.path],
            );
            return _LocalTrackRow(
              key: ValueKey('local-${file.track.key}'),
              file: file,
              track: track,
              rank: index,
              isPlaying: playingKey == track.key,
              onTap: (track) =>
                  ref.read(playerProvider.notifier).playCatalogTrack(track),
              onMore: () => _showLocalTrackActions(context, ref, file, track),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ScanPanel(
                local: local,
                onScan: () => ref.read(localMusicProvider.notifier).refresh(),
                onCancel: () => ref.read(localMusicProvider.notifier).cancel(),
              ),
              const SizedBox(height: 14),
              TextField(
                onChanged: (value) => setState(() => _query = value.trim()),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: '搜索本地歌曲',
                ),
              ),
              const SizedBox(height: 14),
              NoraPrimaryButton(
                label: '播放全部',
                icon: Icons.play_arrow,
                fullWidth: true,
                onPressed: files.isEmpty
                    ? null
                    : () => ref.read(playerProvider.notifier).playCatalogQueue([
                        for (final file in files)
                          file.withDownloadMetadata(
                            completedDownloads[file.path],
                          ),
                      ]),
              ),
              if (local.error != null) ...[
                const SizedBox(height: 16),
                _Notice(text: local.error!),
              ],
              if (local.scanning && local.files.isEmpty) ...[
                SizedBox(height: NoraThemeTokens.of(context).space.lg),
                const TrackListSkeleton(ranked: true),
              ] else if (local.scanned && files.isEmpty) ...[
                const SizedBox(height: 20),
                InlineEmpty(
                  icon: Icons.library_music_outlined,
                  title: _query.isEmpty ? '没有本地歌曲' : '没有匹配的歌曲',
                  description: _query.isNotEmpty
                      ? '试试其他关键词。'
                      : '可从歌曲的更多菜单下载。',
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// 本地歌曲行：优先展示文件内嵌标签与高清封面。
class _LocalTrackRow extends ConsumerWidget {
  /// 创建本地歌曲行；[file] 为扫描到的音频文件，[track] 为附带下载元数据的曲目。
  const _LocalTrackRow({
    super.key,
    required this.track,
    required this.file,
    required this.rank,
    required this.isPlaying,
    required this.onTap,
    required this.onMore,
  });

  final Track track;
  final LocalAudioFile file;
  final int rank;
  final bool isPlaying;
  final ValueChanged<Track>? onTap;
  final VoidCallback onMore;

  /// 组装本地歌曲行，优先显示保存在设备上的封面。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tags =
        ref.watch(localAudioTagsProvider(file)).asData?.value ?? file.tags;
    final cover =
        localCover(tags?.artwork) ??
        (isIOS ? catalogTrackCover(ref, file.sourceTrack ?? track) : null);
    return TrackRow(
      title: track.title,
      artist:
          track.artists.length == 1 && track.artists.first == ArtistRef.unknown
          ? '未知艺人'
          : track.artists.map((artist) => artist.name).join(' / '),
      source: '已下载',
      rank: rank,
      isDownloaded: true,
      cover: cover,
      isPlaying: isPlaying,
      onTap: onTap == null ? null : () => onTap!(track),
      onMore: onMore,
    );
  }
}

/// 本地歌曲操作面板：当前提供删除流程——确认后删文件、清下载记录并刷新扫描结果。
Future<void> _showLocalTrackActions(
  BuildContext context,
  WidgetRef ref,
  LocalAudioFile file,
  Track track,
) async {
  final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
  await showNoraSheet(
    context,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: Icon(Icons.music_note, color: tokens.colors.textPrimary),
          title: Text(
            track.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            track.artists.map((artist) => artist.name).join(' / '),
          ),
        ),
        const Divider(height: 1),
        ListTile(
          leading: Icon(Icons.delete_outline, color: tokens.colors.danger),
          title: Text('删除本地歌曲', style: TextStyle(color: tokens.colors.danger)),
          onTap: () async {
            Navigator.of(context, rootNavigator: true).pop();
            final ok = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => NoraGlassDialog(
                title: const Text('删除本地歌曲？'),
                content: Text(
                  '将删除「${track.title}」的本地副本，之后需要重新${file.origin == LocalAudioOrigin.imported ? '导入' : '下载'}才能播放。',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('删除'),
                  ),
                ],
              ),
            );
            if (ok != true || !context.mounted) return;
            try {
              await ref.read(localMusicRepositoryProvider).delete(file);
              ref
                  .read(libraryProvider.notifier)
                  .removeDownloadForPath(file.path);
              ref
                  .read(libraryProvider.notifier)
                  .removeDownloadForTrack(file.track.key);
              ref.read(localMusicProvider.notifier).remove(file.path);
              await ref.read(localMusicProvider.notifier).refresh();
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('本地歌曲已删除')));
              }
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('删除失败，请稍后重试')));
              }
            }
          },
        ),
      ],
    ),
  );
}

/// 按创建时间倒序排列下载任务；无时间的任务以 id 倒序兜底。
List<DownloadTask> _recentDownloads(Iterable<DownloadTask> tasks) {
  final result = tasks.toList();
  result.sort((a, b) {
    final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final byTime = bTime.compareTo(aTime);
    return byTime == 0 ? b.id.compareTo(a.id) : byTime;
  });
  return result;
}

/// 下载管理页：按进行中/失败/已取消/已完成分区展示任务，并提供并发数与规则设置。
class DownloadsPage extends ConsumerWidget {
  /// 创建下载管理页。
  const DownloadsPage({super.key});

  // 「已完成」分区在主页面最多预览的条数
  static const int _completedPreviewCount = 5;

  /// 组装下载管理页：各状态分区、清空入口与下载设置面板。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final tasks = controller.downloads;
    final running = _recentDownloads(
      tasks.where(
        (task) => {
          DownloadTaskStatus.queued,
          DownloadTaskStatus.resolving,
          DownloadTaskStatus.downloading,
        }.contains(task.status),
      ),
    );
    final failed = _recentDownloads(
      tasks.where((task) => task.status == DownloadTaskStatus.failed),
    );
    final cancelled = _recentDownloads(
      tasks.where((task) => task.status == DownloadTaskStatus.cancelled),
    );
    final completed = _recentDownloads(
      tasks.where((task) => task.status == DownloadTaskStatus.completed),
    );
    final completedShown = completed.take(_completedPreviewCount).toList();

    return LibraryScaffold(
      title: '下载管理',
      bodyBuilder: (topPadding) => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: SizedBox(height: topPadding)),
          if (tasks.isEmpty)
            const SliverToBoxAdapter(
              child: InlineEmpty(
                icon: Icons.download_outlined,
                title: '暂无下载任务',
                description: '下载的歌曲会出现在这里。',
              ),
            ),
          if (running.isNotEmpty) ...[
            _downloadSectionHeader(
              tokens,
              title: '下载中',
              count: running.length,
              icon: Icons.downloading,
              color: tokens.colors.accent,
            ),
            _downloadTaskList(running, controller),
          ],
          if (failed.isNotEmpty) ...[
            _downloadSectionHeader(
              tokens,
              title: '失败',
              count: failed.length,
              icon: Icons.error_outline,
              color: tokens.colors.danger,
              trailing: TextButton(
                onPressed: () => _confirmClearDownloads(
                  context,
                  controller,
                  title: '清空失败任务？',
                  content: '将移除 ${failed.length} 条失败记录，可以稍后重新下载。',
                  statuses: const {DownloadTaskStatus.failed},
                ),
                child: Text(
                  '清空',
                  style: TextStyle(color: tokens.colors.danger),
                ),
              ),
            ),
            _downloadTaskList(failed, controller),
          ],
          if (cancelled.isNotEmpty) ...[
            _downloadSectionHeader(
              tokens,
              title: '已取消',
              count: cancelled.length,
              icon: Icons.cancel_outlined,
              color: tokens.colors.textSecondary,
            ),
            _downloadTaskList(cancelled, controller),
          ],
          if (completed.isNotEmpty) ...[
            _downloadSectionHeader(
              tokens,
              title: '已完成',
              count: completed.length,
              icon: Icons.download_done,
              color: tokens.colors.success,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (completed.length > _completedPreviewCount)
                    TextButton(
                      onPressed: () =>
                          context.push('/library/downloads/completed'),
                      child: const Text('查看更多'),
                    ),
                  TextButton(
                    onPressed: () => _confirmClearDownloads(
                      context,
                      controller,
                      title: '清空已完成记录？',
                      content:
                          '将移除 ${completed.length} 条已完成记录，已下载的文件不受影响。',
                      statuses: const {DownloadTaskStatus.completed},
                    ),
                    child: Text(
                      '清空',
                      style: TextStyle(color: tokens.colors.danger),
                    ),
                  ),
                ],
              ),
            ),
            _downloadTaskList(completedShown, controller),
          ],

          // 下载设置
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const DownloadRulesPanel(),
                  const SettingsSectionHeader('任务并发'),
                  _DownloadToolbar(
                    parallel: controller.downloadParallel,
                    onParallelChanged: controller.setDownloadParallel,
                  ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 48)),
        ],
      ),
    );
  }
}

/// 已完成下载的完整列表页，从下载管理「已完成」分区的「查看更多」进入。
class DownloadsCompletedPage extends ConsumerWidget {
  /// 创建已完成下载列表页。
  const DownloadsCompletedPage({super.key});

  /// 组装已完成下载页：全量已完成任务列表与右上角清空入口。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final completed = _recentDownloads(
      controller.downloads.where(
        (task) => task.status == DownloadTaskStatus.completed,
      ),
    );
    return LibraryScaffold(
      title: '已完成下载',
      trailing: completed.isEmpty
          ? null
          : Builder(
              builder: (context) {
                final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
                return NoraGlassIconButton(
                  tooltip: '清空已完成记录',
                  icon: Icons.delete_sweep_outlined,
                  color: tokens.colors.danger,
                  minTapSize: kMinInteractiveDimension,
                  onTap: () => _confirmClearDownloads(
                    context,
                    controller,
                    title: '清空已完成记录？',
                    content: '将移除 ${completed.length} 条已完成记录，已下载的文件不受影响。',
                    statuses: const {DownloadTaskStatus.completed},
                  ),
                );
              },
            ),
      bodyBuilder: (topPadding) => completed.isEmpty
          ? ListView(
              padding: EdgeInsets.only(top: topPadding),
              children: const [
                InlineEmpty(
                  icon: Icons.download_done_outlined,
                  title: '暂无已完成下载',
                  description: '下载完成的歌曲会出现在这里。',
                ),
              ],
            )
          : ListView.builder(
              padding: EdgeInsets.fromLTRB(18, topPadding, 18, 190),
              itemCount: completed.length,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _downloadTaskCard(controller, completed[index]),
              ),
            ),
    );
  }
}

/// 清空指定状态下载记录前的确认对话框，确认后批量移除记录。
Future<void> _confirmClearDownloads(
  BuildContext context,
  LibraryNotifier controller, {
  required String title,
  required String content,
  required Set<DownloadTaskStatus> statuses,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => NoraGlassDialog(
      title: Text(title),
      content: Text(content),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('清空'),
        ),
      ],
    ),
  );
  if (ok == true && context.mounted) {
    controller.clearDownloadsByStatus(statuses);
  }
}

/// 下载分区标题行：图标、名称、数量与可选的右侧操作（如清空/查看更多）。
Widget _downloadSectionHeader(
  NoraThemeTokens tokens, {
  required String title,
  required int count,
  required IconData icon,
  required Color color,
  Widget? trailing,
}) {
  return SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: tokens.shape.rSm,
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: tokens.colors.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: tokens.colors.textSecondary,
            ),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    ),
  );
}

/// 渲染一组下载任务（收进统一圆角分组卡片，行间细分隔线）。
Widget _downloadTaskList(List<DownloadTask> tasks, LibraryNotifier controller) {
  return SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 18),
    sliver: SliverToBoxAdapter(
      child: Builder(
        builder: (context) {
          final tokens = NoraTokens.of(context);
          return PanelCard(
            hoverable: false,
            padding: EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < tasks.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 72,
                      endIndent: 14,
                      color: tokens.colors.hairline,
                    ),
                  _downloadTaskCard(controller, tasks[i]),
                ],
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// 已完成下载任务按状态的展示顺序与操作映射：进行中可取消，失败/取消可重试，
/// 完成则附带标签状态文案并可重试标签写入。
Widget _downloadTaskCard(LibraryNotifier controller, DownloadTask task) {
  return switch (task.status) {
    DownloadTaskStatus.queued ||
    DownloadTaskStatus.resolving ||
    DownloadTaskStatus.downloading => _DownloadTaskCard(
      track: task.track,
      message: task.message,
      status: task.status,
      progress: task.progress,
      onAction: () => controller.cancelDownload(task.id),
      actionIcon: Icons.close,
      actionLabel: '取消',
    ),
    DownloadTaskStatus.failed ||
    DownloadTaskStatus.cancelled => _DownloadTaskCard(
      track: task.track,
      message: task.message,
      status: task.status,
      onAction: () => controller.retryDownload(task.id),
      actionIcon: Icons.refresh,
      actionLabel: '重试',
    ),
    DownloadTaskStatus.completed => _DownloadTaskCard(
      track: task.track,
      message: task.metadataStatus == 'pending' &&
              task.metadataMessage.isNotEmpty
          ? task.metadataMessage
          : task.track.artists.map((artist) => artist.name).join(' / '),
      status: task.status,
      onTap: () => unawaited(controller.playDownloaded(task.track)),
      onAction: task.metadataStatus == 'pending'
          ? () => controller.retryMetadata(task.id)
          : () => unawaited(controller.playDownloaded(task.track)),
      actionIcon: task.metadataStatus == 'pending' ? Icons.refresh : Icons.play_arrow_rounded,
      actionLabel: task.metadataStatus == 'pending' ? '重试离线资料' : '离线播放',
    ),
  };
}

/// 曲库歌单详情页：展示歌单曲目，支持播放、多选管理与平台同步。
class LibraryPlaylistDetailPage extends ConsumerStatefulWidget {
  /// 创建歌单详情页，[playlistId] 为曲库歌单 id。
  const LibraryPlaylistDetailPage({super.key, required this.playlistId});
  final String playlistId;

  @override
  ConsumerState<LibraryPlaylistDetailPage> createState() =>
      _LibraryPlaylistDetailPageState();
}

/// 歌单详情页状态：维护多选集合，并在首次有曲目时预取播放链接。
class _LibraryPlaylistDetailPageState
    extends ConsumerState<LibraryPlaylistDetailPage> {
  // 是否处于多选模式
  bool _selectMode = false;
  // 是否已安排过一次播放链接预取，避免每次重建重复调度
  bool _urlPrefetchScheduled = false;
  // 向下滚动超过歌单封面区后在顶栏显示歌单标题
  bool _showHeaderTitle = false;
  final _moreButtonKey = GlobalKey();
  bool _moreMenuOpen = false;
  // 已选中曲目的 key 集合
  final Set<String> _selected = {};

  /// 进入多选模式并选中该曲目。
  void _enterSelect(String key) => setState(() {
    _selectMode = true;
    _selected.add(key);
  });

  /// 切换单个曲目的选中状态。
  void _toggleSelect(String key) => setState(() {
    if (!_selected.remove(key)) _selected.add(key);
  });

  /// 退出多选模式并清空选择。
  void _cancelSelect() => setState(() {
    _selectMode = false;
    _selected.clear();
  });

  /// 全选/全不选歌单内全部曲目。
  void _toggleAll(List<Track> tracks) => setState(() {
    final keys = tracks.map((track) => track.key.toString()).toSet();
    if (keys.isNotEmpty && _selected.length == keys.length) {
      _selected.clear();
    } else {
      _selected
        ..clear()
        ..addAll(keys);
    }
  });

  /// 下载选中曲目：排除未匹配的导入条目，选择音质后批量创建下载任务。
  Future<void> _downloadSelected(
    List<Track> tracks, {
    BuildContext? anchorContext,
  }) async {
    // 汽水元数据可按需匹配，只有其他明确不可用的导入条目被排除。
    final chosen = tracks
        .where((track) => _selected.contains(track.key.toString()))
        .where((track) => !isUnavailableImport(track))
        .toList(growable: false);
    if (chosen.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('未匹配歌曲暂不可下载')));
      return;
    }
    final choice = await chooseDownloadQuality(
      context,
      chosen,
      anchorContext: anchorContext,
      horizontalAlign: Alignment.centerRight,
    );
    if (!mounted || choice == null) return;
    final result = ref
        .read(libraryProvider.notifier)
        .createDownloadTasks(chosen, quality: choice.quality);
    _cancelSelect();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.skipped == 0
              ? '已加入 ${result.created} 首下载任务'
              : '已加入 ${result.created} 首下载任务，${result.skipped} 首已在下载或已完成',
        ),
      ),
    );
  }

  /// 批量将选中歌曲加入其他本地歌单，完成后退出多选模式。
  Future<void> _addSelectedToPlaylist(
    LibraryPlaylist playlist,
    List<Track> tracks,
  ) async {
    final chosen = tracks
        .where((track) => _selected.contains(track.key.toString()))
        .toList(growable: false);
    if (chosen.isEmpty) return;
    final done = await CatalogTrackActions.choosePlaylistForTracks(
      context,
      ref,
      chosen,
      excludePlaylistId: playlist.id,
    );
    if (done && mounted) _cancelSelect();
  }

  /// 批量移除选中歌曲：确认后从当前歌单剔除，不影响收藏与本地文件。
  Future<void> _removeSelected(LibraryPlaylist playlist) async {
    final count = _selected.length;
    if (count == 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => NoraGlassDialog(
        title: const Text('移除歌曲？'),
        content: Text('将从「${playlist.title}」移除 $count 首歌曲，不会影响收藏与本地文件。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final removed = ref
        .read(libraryProvider.notifier)
        .removeTracks(playlist.id, _selected);
    _cancelSelect();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已移除 $removed 首歌曲')));
  }

  Future<void> _playPlaylist(List<Track> tracks, {bool shuffle = false}) {
    final playable = tracks
        .where((track) => !isUnavailableImport(track))
        .toList();
    if (shuffle) playable.shuffle();
    return ref.read(playerProvider.notifier).playCatalogQueue(playable);
  }

  /// 组装歌单详情：歌单头信息、播放全部、多选操作栏与曲目列表。
  /// 首次拿到非空曲目时，后台预取前几首可播放曲目的链接以加速起播。
  @override
  Widget build(BuildContext context) {
    ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final playlist = controller.byId(widget.playlistId);
    final tracks = playlist?.tracks ?? const <Track>[];
    final collectionError = controller.collectionError(widget.playlistId);
    final actionTransitionDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : NoraTokens.of(context).motion.fast;
    if (!_urlPrefetchScheduled && tracks.isNotEmpty) {
      _urlPrefetchScheduled = true;
      final candidates = tracks
          .where((track) => !isUnavailableImport(track))
          .take(3)
          .toList(growable: false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || candidates.isEmpty) return;
        ref.read(playerProvider.notifier).primeCatalogTracks(candidates);
      });
    }
    return LibraryScaffold(
      title: playlist?.title ?? '我的歌单',
      showTitle: playlist == null || _showHeaderTitle,
      trailing: playlist == null
          ? null
          : NoraGlassIconButton(
              key: _moreButtonKey,
              tooltip: '更多操作',
              onTap: () => unawaited(_showMore(playlist)),
              icon: Icons.more_vert,
              minTapSize: kMinInteractiveDimension,
            ),
      bodyBuilder: (topPadding) => NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth != 0 ||
              notification.metrics.axis != Axis.vertical) {
            return false;
          }
          final next = notification.metrics.pixels > 84;
          if (next != _showHeaderTitle) {
            setState(() => _showHeaderTitle = next);
          }
          return false;
        },
        child: ListView(
          padding: NoraPlaylistDetailTokens.pageInsets.copyWith(
            top: topPadding,
            bottom: 190,
          ),
          children: [
            if (playlist == null)
              const InlineEmpty(
                icon: Icons.error_outline,
                title: '歌单不存在',
                description: '这个本地歌单可能已被删除。',
              )
            else ...[
              _LibraryPlaylistHeader(
                playlist: playlist,
                synced: playlist.platform != null && collectionError == null
                    ? !controller.collecting(playlist.id)
                    : null,
              ),
              Padding(
                padding: NoraPlaylistDetailTokens.libraryActionInsets,
                child: AnimatedSwitcher(
                  duration: actionTransitionDuration,
                  reverseDuration: Duration.zero,
                  switchInCurve: MotionCurves.contentFade,
                  child: _selectMode && tracks.isNotEmpty
                      ? TrackSelectionBar(
                          selectedCount: _selected.length,
                          allSelected: _selected.length == tracks.length,
                          onToggleAll: () => _toggleAll(tracks),
                          onAddToPlaylist: () => unawaited(
                            _addSelectedToPlaylist(playlist, tracks),
                          ),
                          onDownloadWithContext: (downloadContext) => unawaited(
                            _downloadSelected(
                              tracks,
                              anchorContext: downloadContext,
                            ),
                          ),
                          onDelete: () => _removeSelected(playlist),
                          onCancel: _cancelSelect,
                          margin: EdgeInsets.zero,
                          usePlaylistGrid: true,
                        )
                      : PlaylistPlaybackActions(
                          onPlayAll: tracks.isEmpty
                              ? null
                              : () => unawaited(_playPlaylist(tracks)),
                          onShuffle: tracks.isEmpty
                              ? null
                              : () => unawaited(
                                  _playPlaylist(tracks, shuffle: true),
                                ),
                          onManage: tracks.isEmpty
                              ? null
                              : () => setState(() => _selectMode = true),
                        ),
                ),
              ),
              if (playlist.tracks.any(isUnavailableImport))
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('未匹配歌曲保留原始信息，暂不可播放。'),
                ),
              if (collectionError case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _Notice(text: error),
                ),
              if (tracks.isEmpty)
                const InlineEmpty(
                  icon: Icons.music_note_outlined,
                  title: '歌单还是空的',
                  description: '可以从播放器或收藏中加入歌曲。',
                )
              else
                for (var index = 0; index < tracks.length; index++)
                  Consumer(
                    builder: (context, rowRef, _) {
                      final track = tracks[index];
                      final cover = catalogTrackCover(rowRef, track);
                      return TrackRow(
                        key: ValueKey('playlist-${playlist.id}-${track.key}'),
                        title: track.title,
                        artist:
                            '${track.artists.map((artist) => artist.name).join(' / ')}'
                            '${isUnavailableImport(track) ? ' · 未匹配，暂不可播放' : ''}',
                        album: isUnavailableImport(track)
                            ? '未匹配 · 暂不可播放'
                            : track.album?.title,
                        source:
                            track.importSource?.value ??
                            track.key.sourceCode.value,
                        rank: index + 1,
                        isDownloaded: rowRef
                            .read(libraryProvider.notifier)
                            .isDownloaded(track),
                        cover: cover,
                        coverSize: NoraPlaylistDetailTokens.trackCoverSize,
                        coverRadius:
                            NoraPlaylistDetailTokens.libraryTrackCoverRadius,
                        layout: TrackRowLayout.libraryPlaylist,
                        selectMode: _selectMode,
                        selected: _selected.contains(track.key.toString()),
                        onLongPress: () => _enterSelect(track.key.toString()),
                        onSelectToggle: () =>
                            _toggleSelect(track.key.toString()),
                        onTap: isUnavailableImport(track)
                            ? null
                            : () => ref
                                  .read(playerProvider.notifier)
                                  .playCatalogQueue(
                                    tracks
                                        .where((t) => !isUnavailableImport(t))
                                        .toList(),
                                    startTrack: track,
                                  ),
                        onMore: isUnavailableImport(track)
                            ? null
                            : () => showCatalogTrackActions(context, track),
                      );
                    },
                  ),
            ],
          ],
        ),
      ),
    );
  }

  /// 触发平台同步并用 SnackBar 反馈同步结果或错误。
  Future<void> _syncPlaylist(LibraryPlaylist playlist) async {
    final count = await ref
        .read(libraryProvider.notifier)
        .syncPlaylist(playlist.id);
    if (!mounted) return;
    final controller = ref.read(libraryProvider.notifier);
    final message = count == null
        ? controller.collectionError(playlist.id) ?? '同步歌单失败，请重试'
        : '已同步 $count 首歌曲';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// 等待右上角菜单收起，再执行选中的歌单操作。
  Future<void> _showMore(LibraryPlaylist playlist) async {
    if (_moreMenuOpen) return;
    _moreMenuOpen = true;
    try {
      final action = await showLibraryPlaylistMenu(
        context,
        anchorKey: _moreButtonKey,
        canSync: playlist.platform != null ||
            legacyPlaylistPlatform(playlist.id) != null,
        syncing: ref.read(libraryProvider.notifier).collecting(playlist.id),
        hasTracks: playlist.tracks.isNotEmpty,
      );
      if (!mounted) return;
      switch (action) {
        case LibraryPlaylistMenuAction.sync:
          unawaited(_syncPlaylist(playlist));
        case LibraryPlaylistMenuAction.select:
          _enterSelect(playlist.tracks.first.key.toString());
        case LibraryPlaylistMenuAction.delete:
          await _confirmDelete(playlist);
        case null:
          break;
      }
    } finally {
      _moreMenuOpen = false;
    }
  }

  /// 确认后删除当前歌单并返回曲库主页。
  Future<void> _confirmDelete(LibraryPlaylist playlist) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => NoraGlassDialog(
        title: const Text('删除歌单？'),
        content: Text('将删除「${playlist.title}」，不会影响收藏和播放历史。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      ref.read(libraryProvider.notifier).removePlaylist(playlist.id);
      routeBack(context, '/library');
    }
  }
}

class _LibraryPlaylistHeader extends ConsumerWidget {
  const _LibraryPlaylistHeader({required this.playlist, required this.synced});

  final LibraryPlaylist playlist;
  final bool? synced;

  String get _statistics {
    var duration = Duration.zero;
    var hasMissingDuration = false;
    for (final track in playlist.tracks) {
      final value = track.duration;
      if (value == null || value == Duration.zero) {
        hasMissingDuration = true;
      } else {
        duration += value;
      }
    }
    final count = '${playlist.tracks.length} 首';
    if (duration == Duration.zero) return count;
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final length = hours > 0
        ? '$hours小时$minutes分'
        : minutes > 0
        ? '$minutes分'
        : '${duration.inSeconds}秒';
    return '$count · ${hasMissingDuration ? '≥' : ''}$length';
  }

  Widget _buildCover(WidgetRef ref) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: NoraPlaylistDetailTokens.heroRadius,
        boxShadow: [NoraPlaylistDetailTokens.libraryHeroShadow],
      ),
      child: NoraHero(
        tag: 'library-playlist-cover:${playlist.id}',
        borderRadius: NoraPlaylistDetailTokens.heroRadius,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: const BoxDecoration(
            borderRadius: NoraPlaylistDetailTokens.heroRadius,
            border: Border.fromBorderSide(
              BorderSide(color: NoraPlaylistDetailTokens.libraryHeroStroke),
            ),
          ),
          child: Stack(
            children: [
              CoverImage(
                semanticLabel: '${playlist.title} 封面',
                size: NoraPlaylistDetailTokens.libraryHeroSize,
                shimmerWhileLoading: true,
                image: libraryPlaylistCover(
                  ref,
                  playlist,
                  preferHighResolution: true,
                ),
                title: playlist.title,
                gradientColors: libraryPlaylistGradient(playlist.title),
                borderRadius: NoraPlaylistDetailTokens.heroRadius,
              ),
              const Positioned(
                right: NoraPlaylistDetailTokens.libraryHeartInset,
                bottom: NoraPlaylistDetailTokens.libraryHeartInset,
                child: SizedBox.square(
                  dimension: NoraPlaylistDetailTokens.libraryHeartSize,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: NoraPlaylistDetailTokens.libraryHeartFill,
                      shape: CircleBorder(
                        side: NoraPlaylistDetailTokens.libraryHeartBorder,
                      ),
                    ),
                    child: Icon(
                      Icons.favorite_rounded,
                      size: NoraPlaylistDetailTokens.libraryHeartIconSize,
                      color: NoraPlaylistDetailTokens.libraryHeartColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _syncStatus(NoraTokens tokens, bool synced) {
    final dark = tokens.brightness == Brightness.dark;
    final colors = tokens.colors;
    final color = synced
        ? (dark
              ? colors.success
              : NoraPlaylistDetailTokens.librarySyncTextLight)
        : colors.textSecondary;
    final background = synced
        ? (dark
              ? colors.successSubtle
              : NoraPlaylistDetailTokens.librarySyncFillLight)
        : colors.surfaceVariant;

    return Container(
      padding: NoraPlaylistDetailTokens.librarySyncInsets,
      decoration: BoxDecoration(
        borderRadius: NoraPlaylistDetailTokens.librarySyncRadius,
        color: background,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: tokens.space.xs,
        children: [
          SizedBox.square(
            dimension: NoraPlaylistDetailTokens.librarySyncDotSize,
            child: DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
          ),
          Text(
            synced ? '已同步' : '同步中',
            style: tokens.typo.label.copyWith(color: color),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    final muted = dark
        ? colors.textTertiary
        : NoraPlaylistDetailTokens.libraryMutedLight;
    const metadataIconSize = NoraPlaylistDetailTokens.libraryMetadataIconSize;
    final metadataStyle = tokens.typo.caption.merge(
      NoraPlaylistDetailTokens.libraryMetadataStyle,
    );
    final origin = playlist.originLabel;
    final source = playlist.platform == 'qs'
        ? origin.replaceFirst('汽水', '汽水音乐')
        : origin;
    final synced = this.synced;

    final title = Row(
      spacing: NoraPlaylistDetailTokens.libraryTitleGap,
      children: [
        Flexible(
          child: Semantics(
            header: true,
            child: Text(
              playlist.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.typo.title
                  .merge(NoraPlaylistDetailTokens.libraryTitleStyle)
                  .copyWith(
                    color: dark
                        ? colors.textPrimary
                        : NoraPlaylistDetailTokens.libraryTitleLight,
                  ),
              textHeightBehavior: const TextHeightBehavior(
                applyHeightToFirstAscent: false,
              ),
            ),
          ),
        ),
        Icon(Icons.edit_outlined, size: metadataIconSize, color: muted),
      ],
    );

    final attribution = Row(
      spacing: NoraPlaylistDetailTokens.libraryMetadataGap,
      children: [
        SizedBox.square(
          dimension: NoraPlaylistDetailTokens.sourceBadgeSize,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: NoraPlaylistDetailTokens.librarySourceBadge,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.music_note_rounded,
              size: NoraPlaylistDetailTokens.libraryNoteIconSize,
              color: colors.textOnAccent,
            ),
          ),
        ),
        Flexible(
          child: Text(
            source.isEmpty ? '本地歌单' : source,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: metadataStyle.copyWith(
              fontWeight: FontWeight.w500,
              color: dark
                  ? colors.textSecondary
                  : NoraPlaylistDetailTokens.librarySourceLight,
            ),
          ),
        ),
        if (playlist.platform != null)
          Icon(
            Icons.chevron_right_rounded,
            size: metadataIconSize,
            color: dark ? muted : NoraPlaylistDetailTokens.libraryRankLight,
          ),
      ],
    );

    final statistics = FittedBox(
      alignment: Alignment.centerLeft,
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: NoraPlaylistDetailTokens.librarySyncGap,
        children: [
          Text(
            _statistics,
            style: tokens.typo.numeric
                .merge(NoraPlaylistDetailTokens.libraryMetadataStyle)
                .copyWith(
                  fontWeight: FontWeight.w400,
                  color: dark
                      ? colors.textSecondary
                      : NoraPlaylistDetailTokens.libraryStatsLight,
                ),
          ),
          if (synced != null) _syncStatus(tokens, synced),
        ],
      ),
    );

    return SizedBox(
      height: NoraPlaylistDetailTokens.libraryHeroSize,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: NoraPlaylistDetailTokens.heroGap,
        children: [
          _buildCover(ref),
          Expanded(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: NoraPlaylistDetailTokens.libraryHeaderTextScale,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: NoraPlaylistDetailTokens.libraryMetadataGap,
                    children: [
                      title,
                      attribution,
                      Text(
                        '暂无简介',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: metadataStyle.copyWith(color: muted),
                      ),
                    ],
                  ),
                  statistics,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 曲库页面共用背景与持久化错误提示。子页的顶栏叠在滚动内容上方。
class LibraryScaffold extends StatelessWidget {
  const LibraryScaffold({
    super.key,
    required this.title,
    required Widget Function(double) this.bodyBuilder,
    this.showTitle = true,
    this.trailing,
    this.toolbar,
    this.toolbarHeight,
    this.toolbarInsets,
  }) : child = null;

  const LibraryScaffold.root({super.key, required Widget this.child})
    : title = null,
      showTitle = false,
      trailing = null,
      toolbar = null,
      toolbarHeight = null,
      toolbarInsets = null,
      bodyBuilder = null;

  final String? title;
  final bool showTitle;
  final Widget? trailing;
  final Widget? toolbar;
  final double? toolbarHeight;
  final EdgeInsets? toolbarInsets;
  final Widget? child;
  final Widget Function(double topPadding)? bodyBuilder;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: NoraPageBackdrop(
        child: Column(
          children: [
            Expanded(
              child: bodyBuilder == null
                  ? SafeArea(bottom: false, child: child!)
                  : ImmersiveGlassAppBar(
                      header:
                          toolbar ??
                          NoraGlassToolbar(
                            title: title,
                            showTitle: showTitle,
                            trailing: trailing,
                            onBack: () => routeBack(context, '/library'),
                          ),
                      toolbarHeight: toolbarHeight,
                      toolbarInsets: toolbarInsets,
                      bodyBuilder: bodyBuilder!,
                    ),
            ),
            Consumer(
              builder: (context, ref, _) {
                final persistence = ref.read(libraryPersistenceProvider);
                return ValueListenableBuilder<String?>(
                  valueListenable: persistence.error,
                  builder: (context, error, _) => error == null
                      ? const SizedBox.shrink()
                      : SafeArea(
                          top: false,
                          child: ListTile(
                            title: Text(error),
                            trailing: TextButton(
                              onPressed: () async {
                                try {
                                  await persistence.retry();
                                } catch (_) {}
                              },
                              child: const Text('重试'),
                            ),
                          ),
                        ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// 入口卡片底色:主色按比例混入当前页面底色,得到同色系的浅色卡面。
/// [strength] 高亮卡(我的收藏)取较大值,普通功能卡取较小值。
Color _entryTint(BuildContext context, Color color, double strength) {
  final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
  final base = tokens.colors.surface;
  return Color.alphaBlend(color.withValues(alpha: strength), base);
}

/// 入口卡片 - 大卡片（我的收藏）：玻璃拟态横幅，带按压缩放动效与右下角水印。
class _GlassEntry extends StatefulWidget {
  /// 创建入口大卡片；[colors] 为图标渐变与卡面着色，[watermark] 可选装饰图形。
  const _GlassEntry({
    required this.icon,
    required this.colors,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.watermark,
  });

  final IconData icon;
  final List<Color> colors;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// 卡片右下角的同色系装饰图形。
  final IconData? watermark;

  @override
  State<_GlassEntry> createState() => _GlassEntryState();
}

/// 入口大卡片状态：按下时轻微缩放的动画控制器。
class _GlassEntryState extends State<_GlassEntry>
    with SingleTickerProviderStateMixin {
  // 按压缩放动画控制器
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  /// 初始化 150ms 的按下缩放动画。
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.985,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  }

  /// 销毁时释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 组装大卡片：水印、渐变图标、标题副标题与右箭头。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final accent = widget.colors.first;

    return ScaleTransition(
      scale: _scaleAnimation,
      child: GlassCard(
        intensity: GlassIntensity.light,
        padding: EdgeInsets.zero,
        borderRadius: tokens.shape.rLg,
        tint: _entryTint(context, accent, 0.14),
        shadows: [
          BoxShadow(
            color: accent.withValues(alpha: 0.18),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTapDown: (_) => _controller.forward(),
            onTapUp: (_) {
              _controller.reverse();
              widget.onTap();
            },
            onTapCancel: () => _controller.reverse(),
            borderRadius: tokens.shape.rLg,
            child: Stack(
              children: [
                if (widget.watermark != null)
                  Positioned(
                    right: -14,
                    bottom: -22,
                    child: Icon(
                      widget.watermark,
                      size: 104,
                      color: accent.withValues(alpha: 0.16),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                  child: Row(
                    children: [
                      // 渐变图标
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: widget.colors,
                          ),
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.35),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Icon(widget.icon, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 16),
                      // 文字信息
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: tokens.colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.subtitle,
                              style: TextStyle(
                                fontSize: 13,
                                color: tokens.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // 箭头
                      Icon(
                        Icons.chevron_right,
                        color: tokens.colors.textSecondary,
                        size: 24,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 玻璃形态功能瓦片 - 小卡片（图标在左、文字在右），用于曲库功能网格。
class _GlassTile extends StatefulWidget {
  /// 创建功能瓦片；[colors] 为图标渐变色，[onTap] 为点击回调。
  const _GlassTile(
    this.title,
    this.subtitle,
    this.icon,
    this.colors,
    this.onTap, {
    this.loadingSubtitle = false,
  });

  final String title;
  final String subtitle;
  final bool loadingSubtitle;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  State<_GlassTile> createState() => _GlassTileState();
}

/// 功能瓦片状态：按下时轻微缩放的动画控制器。
class _GlassTileState extends State<_GlassTile>
    with SingleTickerProviderStateMixin {
  // 按压缩放动画控制器
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  /// 初始化 150ms 的按下缩放动画。
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.982,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  }

  /// 销毁时释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 组装功能瓦片：渐变图标与标题副标题。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final accent = widget.colors.first;

    return ScaleTransition(
      scale: _scaleAnimation,
      child: GlassCard(
        intensity: GlassIntensity.light,
        padding: EdgeInsets.zero,
        borderRadius: tokens.shape.rMd,
        tint: _entryTint(context, accent, 0.1),
        shadows: [
          BoxShadow(
            color: accent.withValues(alpha: 0.14),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTapDown: (_) => _controller.forward(),
            onTapUp: (_) {
              _controller.reverse();
              widget.onTap();
            },
            onTapCancel: () => _controller.reverse(),
            borderRadius: tokens.shape.rMd,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 10, 14),
              child: Row(
                children: [
                  // 渐变图标
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: widget.colors,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(widget.icon, color: Colors.white, size: 23),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        NoraSkeletonTransition(
                          loading: widget.loadingSubtitle,
                          skeleton: NoraSkeletonLine(
                            style: tokens.typo.caption,
                            widthFactors: const [0.62],
                          ),
                          child: Text(
                            widget.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: tokens.colors.textSecondary.withValues(alpha: 0.7),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 歌单分组容器:白底大圆角卡片,内部子项之间以细分隔线相连。
class PlaylistGroupCard extends StatelessWidget {
  /// 创建分组卡片，[children] 为依次排列并自动加分隔线的子项。
  const PlaylistGroupCard({super.key, required this.children});

  final List<Widget> children;

  /// 组装分组卡片：子项之间插入细线分隔。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    // 与发现页/我的页其余卡片统一使用轻玻璃材质；分隔线从封面右侧（12+52+12）起，
    // 与标题文字左缘对齐。
    final radius = tokens.components.card.radius.clamp(16.0, 20.0);
    return GlassCard(
      intensity: GlassIntensity.light,
      borderRadius: BorderRadius.circular(radius),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0)
              Divider(
                height: 0.6,
                thickness: 0.6,
                indent: 80,
                endIndent: 16,
                color: tokens.colors.hairline,
              ),
            children[index],
          ],
        ],
      ),
    );
  }
}

/// 曲库歌单行：封面、标题、曲目数与来源标签，可选删除或「⋮」更多操作。
class PlaylistRow extends ConsumerStatefulWidget {
  /// 创建歌单行；[grouped] 为 true 时卡面背景交给 [PlaylistGroupCard]。
  const PlaylistRow({
    super.key,
    required this.playlist,
    required this.onTap,
    this.onDelete,
    this.onMore,
    this.dragHandle,
    this.grouped = false,
  });
  final LibraryPlaylist playlist;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  /// 右侧「⋮」菜单;为 null 时回退到 chevron/删除按钮。
  final VoidCallback? onMore;

  /// 可选右侧拖拽排序手柄（管理页使用）。
  final Widget? dragHandle;

  /// 分组模式下不再自绘卡片底与圆角,由 [PlaylistGroupCard] 提供。
  final bool grouped;

  @override
  ConsumerState<PlaylistRow> createState() => PlaylistRowState();
}

/// 歌单行状态：维护按压缩放反馈。
class PlaylistRowState extends ConsumerState<PlaylistRow> {
  // 是否处于按下状态
  bool _pressed = false;

  /// 组装歌单行：整行可点，按压缩放并展示封面、信息与操作按钮。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final playlist = widget.playlist;
    final row = GestureDetector(
      key: ValueKey('playlist-${playlist.id}'),
      // 命中整行（包括封面、文字之间的留白），避免点击留白时首击无响应。
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: Padding(
          padding: widget.grouped
              ? const EdgeInsets.fromLTRB(14, 10, 8, 10)
              : const EdgeInsets.all(10),
          child: Row(
            children: [
              NoraHero(
                tag: 'library-playlist-cover:${playlist.id}',
                borderRadius: BorderRadius.circular(12),
                child: CoverImage(
                  semanticLabel: '${playlist.title} 封面',
                  size: 54,
                  shimmerWhileLoading: true,
                  image: libraryPlaylistCover(ref, playlist),
                  title: playlist.title,
                  gradientColors: libraryPlaylistGradient(playlist.title),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 12),
              // 信息区域
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      playlist.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          '${playlist.tracks.length} 首',
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _OriginChip(label: playlist.originLabel),
                      ],
                    ),
                  ],
                ),
              ),
              // 操作按钮
              if (widget.onMore != null)
                IconButton(
                  tooltip: '更多操作',
                  onPressed: widget.onMore,
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 20,
                    color: tokens.colors.textTertiary,
                  ),
                )
              else if (widget.onDelete != null)
                IconButton(
                  tooltip: '删除歌单',
                  onPressed: widget.onDelete,
                  icon: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: tokens.colors.textSecondary,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              if (widget.dragHandle != null) widget.dragHandle!,
            ],
          ),
        ),
      ),
    );

    if (widget.grouped) {
      return SizedBox(width: double.infinity, child: row);
    }

    return GlassCard(
      intensity: GlassIntensity.light,
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.zero,
      borderRadius: tokens.shape.rMd,
      child: row,
    );
  }
}

/// 歌单来源小标签(平台名 / 发现收藏 / 本地等)。
class _OriginChip extends StatelessWidget {
  /// 创建来源标签；[label] 为空时不渲染任何内容。
  const _OriginChip({required this.label});

  final String label;

  /// 组装来源胶囊标签。
  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.045),
          borderRadius: tokens.shape.rPill,
          border: Border.all(color: tokens.colors.hairline, width: 0.6),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: tokens.colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// 本地扫描面板：展示扫描结果数量与说明，提供刷新/停止扫描按钮。
class _ScanPanel extends StatelessWidget {
  /// 创建扫描面板；[local] 为本地音乐状态，[onScan]/[onCancel] 触发或停止扫描。
  const _ScanPanel({
    required this.local,
    required this.onScan,
    required this.onCancel,
  });
  final LocalMusicState local;
  final VoidCallback onScan;
  final VoidCallback onCancel;

  /// 组装扫描面板：扫描中显示「停止扫描」，否则显示刷新或重试扫描。
  @override
  Widget build(BuildContext context) => _Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text('应用下载目录'),
            const Spacer(),
            Text('${local.files.length} 首'),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '已下载的歌曲可离线播放。',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context)
                .extension<NoraThemeTokens>()!
                .colors
                .textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        if (local.scanning)
          NoraSecondaryButton(
            label: '停止扫描',
            icon: Icons.stop,
            fullWidth: true,
            onPressed: onCancel,
          )
        else
          NoraSecondaryButton(
            label: local.error == null ? '刷新' : '重试扫描',
            icon: Icons.refresh,
            fullWidth: true,
            onPressed: onScan,
          ),
      ],
    ),
  );
}

/// 下载并发数设置工具条：显示当前并行任务数并可调整。
class _DownloadToolbar extends StatelessWidget {
  /// 创建下载工具条；[parallel] 为当前并发数，[onParallelChanged] 回调新值。
  const _DownloadToolbar({
    required this.parallel,
    required this.onParallelChanged,
  });
  final int parallel;
  final ValueChanged<int> onParallelChanged;

  /// 组装工具条：标题与并发数步进器，保持与上方设置卡片一致的清爽风格。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return PanelCard(
      hoverable: false,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Text(
            '并行任务',
            style: tokens.typo.body.copyWith(
              fontWeight: FontWeight.w600,
              color: tokens.colors.textPrimary,
            ),
          ),
          const Spacer(),
          _Stepper(value: parallel, onChanged: onParallelChanged),
        ],
      ),
    );
  }
}

/// 数值步进器：减号/当前值/加号，边界值时禁用对应按钮。
class _Stepper extends StatelessWidget {
  /// 创建步进器；取值范围由调用方按钮禁用逻辑约束（当前 1-5）。
  const _Stepper({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  /// 组装步进器。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: tokens.colors.surfaceVariant,
        borderRadius: tokens.shape.rSm,
      ),
      child: Row(
        children: [
          _StepperButton(
            icon: Icons.remove,
            onTap: value > 1 ? () => onChanged(value - 1) : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('$value'),
          ),
          _StepperButton(
            icon: Icons.add,
            onTap: value < 5 ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

/// 步进器按钮：[onTap] 为 null 时呈禁用态（半透明）。
class _StepperButton extends StatelessWidget {
  /// 创建步进器按钮。
  const _StepperButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  /// 组装按钮图标。
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: NoraThemeTokens.of(context).shape.rSm,
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Icon(
        icon,
        size: 16,
        color: onTap == null
            ? Theme.of(context)
                  .extension<NoraThemeTokens>()!
                  .colors
                  .textSecondary
                  .withValues(alpha: 0.4)
            : Theme.of(context)
                  .extension<NoraThemeTokens>()!
                  .colors
                  .textPrimary,
      ),
    ),
  );
}

/// 导入页的平台选择网格：每行三个来源芯片。
class _SourceGrid extends StatelessWidget {
  /// 创建来源网格；[value] 为当前选中的来源编码。
  const _SourceGrid({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  // 支持导入的平台（编码, 显示名）
  static const _sources = [
    ('kw', '酷我'),
    ('kg', '酷狗'),
    ('tx', 'QQ音乐'),
    ('wy', '网易云'),
    ('mg', '咪咕'),
    ('qs', '汽水'),
  ];

  /// 按每行三个换行排列来源芯片。
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var row = 0; row < _sources.length; row += 3) ...[
          if (row > 0) const SizedBox(height: 10),
          Row(
            children: [
              for (var i = row; i < row + 3 && i < _sources.length; i++) ...[
                if (i > row) const SizedBox(width: 10),
                Expanded(
                  child: _SourceChip(
                    source: _sources[i].$1,
                    label: _sources[i].$2,
                    selected: _sources[i].$1 == value,
                    onTap: () => onChanged(_sources[i].$1),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// 平台来源芯片：品牌圆标 + 名称，选中时高亮描角标。
class _SourceChip extends StatelessWidget {
  /// 创建来源芯片；[selected] 标记是否为当前来源。
  const _SourceChip({
    required this.source,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String source;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  // 各平台品牌样式：（底色, 圆标文字, 文字颜色）
  static const _brands = {
    'kw': (Color(0xFFFFD100), 'K', Color(0xFFE60012)),
    'kg': (Color(0xFF2E6BE6), 'K', Colors.white),
    'tx': (Color(0xFF31C27C), 'Q', Colors.white),
    'wy': (Color(0xFFEC4141), '云', Colors.white),
    'mg': (Color(0xFFE60026), '咪', Colors.white),
    'qs': (Color(0xFF121216), '汽', Colors.white),
  };

  /// 组装来源芯片：品牌圆标、名称与选中标记角标。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final brand = _brands[source]!;
    // clipBehavior 必须为 none：选中角标溢出到卡片右上外缘，默认裁剪会切掉它。
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GlassCard(
          intensity: GlassIntensity.light,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          borderRadius: BorderRadius.circular(14),
          tint: selected ? tokens.colors.accent.withValues(alpha: 0.14) : null,
          border: selected
              ? Border.all(color: tokens.colors.accent, width: 1.5)
              : null,
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: brand.$1,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  brand.$2,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: brand.$3,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        // 选中角标压在卡片右上外缘，并用页面底色描边环与卡片拉开距离，
        // 避免与平台名称挤在一起。
        if (selected)
          Positioned(
            top: -5,
            right: -5,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: tokens.colors.accent,
                shape: BoxShape.circle,
                border: Border.all(color: tokens.colors.canvas, width: 2),
              ),
              child: const Icon(Icons.check, size: 10, color: Colors.white),
            ),
          ),
      ],
    );
  }
}

/// JSON 歌单格式说明页：展示最小模板与字段规则。
class JsonPlaylistHelpPage extends StatelessWidget {
  const JsonPlaylistHelpPage({super.key});

  static const template = '''{
  "type": "playList_v2",
  "data": [{
    "id": "my-playlist",
    "name": "我的歌单",
    "list": [{
      "name": "歌曲名",
      "singer": "歌手名",
      "source": "wy",
      "interval": "03:45",
      "meta": {"songId": 123456}
    }]
  }]
}''';

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return LibraryScaffold(
      title: 'JSON 歌单格式',
      bodyBuilder: (topPadding) => ListView(
        padding: EdgeInsets.fromLTRB(18, topPadding, 18, 190),
        children: [
          const Text('创建步骤', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text('新建一个 UTF-8 文本文件，顶层 type 写 playList_v2，在 data 中放入一个或多个歌单。保存为 .json 后从导入页选择。'),
          const SizedBox(height: 18),
          const Text('最小模板', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _Surface(
            child: SelectableText(
              template,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.5),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                Clipboard.setData(const ClipboardData(text: template));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('模板已复制')));
              },
              icon: const Icon(Icons.copy),
              label: const Text('复制模板'),
            ),
          ),
          const Text('字段说明', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('必填：歌单 name、歌曲 name、singer、source、meta.songId。'),
                const SizedBox(height: 6),
                const Text('source：kw 酷我、kg 酷狗、tx QQ 音乐、wy 网易云、mg 咪咕。酷狗使用 meta.hash；咪咕还需要 meta.copyrightId。'),
                const SizedBox(height: 6),
                const Text('选填：id、interval、meta.albumName、meta.albumId、meta.picUrl、meta.qualitys。'),
                const SizedBox(height: 6),
                Text('注意：使用英文双引号；不要写注释或尾随逗号；歌曲 ID 必须来自对应平台。异常歌曲会跳过并在预览中说明。', style: TextStyle(color: tokens.colors.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 单指标统计卡：等宽伸展的数值 + 标签，用于最近播放页指标行。
class _Metric extends StatelessWidget {
  /// 创建指标卡；[color] 为数值颜色。
  const _Metric(this.value, this.label, this.color);
  final String value;
  final String label;
  final Color color;

  /// 组装指标卡，数值过长时自动缩放。
  @override
  Widget build(BuildContext context) => Expanded(
    child: _Surface(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: Theme.of(context)
                  .extension<NoraThemeTokens>()!
                  .colors
                  .textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}

/// 页内空状态占位：图标 + 标题 + 说明文案。
class InlineEmpty extends StatelessWidget {
  /// 创建空状态占位。
  const InlineEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title;
  final String description;

  /// 组装空状态占位。
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
    child: Column(
      children: [
        Icon(
          icon,
          size: 42,
          color: Theme.of(context)
              .extension<NoraThemeTokens>()!
              .colors
              .textSecondary
              .withValues(alpha: 0.45),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          description,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context)
                .extension<NoraThemeTokens>()!
                .colors
                .textSecondary,
          ),
        ),
      ],
    ),
  );
}

/// 「功能未接入」提示卡：图标 + 标题 + 说明，用于占位功能页。
class _Unavailable extends StatelessWidget {
  /// 创建未接入提示卡。
  const _Unavailable({required this.title, required this.description});
  final String title;
  final String description;
  /// 组装未接入提示卡。
  @override
  Widget build(BuildContext context) => _Surface(
    child: Column(
      children: [
        Icon(
          Icons.info_outline,
          size: 30,
          color: Theme.of(context)
              .extension<NoraThemeTokens>()!
              .colors
              .textSecondary,
        ),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
        Text(
          description,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context)
                .extension<NoraThemeTokens>()!
                .colors
                .textSecondary,
          ),
        ),
      ],
    ),
  );
}

/// 黄色警告提示条：展示单行或多行提示文本。
class _Notice extends StatelessWidget {
  /// 创建提示条。
  const _Notice({required this.text});
  final String text;
  /// 组装提示条。
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: Theme.of(context)
          .extension<NoraThemeTokens>()!
          .colors
          .warning
          .withValues(alpha: 0.08),
      borderRadius: NoraThemeTokens.of(context).shape.rSm,
      border: Border.all(
        color: Theme.of(context)
            .extension<NoraThemeTokens>()!
            .colors
            .warning
            .withValues(alpha: 0.25),
      ),
    ),
    child: Row(
      children: [
        Icon(
          Icons.info_outline,
          size: 15,
          color: Theme.of(context).extension<NoraThemeTokens>()!.colors.warning,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context)
                  .extension<NoraThemeTokens>()!
                  .colors
                  .textSecondary,
            ),
          ),
        ),
      ],
    ),
  );
}

/// 通用表面容器：液态玻璃轻透卡片。
class _Surface extends StatelessWidget {
  /// 创建表面容器，[padding] 默认四周 14。
  const _Surface({
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  /// 组装液态玻璃表面容器。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return GlassCard(
      intensity: GlassIntensity.light,
      borderRadius: tokens.shape.rMd,
      padding: padding,
      child: child,
    );
  }
}

/// 按歌单标题哈希从固定调色板中挑选稳定的封面渐变，保证同名歌单配色一致。
List<Color> libraryPlaylistGradient(String title) {
  const values = [
    [Color(0xFF3B82F6), Color(0xFF22D3EE)],
    [Color(0xFF8B5CF6), Color(0xFFEC4899)],
    [Color(0xFFF59E0B), Color(0xFFF97316)],
    [Color(0xFF10B981), Color(0xFF06B6D4)],
  ];
  return values[title.runes.fold<int>(0, (sum, code) => sum + code) % 4];
}

/// 弹出新建歌单对话框：内置空值/重名即时校验、键盘完成提交与零延迟创建。
Future<void> showCreatePlaylistDialog(BuildContext context, WidgetRef ref) =>
    showDialog<void>(
      context: context,
      builder: (_) => const _CreatePlaylistDialog(),
    );

class _CreatePlaylistDialog extends ConsumerStatefulWidget {
  const _CreatePlaylistDialog();

  @override
  ConsumerState<_CreatePlaylistDialog> createState() =>
      _CreatePlaylistDialogState();
}

class _CreatePlaylistDialogState extends ConsumerState<_CreatePlaylistDialog> {
  static const _maxLength = 30;

  late final TextEditingController _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _trimmed => _controller.text.trim();

  bool _isDuplicate(String name) => ref
      .read(libraryProvider.notifier)
      .playlists
      .any((item) => item.title == name);

  void _onChanged(String value) {
    final trimmed = value.trim();
    final duplicate = trimmed.isNotEmpty && _isDuplicate(trimmed);
    setState(() {
      _errorText = duplicate ? '已存在同名歌单，请换一个名称' : null;
    });
  }

  void _submit() {
    final trimmed = _trimmed;
    if (trimmed.isEmpty) return;
    if (_isDuplicate(trimmed)) {
      setState(() => _errorText = '已存在同名歌单，请换一个名称');
      return;
    }
    if (ref.read(libraryProvider.notifier).createPlaylist(trimmed)) {
      Navigator.of(context).pop();
    } else {
      setState(() => _errorText = '创建失败，请检查歌单名称');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    final length = _controller.text.characters.length;
    final canSubmit = _trimmed.isNotEmpty && _errorText == null;
    final showCounter = length >= 20;
    final borderRadius = tokens.shape.rMd;

    return NoraGlassDialog(
      equalWidthActions: true,
      title: const Text('新建歌单'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: _maxLength,
            textInputAction: TextInputAction.done,
            onChanged: _onChanged,
            onSubmitted: (_) => _submit(),
            style: tokens.typo.body.copyWith(color: colors.textPrimary),
            decoration: InputDecoration(
              hintText: '输入歌单名称',
              hintStyle: tokens.typo.body.copyWith(
                fontWeight: FontWeight.w400,
                color: colors.textTertiary,
              ),
              counterText: '',
              filled: true,
              fillColor: colors.surfaceVariant.withValues(
                alpha: dark ? 0.62 : 0.86,
              ),
              contentPadding: EdgeInsets.symmetric(
                horizontal: tokens.space.md + 2,
                vertical: tokens.space.md,
              ),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清空',
                      onPressed: () {
                        _controller.clear();
                        _onChanged('');
                      },
                      icon: Icon(
                        Icons.cancel_rounded,
                        size: tokens.heights.iconSm + 2,
                        color: colors.textTertiary,
                      ),
                    ),
              border: OutlineInputBorder(
                borderRadius: borderRadius,
                borderSide: BorderSide(
                  color: _errorText != null ? colors.danger : colors.hairline,
                  width: 1,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: borderRadius,
                borderSide: BorderSide(
                  color: _errorText != null ? colors.danger : colors.hairline,
                  width: 1,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: borderRadius,
                borderSide: BorderSide(
                  color: _errorText != null ? colors.danger : colors.accent,
                  width: 1.4,
                ),
              ),
            ),
          ),
          if (_errorText != null || showCounter)
            Padding(
              padding: EdgeInsets.only(
                top: tokens.space.xs + 2,
                left: tokens.space.xs,
                right: tokens.space.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _errorText == null
                        ? const SizedBox.shrink()
                        : Text(
                            _errorText!,
                            style: tokens.typo.caption.copyWith(
                              color: colors.danger,
                            ),
                          ),
                  ),
                  if (showCounter)
                    Text(
                      '$length/$_maxLength',
                      style: tokens.typo.caption.copyWith(
                        color: length >= _maxLength
                            ? colors.danger
                            : colors.textTertiary,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: canSubmit ? _submit : null,
          child: const Text('创建'),
        ),
      ],
    );
  }
}

/// 下载任务行：展示歌曲封面、状态徽标、曲目信息与右侧操作按钮。
class _DownloadTaskCard extends ConsumerWidget {
  /// 创建下载任务行；[onAction]/[actionIcon]/[actionLabel] 组成右侧操作按钮。
  const _DownloadTaskCard({
    required this.track,
    required this.message,
    required this.status,
    this.progress,
    this.onTap,
    this.onAction,
    this.actionIcon,
    this.actionLabel,
  });

  final Track track;
  final String message;
  final DownloadTaskStatus status;
  final double? progress;
  final VoidCallback? onTap;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  final String? actionLabel;

  /// 任务状态对应的强调色：进行中用主色、失败用危险色、完成用成功色。
  Color _getStatusColor(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    switch (status) {
      case DownloadTaskStatus.queued:
      case DownloadTaskStatus.resolving:
      case DownloadTaskStatus.downloading:
        return tokens.colors.accent;
      case DownloadTaskStatus.failed:
        return tokens.colors.danger;
      case DownloadTaskStatus.cancelled:
        return tokens.colors.textSecondary;
      case DownloadTaskStatus.completed:
        return tokens.colors.success;
    }
  }

  /// 任务状态对应的图标。
  IconData _getStatusIcon() {
    switch (status) {
      case DownloadTaskStatus.queued:
      case DownloadTaskStatus.resolving:
      case DownloadTaskStatus.downloading:
        return Icons.downloading_rounded;
      case DownloadTaskStatus.failed:
        return Icons.error_outline_rounded;
      case DownloadTaskStatus.cancelled:
        return Icons.cancel_outlined;
      case DownloadTaskStatus.completed:
        return Icons.check_rounded;
    }
  }

  /// 组装任务行：封面+状态角标、曲目信息与操作按钮。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final statusColor = _getStatusColor(context);
    final statusIcon = _getStatusIcon();
    final cover = track.coverUrl == null
        ? null
        : catalogCover(ref, track.coverUrl!, track.key.sourceCode);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 44,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        borderRadius: tokens.shape.rSm,
                        border: Border.all(
                          color: tokens.colors.hairline,
                          width: 0.6,
                        ),
                      ),
                      child: CoverImage(
                        semanticLabel: '${track.title} 封面',
                        size: 44,
                        image: cover,
                        title: track.title,
                        gradientColors: libraryPlaylistGradient(track.title),
                        borderRadius: tokens.shape.rSm,
                      ),
                    ),
                    Positioned(
                      right: -3,
                      bottom: -3,
                      child: Container(
                        width: 17,
                        height: 17,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: tokens.colors.surface,
                            width: 1.5,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          statusIcon,
                          size: 10,
                          color: tokens.colors.textOnAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: tokens.colors.textPrimary,
                        height: 1.25,
                      ),
                    ),
                    if (message.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        message,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typo.caption.copyWith(
                          color: status == DownloadTaskStatus.failed
                              ? tokens.colors.danger
                              : tokens.colors.textSecondary,
                          height: 1.25,
                        ),
                      ),
                    ],
                    if (status == DownloadTaskStatus.downloading) ...[
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 3,
                        color: statusColor,
                        borderRadius: tokens.shape.rPill,
                        semanticsLabel: '下载进度',
                      ),
                    ],
                  ],
                ),
              ),
              if (onAction != null && actionIcon != null) ...[
                const SizedBox(width: 10),
                Tooltip(
                  message: actionLabel ?? '',
                  child: Material(
                    color: tokens.colors.surfaceSunken,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onAction,
                      child: SizedBox.square(
                        dimension: 34,
                        child: Icon(
                          actionIcon,
                          size: 18,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
