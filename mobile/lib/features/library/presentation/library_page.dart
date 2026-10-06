import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/track_selection.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/designsystem/animations/pressable_widget.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/features/library/application/collect_playlist.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/application/download_metadata.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/features/library/presentation/download_rules_panel.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/library/application/playlist_import.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/routing/route_pages.dart';

final class LibraryPlaylist {
  const LibraryPlaylist({
    required this.id,
    required this.title,
    this.tracks = const [],
    this.coverUrl,
    this.origins = const {PlaylistOrigin.local},
    this.platform,
  });
  final String id;
  final String title;
  final List<Track> tracks;
  final Uri? coverUrl;
  final Set<PlaylistOrigin> origins;
  final String? platform;

  String get originLabel => [
    if (platform != null) SourceChip.nameOf(platform!),
    if (origins.contains(PlaylistOrigin.collected)) '发现收藏',
    if (origins.contains(PlaylistOrigin.imported)) '平台导入',
    if (origins.contains(PlaylistOrigin.local)) '本地创建',
    if (origins.contains(PlaylistOrigin.legacyPlatform)) '收藏/导入（旧记录）',
  ].join(' · ');

  LibraryPlaylist copyWith({
    List<Track>? tracks,
    Set<PlaylistOrigin>? origins,
  }) => LibraryPlaylist(
    id: id,
    title: title,
    tracks: tracks ?? this.tracks,
    coverUrl: coverUrl,
    origins: origins ?? this.origins,
    platform: platform,
  );
}

enum DownloadTaskStatus {
  queued,
  resolving,
  downloading,
  completed,
  failed,
  cancelled,
}

final class DownloadTask {
  const DownloadTask({
    required this.id,
    required this.track,
    this.status = DownloadTaskStatus.queued,
    this.message = '等待下载',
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
  final String? path;
  final DownloadRules rules;
  final DateTime? createdAt;
  final AudioQuality? quality;
  final Track? resourceTrack;
  final String? resolvedQuality;
  final String metadataStatus;
  final String metadataMessage;

  DownloadTask copyWith({
    DownloadTaskStatus? status,
    String? message,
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

class LibraryNotifier extends Notifier<PageState<void>> {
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

  final _playlists = <LibraryPlaylist>[];
  final _downloads = <DownloadTask>[];
  final _downloadCalls = <String, ServiceCall>{};
  final _metadataCalls = <String, ServiceCall>{};
  final _collections = <String, CancellationSignal>{};
  final _collectionProgress = <String, int>{};
  final _collectionErrors = <String, String>{};
  final _savingCollections = <String>{};
  bool collecting(String id) => _collections.containsKey(id);
  bool savingCollection(String id) => _savingCollections.contains(id);
  int collectionProgress(String id) => _collectionProgress[id] ?? 0;
  String? collectionError(String id) => _collectionErrors[id];

  void cancelCollection(String id) {
    if (_savingCollections.contains(id)) return;
    _collections.remove(id)?.cancel();
    _collectionProgress.remove(id);
    state = PageContent<void>(null);
  }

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
        onProgress: (count) {
          if (!current()) return;
          _collectionProgress[id] = count;
          state = PageContent<void>(null);
        },
      );
      if (!current() || byId(id) != null) return;
      _savingCollections.add(id);
      _playlists.add(
        LibraryPlaylist(
          id: id,
          title: playlist.title,
          tracks: tracks,
          coverUrl: playlist.coverUrl,
          origins: const {PlaylistOrigin.collected},
          platform: source,
        ),
      );
      inserted = true;
      state = PageContent<void>(null);
      await _persistence.write(LibraryPersistence.id, _document().toJson());
    } catch (error) {
      if (!current()) return;
      if (inserted) {
        _playlists.removeWhere((item) => item.id == id);
        // Queue rollback after any timed-out write; preserve concurrent edits.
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

  /// Re-reads a platform-backed local playlist and replaces its track list.
  /// Local playlists deliberately have no sync target and are left untouched.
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
    final previous = playlist.tracks;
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
              onProgress: (count) {
                if (!current()) return;
                _collectionProgress[id] = count;
                state = PageContent<void>(null);
              },
            );
      if (!current()) return null;
      _savingCollections.add(id);
      _playlists[index] = playlist.copyWith(tracks: tracks);
      state = PageContent<void>(null);
      await _persistence.write(LibraryPersistence.id, _document().toJson());
      return tracks.length;
    } catch (error) {
      if (!current()) return null;
      _playlists[index] = playlist.copyWith(tracks: previous);
      _persist();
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

  late final LibraryPersistence _persistence = ref.read(
    libraryPersistenceProvider,
  );
  int downloadParallel = 2;
  List<LibraryPlaylist> get playlists => List.unmodifiable(_playlists);
  List<DownloadTask> get downloads => List.unmodifiable(_downloads);

  bool isDownloaded(Track track) => _downloads.any(
    (item) =>
        item.status == DownloadTaskStatus.completed &&
        item.path != null &&
        item.track.key == track.key,
  );

  void _restore() {
    final document = _persistence.load();
    _playlists
      ..clear()
      ..addAll(
        document.playlists.map(
          (item) => LibraryPlaylist(
            id: item.id,
            title: item.title,
            tracks: item.tracks,
            coverUrl: item.coverUrl,
            origins: item.origins,
            platform: item.platform,
          ),
        ),
      );
    final storedDownloads = document.downloads.where((item) {
      // Local files are already managed by the local music index. A local
      // source entry in the download queue is a stale task and must not be
      // shown as a downloadable item after restart.
      if (item.track.key.sourceCode == SourceCode.local) return false;
      // A file can be removed from Android's file manager while its download
      // record remains persisted. Do not resurrect that orphan in Downloads.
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
    if (storedDownloads.length != document.downloads.length) {
      _persist();
    }
  }

  void _persist() {
    _persistence.save(_document());
  }

  LibraryDocument _document() => LibraryDocument(
    playlists: [
      for (final item in _playlists)
        StoredPlaylist(
          id: item.id,
          title: item.title,
          tracks: item.tracks,
          coverUrl: item.coverUrl,
          origins: item.origins,
          platform: item.platform,
        ),
    ],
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

  final _importWrites = <String, Future<void>>{};

  Future<void> importPlaylist(ImportedPlaylist preview) {
    if (collecting(preview.localId)) {
      return Future.error(
        StateError('Playlist collection is still in progress'),
      );
    }
    return _importWrites.putIfAbsent(preview.localId, () async {
      try {
        if (!_playlists.any((item) => item.id == preview.localId)) {
          _playlists.add(
            LibraryPlaylist(
              id: preview.localId,
              title: preview.playlist.title,
              tracks: preview.tracks,
              coverUrl: preview.playlist.coverUrl,
              origins: const {PlaylistOrigin.imported},
              platform: preview.key.source.value,
            ),
          );
        } else {
          final index = _playlists.indexWhere(
            (item) => item.id == preview.localId,
          );
          final existing = _playlists[index];
          _playlists[index] = existing.copyWith(
            tracks: preview.key.source.value == 'qs' ? preview.tracks : null,
            origins: Set.unmodifiable({
              ...existing.origins.where(
                (origin) => origin != PlaylistOrigin.legacyPlatform,
              ),
              PlaylistOrigin.imported,
            }),
          );
        }
        // Playlists live on the notifier; each mutation needs a fresh state.
        state = PageContent<void>(null);
        await _persistence.write(LibraryPersistence.id, _document().toJson());
      } finally {
        _importWrites.remove(preview.localId);
      }
    });
  }

  bool createPlaylist(String title) {
    final value = title.trim();
    if (value.isEmpty || _playlists.any((item) => item.title == value)) {
      return false;
    }
    _playlists.add(
      LibraryPlaylist(
        id: 'local-${DateTime.now().microsecondsSinceEpoch}',
        title: value,
      ),
    );
    state = PageContent<void>(null);
    _persist();
    return true;
  }

  void removePlaylist(String id) {
    if (_importWrites.containsKey(id)) return;
    if (savingCollection(id)) return;
    cancelCollection(id);
    _collectionErrors.remove(id);
    _playlists.removeWhere((item) => item.id == id);
    state = PageContent<void>(null);
    _persist();
  }

  bool addTrack(String playlistId, Track track) {
    final index = _playlists.indexWhere((item) => item.id == playlistId);
    if (index < 0 ||
        _playlists[index].tracks.any((item) => item.key == track.key)) {
      return false;
    }
    final next = List<LibraryPlaylist>.of(_playlists);
    next[index] = _playlists[index].copyWith(
      tracks: [..._playlists[index].tracks, track],
    );
    _playlists
      ..clear()
      ..addAll(next);
    state = PageContent<void>(null);
    _persist();
    return true;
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
    final next = List<LibraryPlaylist>.of(_playlists);
    next[index] = _playlists[index].copyWith(tracks: remaining);
    _playlists
      ..clear()
      ..addAll(next);
    state = PageContent<void>(null);
    _persist();
    return removed;
  }

  List<LibraryPlaylist> playlistsForTrack(Track track) => _playlists
      .where((playlist) => playlist.tracks.any((item) => item.key == track.key))
      .toList(growable: false);

  bool createDownloadTask(Track track, {AudioQuality? quality}) {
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
  /// 无法下载的演示曲目应由调用方在传入前过滤。失败/已取消的既有任务会被重试。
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
      if (!seen.add(key)) {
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
                final progress = total > 0
                    ? '${(received * 100 / total).floor()}%'
                    : '${received ~/ 1024} KB';
                _updateDownload(
                  task.id,
                  task.copyWith(
                    status: DownloadTaskStatus.downloading,
                    message: '正在下载 $progress',
                  ),
                );
              },
            ),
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
        unawaited(_runMetadata(completed));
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

  Future<void> _runMetadata(DownloadTask task) async {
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
              ? '标签已写入'
              : '标签待处理：${outcome.pendingReason}',
        ),
      );
      // Metadata is written after the audio is published. If the local music
      // page scanned during that window, its tag/artwork provider may still
      // hold the pre-tag file. Refresh an already-loaded inventory so local
      // playback picks up the embedded high-resolution artwork immediately.
      ref.invalidate(localEmbeddedTagsProvider);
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

  String metadataFailureCode(Object error) => switch (error) {
    PlatformException(:final code) => code,
    ServiceFailure(:final code) => code,
    FileSystemException(:final osError) =>
      '文件操作失败${osError == null ? '' : '(${osError.errorCode})'}',
    _ => error.runtimeType.toString(),
  };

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

  /// Removes the download record associated with a local file.
  /// The file itself is deleted by [LocalMusicRepository].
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

  /// Removes any persisted download record belonging to a local song that was
  /// deleted. This also clears failed records that never received a path.
  int removeDownloadForTrack(SongKey key) {
    final before = _downloads.length;
    _downloads.removeWhere((item) => item.track.key == key);
    final removed = before - _downloads.length;
    if (removed == 0) return 0;
    state = PageContent<void>(null);
    _persist();
    return removed;
  }

  void setDownloadParallel(int value) {
    downloadParallel = value.clamp(1, 5);
    state = PageContent<void>(null);
    _pumpDownloads();
  }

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

  LibraryPlaylist? byId(String id) =>
      _playlists.where((item) => item.id == id).firstOrNull;

  String? _playlistRemoteId(String id) {
    const prefix = 'catalog-playlist:';
    if (!id.startsWith(prefix)) return null;
    final separator = id.indexOf(':', prefix.length);
    if (separator < 0 || separator == id.length - 1) return null;
    return id.substring(separator + 1);
  }
}

final libraryProvider = NotifierProvider<LibraryNotifier, PageState<void>>(
  LibraryNotifier.new,
);

/// Combines durable downloads and the verified playback cache into the list
/// used by the offline listening surface. The cache is intentionally read
/// through its public inventory API so the page never reaches the filesystem.
final offlineTracksProvider = FutureProvider.autoDispose<List<Track>>((
  ref,
) async {
  ref.watch(libraryProvider);
  final local = ref.watch(localMusicProvider);
  ref.watch(audioCacheUsageProvider);
  if (!local.scanned && !local.scanning) {
    await ref.read(localMusicProvider.notifier).ensureLoaded();
  }
  final downloads = {
    for (final task in ref.read(libraryProvider.notifier).downloads)
      if (task.status == DownloadTaskStatus.completed && task.path != null)
        task.path!: task.track,
  };
  final localTracks = [
    for (final file in ref.read(localMusicProvider).files)
      file.withDownloadMetadata(downloads[file.path]),
  ];
  final cached = await ref.read(audioFileCacheProvider).cachedTracks();
  final tracks = <String, Track>{
    for (final track in cached) track.key.toString(): track,
    for (final track in localTracks) track.key.toString(): track,
  };
  final result = tracks.values.toList()
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  return result;
});

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(libraryProvider);
    final localCount = ref.watch(localMusicProvider).files.length;
    final player = ref.watch(playerProvider);
    final favorites = player.favorites.length;
    final playlists = ref.watch(libraryProvider.notifier).playlists;
    final tokens = NoraTokens.of(context);

    return LibraryScaffold(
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
          AnimatedListItem(
            index: 4,
            child: _GlassEntry(
              icon: Icons.offline_bolt_rounded,
              colors: [tokens.colors.success, tokens.colors.accent],
              title: '离线随身听',
              subtitle: '只播放已下载和缓存的歌曲',
              watermark: Icons.offline_bolt_rounded,
              onTap: () => context.push('/library/offline'),
            ),
          ),
          const SizedBox(height: 24),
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
          if (playlists.isEmpty)
            const InlineEmpty(
              icon: Icons.queue_music_outlined,
              title: '还没有歌单',
              description: '暂无收藏、导入或本地创建的歌单。',
            )
          else
            PlaylistGroupCard(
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
                      onMore: () =>
                          _showPlaylistActions(context, ref, playlists[index]),
                    ),
                  ),
              ],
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
          ListTile(
            leading: Icon(Icons.delete_outline, color: tokens.colors.danger),
            title: Text('删除歌单', style: TextStyle(color: tokens.colors.danger)),
            onTap: () async {
              Navigator.of(context, rootNavigator: true).pop();
              final ok = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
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

class FavoritesPage extends ConsumerStatefulWidget {
  const FavoritesPage({super.key});

  @override
  ConsumerState<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends ConsumerState<FavoritesPage> {
  bool _selectMode = false;
  final Set<String> _selected = {};

  void _enterSelect(String key) => setState(() {
    _selectMode = true;
    _selected.add(key);
  });

  void _toggleSelect(String key) => setState(() {
    if (!_selected.remove(key)) _selected.add(key);
  });

  void _cancelSelect() => setState(() {
    _selectMode = false;
    _selected.clear();
  });

  void _toggleAll(List<Track> tracks) => setState(() {
    final keys = tracks.map((track) => track.key.toString()).toSet();
    if (_selected.length == keys.length) {
      _selected.clear();
    } else {
      _selected
        ..clear()
        ..addAll(keys);
    }
  });

  Future<void> _downloadSelected(List<Track> tracks) async {
    final chosen = tracks
        .where((track) => _selected.contains(track.key.toString()))
        .toList();
    final choice = await chooseDownloadQuality(context, chosen);
    if (!mounted || choice == null) return;
    final result = ref
        .read(libraryProvider.notifier)
        .createDownloadTasks(chosen, quality: choice.quality);
    _cancelSelect();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.created == 0 ? '所选歌曲已在下载任务中' : '已加入 ${result.created} 首下载任务',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    ref.watch(libraryProvider);
    final library = ref.read(libraryProvider.notifier);
    final tracks = [
      for (final id in player.favorites) ?player.favoriteCatalogTracks[id],
    ];
    return LibraryScaffold(
      title: '我的收藏',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
        children: [
          _SummaryCard(
            value: '${tracks.length}',
            label: '共收藏 ${tracks.length} 首',
          ),
          const SizedBox(height: 12),
          NoraPrimaryButton(
            label: '播放全部',
            icon: Icons.play_arrow,
            fullWidth: true,
            onPressed: tracks.isEmpty
                ? null
                : () => ref
                      .read(playerProvider.notifier)
                      .playCatalogQueue(tracks),
          ),
          const SizedBox(height: 14),
          if (_selectMode && tracks.isNotEmpty)
            TrackSelectionBar(
              selectedCount: _selected.length,
              allSelected: _selected.length == tracks.length,
              onToggleAll: () => _toggleAll(tracks),
              onDownload: () => unawaited(_downloadSelected(tracks)),
              onCancel: _cancelSelect,
            ),
          if (tracks.isEmpty)
            const InlineEmpty(
              icon: Icons.favorite_border,
              title: '还没有收藏歌曲',
              description: '在播放器或歌曲列表中点击心形按钮收藏歌曲。',
            )
          else
            for (final track in tracks)
              TrackRow(
                key: ValueKey('favorite-${track.key}'),
                title: track.title,
                artist: track.artists.map((artist) => artist.name).join(' / '),
                album: track.album?.title,
                source: track.sourceLabel,
                cover: catalogTrackCover(ref, track),
                isDownloaded: library.isDownloaded(track),
                selectMode: _selectMode,
                selected: _selected.contains(track.key.toString()),
                onLongPress: () => _enterSelect(track.key.toString()),
                onSelectToggle: () => _toggleSelect(track.key.toString()),
                onTap: () =>
                    ref.read(playerProvider.notifier).playCatalogTrack(track),
                onMore: () => showCatalogTrackActions(context, track),
              ),
        ],
      ),
    );
  }
}

class UserPlaylistsPage extends ConsumerWidget {
  const UserPlaylistsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(libraryProvider);
    final playlists = ref.watch(libraryProvider.notifier).playlists;
    return LibraryScaffold(
      title: '我的歌单',
      trailing: _IconBox(
        icon: Icons.add,
        tooltip: '新建歌单',
        onTap: () => showCreatePlaylistDialog(context, ref),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
        children: [
          if (playlists.isEmpty)
            const InlineEmpty(
              icon: Icons.queue_music_outlined,
              title: '还没有歌单',
              description: '暂无收藏、导入或本地创建的歌单。',
            )
          else
            for (final playlist in playlists)
              PlaylistRow(
                playlist: playlist,
                onTap: () => context.push(
                  '/library/playlists/${Uri.encodeComponent(playlist.id)}',
                ),
                onDelete: () => _delete(context, ref, playlist),
              ),
        ],
      ),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    LibraryPlaylist playlist,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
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

class PlaylistImportPage extends ConsumerStatefulWidget {
  const PlaylistImportPage({super.key});

  @override
  ConsumerState<PlaylistImportPage> createState() => _PlaylistImportPageState();
}

class _PlaylistImportPageState extends ConsumerState<PlaylistImportPage> {
  final _controller = TextEditingController();
  String _source = 'kw';
  bool _kugouCode = false;
  bool _checking = false;
  String? _message;
  CancellationSignal? _cancellation;
  ImportedPlaylist? _preview;
  bool _saving = false;
  bool _saved = false;
  int _count = 0;
  String? _stage;
  int _inputRevision = 0;

  void _reset() {
    _inputRevision++;
    _stage = null;
    _cancellation?.cancel();
    _cancellation = null;
    _checking = false;
    _preview = null;
    _saved = false;
    _message = null;
  }

  @override
  void dispose() {
    _cancellation?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final revision = ++_inputRevision;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain)
          .timeout(const Duration(seconds: 5));
      if (!mounted || _saving || revision != _inputRevision) return;
      final text = data?.text?.trim() ?? '';
      setState(() {
        if (text.isEmpty) {
          _message = '剪贴板为空，请先复制歌单链接。';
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

  Future<void> _check() async {
    if (_checking) return;
    if (_controller.text.trim().isEmpty) {
      setState(() => _message = '请先粘贴分享链接或输入歌单 ID。');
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

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return LibraryScaffold(
      title: '导入歌单',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
        children: [
          // 顶部说明
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.colors.accent.withValues(alpha: 0.08),
              borderRadius: tokens.shape.rMd,
              border: Border.all(
                color: tokens.colors.accent.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: tokens.colors.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '选择来源平台，并填写歌单链接或 ID',
                    style: TextStyle(
                      fontSize: 13,
                      color: tokens.colors.accent,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 平台选择网格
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

          // 输入区域标题
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: tokens.colors.accent.withValues(alpha: 0.12),
                  borderRadius: tokens.shape.rSm,
                ),
                child: Icon(Icons.link, size: 16, color: tokens.colors.accent),
              ),
              const SizedBox(width: 10),
              Text(
                '歌单链接 / ID',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 输入框
          Container(
            decoration: BoxDecoration(
              color: tokens.colors.surface,
              borderRadius: tokens.shape.rMd,
              border: Border.all(color: tokens.colors.hairline),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: _controller,
              enabled: !_saving,
              onChanged: (text) => setState(() {
                _reset();
                _source = detectPlaylistSource(text) ?? _source;
                if (detectPlaylistSource(text) != null) _kugouCode = false;
              }),
              maxLines: 2,
              style: TextStyle(fontSize: 14, color: tokens.colors.textPrimary),
              decoration: InputDecoration(
                hintText: '粘贴分享链接或输入歌单 ID',
                hintStyle: TextStyle(color: tokens.colors.textSecondary),
                filled: false,
                contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 8),
                  child: Icon(
                    Icons.link,
                    color: tokens.colors.textSecondary,
                    size: 20,
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 0,
                  minHeight: 0,
                ),
                suffixIcon: Container(
                  margin: const EdgeInsets.all(6),
                  child: FilledButton(
                    onPressed: _saving ? null : _paste,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                      backgroundColor: tokens.colors.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: tokens.shape.rSm,
                      ),
                    ),
                    child: const Text('粘贴', style: TextStyle(fontSize: 13)),
                  ),
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 14),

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
          // 格式说明
          _FormatPanel(source: _source),
          const SizedBox(height: 14),

          // 帮助链接
          Center(
            child: TextButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('如何获取歌单链接'),
                  content: const Text('在对应平台打开歌单，使用”分享 → 复制链接”。'),
                  actions: [
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('知道了'),
                    ),
                  ],
                ),
              ),
              icon: Icon(
                Icons.help_outline,
                size: 18,
                color: tokens.colors.accent,
              ),
              label: Text(
                '如何获取歌单链接？',
                style: TextStyle(fontSize: 13, color: tokens.colors.accent),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // 解析按钮
          NoraPrimaryButton(
            label: _checking ? (_stage ?? '已读取 $_count 首…') : '解析歌单',
            loading: _checking,
            fullWidth: true,
            onPressed: _checking || _saving ? null : _check,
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
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.colors.surface,
                borderRadius: tokens.shape.rMd,
                border: Border.all(color: tokens.colors.hairline),
              ),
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
            const SizedBox(height: 16),
            NoraPrimaryButton(
              label: _saved
                  ? '已保存到音乐库'
                  : _saving
                  ? '正在保存…'
                  : '确认导入',
              icon: _saved ? Icons.check_circle : null,
              loading: _saving,
              fullWidth: true,
              onPressed: _saving || _saved ? null : _save,
            ),
          ],

          // 错误消息
          if (_message != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.colors.danger.withValues(alpha: 0.08),
                borderRadius: tokens.shape.rMd,
                border: Border.all(
                  color: tokens.colors.danger.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 20,
                    color: tokens.colors.danger,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '导入未完成',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: tokens.colors.danger,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _message!,
                          style: TextStyle(
                            fontSize: 13,
                            color: tokens.colors.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 24),

          // 底部说明
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.colors.surfaceVariant,
              borderRadius: tokens.shape.rMd,
            ),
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
      ),
    );
  }
}

class PlaylistRefreshPage extends ConsumerWidget {
  const PlaylistRefreshPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    ref.watch(libraryProvider);
    final playlists = ref.watch(libraryProvider.notifier).playlists;
    return LibraryScaffold(
      title: '检查更新',
      trailing: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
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

class OfflinePage extends ConsumerStatefulWidget {
  const OfflinePage({super.key});

  @override
  ConsumerState<OfflinePage> createState() => _OfflinePageState();
}

class _OfflinePageState extends ConsumerState<OfflinePage> {
  String _query = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        unawaited(ref.read(localMusicProvider.notifier).ensureLoaded());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final offline = ref.watch(offlineTracksProvider);
    final tracks = offline.asData?.value ?? const <Track>[];
    final query = _query.toLowerCase();
    final filtered = tracks.where((track) {
      return track.title.toLowerCase().contains(query) ||
          track.artists.any(
            (artist) => artist.name.toLowerCase().contains(query),
          );
    }).toList();
    final playingKey = ref.watch(
      playerProvider.select((state) => state.catalogTrack?.key),
    );
    final loading = offline.isLoading;
    return LibraryScaffold(
      title: '离线随身听',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
        children: [
          GlassCard(
            intensity: GlassIntensity.light,
            child: Row(
              children: [
                Icon(Icons.offline_bolt_rounded, color: tokens.colors.success),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '离线模式只使用已下载和播放缓存，播放时不会请求网络。',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            onChanged: (value) => setState(() => _query = value.trim()),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: '搜索离线歌曲',
            ),
          ),
          const SizedBox(height: 14),
          NoraPrimaryButton(
            label: '播放全部',
            icon: Icons.play_arrow,
            fullWidth: true,
            onPressed: filtered.isEmpty
                ? null
                : () => ref
                      .read(playerProvider.notifier)
                      .playCatalogQueue(filtered, offlineOnly: true),
          ),
          if (offline.hasError) ...[
            const SizedBox(height: 12),
            const _Notice(text: '离线曲目读取失败，请稍后重试。'),
          ],
          const SizedBox(height: 16),
          if (loading && tracks.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (filtered.isEmpty)
            InlineEmpty(
              icon: Icons.offline_bolt_outlined,
              title: _query.isEmpty ? '暂无离线歌曲' : '没有匹配的歌曲',
              description: _query.isEmpty ? '先下载歌曲，或播放歌曲让它进入缓存。' : '试试其他关键词。',
            )
          else ...[
            for (var index = 0; index < filtered.length; index++)
              TrackRow(
                key: ValueKey('offline-${filtered[index].key}'),
                title: filtered[index].title,
                artist: filtered[index].artists
                    .map((artist) => artist.name)
                    .join(' / '),
                source: filtered[index].key.sourceCode == SourceCode.local
                    ? '下载'
                    : '缓存',
                rank: index + 1,
                isDownloaded: true,
                isPlaying: playingKey == filtered[index].key,
                onTap: () => ref
                    .read(playerProvider.notifier)
                    .playCatalogTrack(filtered[index], offlineOnly: true),
              ),
          ],
        ],
      ),
    );
  }
}

class LocalMusicPage extends ConsumerStatefulWidget {
  const LocalMusicPage({super.key});

  @override
  ConsumerState<LocalMusicPage> createState() => _LocalMusicPageState();
}

class _LocalMusicPageState extends ConsumerState<LocalMusicPage> {
  String _query = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        unawaited(ref.read(localMusicProvider.notifier).ensureLoaded());
      }
    });
  }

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
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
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
                const SizedBox(height: 30),
                const Center(child: CircularProgressIndicator()),
              ],
              if (local.scanned && files.isEmpty) ...[
                const SizedBox(height: 20),
                InlineEmpty(
                  icon: Icons.library_music_outlined,
                  title: _query.isEmpty ? '没有本地歌曲' : '没有匹配的歌曲',
                  description: _query.isEmpty ? '下载目录中暂无可读取的歌曲。' : '试试其他关键词。',
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _LocalTrackRow extends ConsumerWidget {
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tags =
        ref.watch(localAudioTagsProvider(file)).asData?.value ?? file.tags;
    final embeddedArtwork = tags?.artwork;
    return TrackRow(
      title: track.title,
      artist:
          track.artists.length == 1 && track.artists.first == ArtistRef.unknown
          ? '未知艺人'
          : track.artists.map((artist) => artist.name).join(' / '),
      source: '下载',
      rank: rank,
      isDownloaded: true,
      cover:
          embeddedArtwork != null &&
              hasCoverMinimumDimension(
                embeddedArtwork,
                minimum: minimumEmbeddedCoverDimension,
              )
          ? MemoryImage(embeddedArtwork)
          : null,
      isPlaying: isPlaying,
      onTap: onTap == null ? null : () => onTap!(track),
      onMore: onMore,
    );
  }
}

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
              builder: (dialogContext) => AlertDialog(
                title: const Text('删除本地歌曲？'),
                content: Text('将删除「${track.title}」的本地文件，之后需要重新下载才能播放。'),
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

class RecentPage extends ConsumerStatefulWidget {
  const RecentPage({super.key});

  @override
  ConsumerState<RecentPage> createState() => _RecentPageState();
}

class _RecentPageState extends ConsumerState<RecentPage> {
  bool _frequent = false;
  Timer? _dayRefresh;
  bool _selectMode = false;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _dayRefresh = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _dayRefresh?.cancel();
    super.dispose();
  }

  void _enterSelect(String key) => setState(() {
    _selectMode = true;
    _selected.add(key);
  });

  void _toggleSelect(String key) => setState(() {
    if (!_selected.remove(key)) _selected.add(key);
  });

  void _cancelSelect() => setState(() {
    _selectMode = false;
    _selected.clear();
  });

  void _toggleAll(List<Track> tracks) => setState(() {
    final keys = tracks.map((track) => track.key.toString()).toSet();
    if (_selected.length == keys.length) {
      _selected.clear();
    } else {
      _selected
        ..clear()
        ..addAll(keys);
    }
  });

  Future<void> _downloadSelected(List<Track> tracks) async {
    final chosen = tracks
        .where((track) => _selected.contains(track.key.toString()))
        .toList();
    final choice = await chooseDownloadQuality(context, chosen);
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

  @override
  Widget build(BuildContext context) {
    final recent = ref.watch(playerProvider).recentTracks;
    ref.watch(libraryProvider);
    final now = DateTime.now();
    final summary = ListeningSummary(ref.watch(listeningHistoryProvider), now);
    final tracks = _frequent ? summary.frequent : recent;
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return LibraryScaffold(
      title: '最近播放',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Metric(
                listeningDuration(summary.todayMilliseconds),
                '今日听歌',
                tokens.colors.textPrimary,
              ),
              const SizedBox(width: 10),
              _Metric(
                listeningDuration(summary.weekMilliseconds),
                '本周听歌',
                tokens.colors.textPrimary,
              ),
              const SizedBox(width: 10),
              _Metric(
                summary.topArtist ?? '暂无',
                '最常听歌手',
                tokens.colors.textPrimary,
              ),
            ],
          ),
          const SizedBox(height: 24),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('最近播放')),
              ButtonSegment(value: true, label: Text('最常播放')),
            ],
            selected: {_frequent},
            showSelectedIcon: false,
            onSelectionChanged: (value) =>
                setState(() => _frequent = value.single),
          ),
          const SizedBox(height: 16),
          NoraPrimaryButton(
            label: '播放全部',
            icon: Icons.play_arrow,
            fullWidth: true,
            onPressed: tracks.isEmpty
                ? null
                : () => ref
                      .read(playerProvider.notifier)
                      .playCatalogQueue(tracks),
          ),
          const SizedBox(height: 14),
          if (_selectMode && tracks.isNotEmpty)
            TrackSelectionBar(
              selectedCount: _selected.length,
              allSelected: _selected.length == tracks.length,
              onToggleAll: () => _toggleAll(tracks),
              onDownload: () => unawaited(_downloadSelected(tracks)),
              onCancel: _cancelSelect,
            ),
          if (tracks.isEmpty)
            const InlineEmpty(
              icon: Icons.history,
              title: '还没有播放历史',
              description: '还没有播放记录。',
            ),
          for (var index = 0; index < tracks.length; index++)
            TrackRow(
              key: ValueKey('recent-${tracks[index].key}'),
              title: tracks[index].title,
              artist: tracks[index].artists
                  .map((artist) => artist.name)
                  .join(' / '),
              source: tracks[index].key.sourceCode.value,
              cover: catalogTrackCover(ref, tracks[index]),
              rank: index + 1,
              isDownloaded: ref
                  .read(libraryProvider.notifier)
                  .isDownloaded(tracks[index]),
              duration: _frequent
                  ? '${summary.playCounts[tracks[index].key.toString()]} 次'
                  : null,
              selectMode: _selectMode,
              selected: _selected.contains(tracks[index].key.toString()),
              onLongPress: () => _enterSelect(tracks[index].key.toString()),
              onSelectToggle: () => _toggleSelect(tracks[index].key.toString()),
              onTap: () => ref
                  .read(playerProvider.notifier)
                  .playCatalogTrack(tracks[index]),
              onMore: () => showCatalogTrackActions(context, tracks[index]),
            ),
        ],
      ),
    );
  }
}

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

class DownloadsPage extends ConsumerWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(libraryProvider);
    final tasks = ref.read(libraryProvider.notifier).downloads;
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
    final completed = _recentDownloads(
      tasks.where((task) => task.status == DownloadTaskStatus.completed),
    );

    return LibraryScaffold(
      title: '下载管理',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
        children: [
          _DownloadOverviewHeader(
            total: tasks.length,
            onManage: () => context.push('/library/downloads/manage'),
          ),
          const SizedBox(height: 16),
          _DownloadPreviewSection(
            title: '下载中',
            count: running.length,
            icon: Icons.downloading,
            color: Theme.of(context).colorScheme.primary,
            tasks: running,
            emptyText: '暂无进行中的任务',
            actionLabel: '管理下载中任务',
            onTaskAction: (task) =>
                ref.read(libraryProvider.notifier).cancelDownload(task.id),
            actionIcon: Icons.close,
            onMore: () => context.push('/library/downloads/manage'),
          ),
          const SizedBox(height: 16),
          _DownloadPreviewSection(
            title: '失败',
            count: failed.length,
            icon: Icons.error_outline,
            color: Theme.of(context).colorScheme.error,
            tasks: failed,
            emptyText: '暂无失败任务',
            actionLabel: '管理失败任务',
            onTaskAction: (task) =>
                ref.read(libraryProvider.notifier).retryDownload(task.id),
            actionIcon: Icons.refresh,
            onMore: () => context.push('/library/downloads/manage'),
          ),
          const SizedBox(height: 16),
          _DownloadPreviewSection(
            title: '已完成',
            count: completed.length,
            icon: Icons.download_done,
            color: Theme.of(context).colorScheme.tertiary,
            tasks: completed,
            emptyText: '暂无已完成下载',
            actionLabel: '管理已完成任务',
            onTaskAction: (task) => task.metadataStatus == 'pending'
                ? ref.read(libraryProvider.notifier).retryMetadata(task.id)
                : null,
            actionIcon: Icons.refresh,
            onMore: () => context.push('/library/downloads/manage'),
          ),
          const SizedBox(height: 16),
          const _Notice(text: '首屏仅展示最近任务，点击“管理下载”查看完整列表。'),
        ],
      ),
    );
  }
}

class DownloadsManagePage extends ConsumerWidget {
  const DownloadsManagePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final tasks = controller.downloads;
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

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

    return LibraryScaffold(
      title: '全部下载任务',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
        children: [
          const DownloadRulesPanel(),
          const SizedBox(height: 6),

          // 工具栏卡片
          _DownloadToolbar(
            parallel: controller.downloadParallel,
            onParallelChanged: controller.setDownloadParallel,
          ),
          const SizedBox(height: 20),

          // 下载中
          _buildSectionHeader(
            context,
            '下载中',
            running.length,
            Icons.downloading,
            tokens.colors.accent,
          ),
          const SizedBox(height: 8),
          if (running.isEmpty)
            _buildEmptyState(context, Icons.download_outlined, '暂无进行中的任务')
          else
            ...running.map(
              (task) => _DownloadTaskCard(
                track: task.track,
                message: task.message,
                status: task.status,
                onAction: () => controller.cancelDownload(task.id),
                actionIcon: Icons.close,
                actionLabel: '取消',
              ),
            ),

          const SizedBox(height: 20),

          // 失败
          _buildSectionHeader(
            context,
            '失败',
            failed.length,
            Icons.error_outline,
            tokens.colors.danger,
          ),
          const SizedBox(height: 8),
          if (failed.isEmpty)
            _buildEmptyState(context, Icons.check_circle_outline, '暂无失败任务')
          else
            ...failed.map(
              (task) => _DownloadTaskCard(
                track: task.track,
                message: task.message,
                status: task.status,
                onAction: () => controller.retryDownload(task.id),
                actionIcon: Icons.refresh,
                actionLabel: '重试',
              ),
            ),

          if (cancelled.isNotEmpty) ...[
            const SizedBox(height: 20),
            _buildSectionHeader(
              context,
              '已取消',
              cancelled.length,
              Icons.cancel_outlined,
              tokens.colors.textSecondary,
            ),
            const SizedBox(height: 8),
            ...cancelled.map(
              (task) => _DownloadTaskCard(
                track: task.track,
                message: task.message,
                status: task.status,
                onAction: () => controller.retryDownload(task.id),
                actionIcon: Icons.refresh,
                actionLabel: '重试',
              ),
            ),
          ],

          const SizedBox(height: 20),

          // 已完成
          _buildSectionHeader(
            context,
            '已完成',
            completed.length,
            Icons.download_done,
            tokens.colors.success,
          ),
          const SizedBox(height: 8),
          if (completed.isEmpty)
            _buildEmptyState(context, Icons.download_done, '暂无已完成下载')
          else
            ...completed.map(
              (task) => _DownloadTaskCard(
                track: task.track,
                message:
                    task.metadataStatus == 'idle' ||
                        task.metadataMessage.isEmpty
                    ? task.message
                    : '${task.message} · ${task.metadataMessage}',
                status: task.status,
                onAction: task.metadataStatus == 'pending'
                    ? () => controller.retryMetadata(task.id)
                    : null,
                actionIcon: Icons.refresh,
                actionLabel: '重试标签',
              ),
            ),

          const SizedBox(height: 24),

          // 底部提示
          if (tasks.isEmpty)
            _buildEmptyState(
              context,
              Icons.cloud_download_outlined,
              '暂无用户下载任务',
            ),

          const _Notice(text: '播放缓存不会出现在下载列表。只有用户明确点击下载才会创建任务。'),

          // 播放缓存说明
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tokens.colors.surfaceVariant,
              borderRadius: tokens.shape.rMd,
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: tokens.colors.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.cached_outlined,
                    size: 22,
                    color: tokens.colors.textSecondary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '播放缓存',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '与用户下载资产分开管理。',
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
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context,
    String title,
    int count,
    IconData icon,
    Color color,
  ) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Row(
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
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: tokens.colors.surfaceVariant,
            borderRadius: tokens.shape.rPill,
          ),
          child: Text(
            '$count',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: tokens.colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context, IconData icon, String text) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(
            icon,
            size: 40,
            color: tokens.colors.textSecondary.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 12),
          Text(
            text,
            style: TextStyle(fontSize: 13, color: tokens.colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class LibraryPlaylistDetailPage extends ConsumerStatefulWidget {
  const LibraryPlaylistDetailPage({super.key, required this.playlistId});
  final String playlistId;

  @override
  ConsumerState<LibraryPlaylistDetailPage> createState() =>
      _LibraryPlaylistDetailPageState();
}

class _LibraryPlaylistDetailPageState
    extends ConsumerState<LibraryPlaylistDetailPage> {
  bool _selectMode = false;
  bool _urlPrefetchScheduled = false;
  final Set<String> _selected = {};

  void _enterSelect(String key) => setState(() {
    _selectMode = true;
    _selected.add(key);
  });

  void _toggleSelect(String key) => setState(() {
    if (!_selected.remove(key)) _selected.add(key);
  });

  void _cancelSelect() => setState(() {
    _selectMode = false;
    _selected.clear();
  });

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

  Future<void> _downloadSelected(List<Track> tracks) async {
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
    final choice = await chooseDownloadQuality(context, chosen);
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

  Future<void> _removeSelected(LibraryPlaylist playlist) async {
    final count = _selected.length;
    if (count == 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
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

  @override
  Widget build(BuildContext context) {
    ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final playlist = controller.byId(widget.playlistId);
    final tracks = playlist?.tracks ?? const <Track>[];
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
      trailing: playlist == null
          ? null
          : IconButton(
              tooltip: '更多操作',
              onPressed: () => _showMore(playlist),
              icon: const Icon(Icons.more_vert),
            ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
        children: [
          if (playlist == null)
            const InlineEmpty(
              icon: Icons.error_outline,
              title: '歌单不存在',
              description: '这个本地歌单可能已被删除。',
            )
          else ...[
            Row(
              children: [
                CoverImage(
                  semanticLabel: '${playlist.title} 封面',
                  size: 92,
                  image: playlist.coverUrl == null
                      ? null
                      : catalogCover(
                          ref,
                          playlist.coverUrl!,
                          playlist.platform == null
                              ? null
                              : SourceCode(playlist.platform!),
                        ),
                  title: playlist.title,
                  gradientColors: libraryPlaylistGradient(playlist.title),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    '${playlist.title}\n${playlist.tracks.length} 首 · ${playlist.originLabel}',
                    style: const TextStyle(fontSize: 14, height: 1.6),
                  ),
                ),
              ],
            ),
            if (playlist.tracks.any(isUnavailableImport))
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('未匹配歌曲保留原始信息，暂不可播放。'),
              ),
            if (controller.collectionError(playlist.id) case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _Notice(text: error),
              ),
            const SizedBox(height: 18),
            NoraPrimaryButton(
              label: '播放全部',
              icon: Icons.play_arrow,
              fullWidth: true,
              onPressed: tracks.isEmpty
                  ? null
                  : () => ref
                        .read(playerProvider.notifier)
                        .playCatalogQueue(
                          tracks.where((t) => !isUnavailableImport(t)).toList(),
                        ),
            ),
            const SizedBox(height: 14),
            // 多选操作栏：长按歌曲后出现在「播放全部」下方
            if (_selectMode && tracks.isNotEmpty)
              TrackSelectionBar(
                selectedCount: _selected.length,
                allSelected: _selected.length == tracks.length,
                onToggleAll: () => _toggleAll(tracks),
                onDownload: () => unawaited(_downloadSelected(tracks)),
                onDelete: () => _removeSelected(playlist),
                onCancel: _cancelSelect,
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
                      selectMode: _selectMode,
                      selected: _selected.contains(track.key.toString()),
                      onLongPress: () => _enterSelect(track.key.toString()),
                      onSelectToggle: () => _toggleSelect(track.key.toString()),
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
    );
  }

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

  void _showMore(LibraryPlaylist playlist) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final canSync =
        playlist.platform != null ||
        legacyPlaylistPlatform(playlist.id) != null;
    final syncing = ref.read(libraryProvider.notifier).collecting(playlist.id);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.colors.surface,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canSync)
              ListTile(
                leading: Icon(Icons.sync_rounded, color: tokens.colors.accent),
                title: const Text('手动同步'),
                subtitle: syncing ? const Text('正在同步歌单…') : null,
                enabled: !syncing,
                onTap: syncing
                    ? null
                    : () {
                        Navigator.pop(sheetContext);
                        unawaited(_syncPlaylist(playlist));
                      },
              ),
            if (playlist.tracks.isNotEmpty)
              ListTile(
                leading: Icon(
                  Icons.checklist,
                  color: tokens.colors.textPrimary,
                ),
                title: Text(
                  '批量选择',
                  style: TextStyle(color: tokens.colors.textPrimary),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _enterSelect(playlist.tracks.first.key.toString());
                },
              ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: tokens.colors.danger),
              title: Text(
                '删除歌单',
                style: TextStyle(color: tokens.colors.danger),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _confirmDelete(playlist);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(LibraryPlaylist playlist) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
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

class LibraryScaffold extends StatelessWidget {
  const LibraryScaffold({
    super.key,
    required this.child,
    this.title,
    this.trailing,
  });
  final Widget child;
  final String? title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Scaffold(
      body: NoraPageBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                  child: Row(
                    children: [
                      _IconBox(
                        icon: Icons.arrow_back,
                        tooltip: '返回',
                        onTap: () => routeBack(context, '/library'),
                      ),
                      Expanded(
                        child: Text(
                          title!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: tokens.colors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      trailing ?? const SizedBox(width: 38),
                    ],
                  ),
                ),
              Expanded(child: child),
              Consumer(
                builder: (context, ref, _) {
                  final persistence = ref.read(libraryPersistenceProvider);
                  return ValueListenableBuilder<String?>(
                    valueListenable: persistence.error,
                    builder: (context, error, _) => error == null
                        ? const SizedBox.shrink()
                        : ListTile(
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
                  );
                },
              ),
            ],
          ),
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

// 入口卡片 - 大卡片(我的收藏)
class _GlassEntry extends StatefulWidget {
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

class _GlassEntryState extends State<_GlassEntry>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.98,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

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

// 玻璃形态功能瓦片 - 小卡片(图标在左、文字在右)
class _GlassTile extends StatefulWidget {
  const _GlassTile(
    this.title,
    this.subtitle,
    this.icon,
    this.colors,
    this.onTap,
  );

  final String title;
  final String subtitle;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  State<_GlassTile> createState() => _GlassTileState();
}

class _GlassTileState extends State<_GlassTile>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.96,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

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
                        Text(
                          widget.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.colors.textSecondary,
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
  const PlaylistGroupCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: tokens.shape.rLg,
        border: Border.all(color: tokens.colors.hairline),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            for (var index = 0; index < children.length; index++) ...[
              if (index > 0)
                Divider(
                  height: 1,
                  indent: 14,
                  endIndent: 14,
                  color: tokens.colors.hairline,
                ),
              children[index],
            ],
          ],
        ),
      ),
    );
  }
}

class PlaylistRow extends ConsumerStatefulWidget {
  const PlaylistRow({
    super.key,
    required this.playlist,
    required this.onTap,
    this.onDelete,
    this.onMore,
    this.grouped = false,
  });
  final LibraryPlaylist playlist;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  /// 右侧「⋮」菜单;为 null 时回退到 chevron/删除按钮。
  final VoidCallback? onMore;

  /// 分组模式下不再自绘卡片底与圆角,由 [PlaylistGroupCard] 提供。
  final bool grouped;

  @override
  ConsumerState<PlaylistRow> createState() => PlaylistRowState();
}

class PlaylistRowState extends ConsumerState<PlaylistRow> {
  bool _pressed = false;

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
        scale: _pressed ? 0.98 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: Padding(
          padding: widget.grouped
              ? const EdgeInsets.fromLTRB(12, 9, 8, 9)
              : const EdgeInsets.all(10),
          child: Row(
            children: [
              CoverImage(
                semanticLabel: '${playlist.title} 封面',
                size: 52,
                image: playlist.coverUrl == null
                    ? null
                    : catalogCover(
                        ref,
                        playlist.coverUrl!,
                        playlist.platform == null
                            ? null
                            : SourceCode(playlist.platform!),
                      ),
                title: playlist.title,
                gradientColors: libraryPlaylistGradient(playlist.title),
                borderRadius: BorderRadius.circular(10),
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
                        fontSize: 14.5,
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
                    Icons.more_vert,
                    size: 20,
                    color: tokens.colors.textSecondary,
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
            ],
          ),
        ),
      ),
    );

    if (widget.grouped) {
      return SizedBox(width: double.infinity, child: row);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: tokens.colors.surface,
          borderRadius: tokens.shape.rMd,
          border: Border.all(color: tokens.colors.hairline),
        ),
        child: row,
      ),
    );
  }
}

/// 歌单来源小标签(平台名 / 发现收藏 / 本地等)。
class _OriginChip extends StatelessWidget {
  const _OriginChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: tokens.colors.surfaceVariant,
          borderRadius: tokens.shape.rPill,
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

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return _Surface(
      child: Row(
        children: [
          ShaderMask(
            shaderCallback: (rect) => LinearGradient(
              colors: [tokens.colors.accent, tokens.colors.accentSubtle],
            ).createShader(rect),
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(fontSize: 11, color: tokens.colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _ScanPanel extends StatelessWidget {
  const _ScanPanel({
    required this.local,
    required this.onScan,
    required this.onCancel,
  });
  final LocalMusicState local;
  final VoidCallback onScan;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => _Surface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Text('应用音乐目录'),
            const Spacer(),
            Text('${local.files.length} 首'),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '自动读取应用下载目录，不需要选择目录。播放缓存不会出现在本地音乐中。',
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

class _DownloadOverviewHeader extends StatelessWidget {
  const _DownloadOverviewHeader({required this.total, required this.onManage});

  final int total;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return GlassCard(
      intensity: GlassIntensity.light,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: tokens.colors.accent.withValues(alpha: 0.14),
              borderRadius: tokens.shape.rSm,
            ),
            child: Icon(Icons.download_rounded, color: tokens.colors.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '下载任务',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$total 个任务 · 最近任务优先',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          FilledButton.tonalIcon(
            onPressed: onManage,
            icon: const Icon(Icons.tune, size: 18),
            label: const Text('管理'),
          ),
        ],
      ),
    );
  }
}

class _DownloadPreviewSection extends StatelessWidget {
  const _DownloadPreviewSection({
    required this.title,
    required this.count,
    required this.icon,
    required this.color,
    required this.tasks,
    required this.emptyText,
    required this.actionLabel,
    required this.onTaskAction,
    required this.actionIcon,
    required this.onMore,
  });

  final String title;
  final int count;
  final IconData icon;
  final Color color;
  final List<DownloadTask> tasks;
  final String emptyText;
  final String actionLabel;
  final ValueChanged<DownloadTask>? onTaskAction;
  final IconData actionIcon;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final preview = tasks.take(2);
    return GlassCard(
      intensity: GlassIntensity.light,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: tokens.shape.rSm,
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(width: 9),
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
              TextButton(onPressed: onMore, child: const Text('查看更多')),
            ],
          ),
          if (tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Center(
                child: Text(
                  emptyText,
                  style: TextStyle(
                    fontSize: 13,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ),
            )
          else
            ...preview.map(
              (task) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _DownloadTaskCard(
                  track: task.track,
                  message:
                      task.status == DownloadTaskStatus.completed &&
                          task.metadataStatus != 'idle' &&
                          task.metadataMessage.isNotEmpty
                      ? '${task.message} · ${task.metadataMessage}'
                      : task.message,
                  status: task.status,
                  onAction: onTaskAction == null
                      ? null
                      : () => onTaskAction!(task),
                  actionIcon: actionIcon,
                  actionLabel: actionLabel,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DownloadToolbar extends StatelessWidget {
  const _DownloadToolbar({
    required this.parallel,
    required this.onParallelChanged,
  });
  final int parallel;
  final ValueChanged<int> onParallelChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: tokens.shape.rMd,
        border: Border.all(color: tokens.colors.hairline),
      ),
      child: Column(
        children: [
          // 第一行：并行任务
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: tokens.colors.accent.withValues(alpha: 0.1),
                  borderRadius: tokens.shape.rSm,
                ),
                child: Icon(
                  Icons.settings_outlined,
                  size: 18,
                  color: tokens.colors.accent,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '并行任务',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: tokens.colors.textPrimary,
                ),
              ),
              const Spacer(),
              _Stepper(value: parallel, onChanged: onParallelChanged),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: tokens.colors.hairline),
          const SizedBox(height: 12),

          // 第二行：音质和清空
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.colors.success.withValues(alpha: 0.08),
                    borderRadius: tokens.shape.rSm,
                    border: Border.all(
                      color: tokens.colors.success.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.high_quality,
                        size: 16,
                        color: tokens.colors.success,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '音质：每首最高可用',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.success,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              NoraSecondaryButton(
                label: '清空',
                icon: Icons.delete_outline,
                onPressed: null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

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

class _StepperButton extends StatelessWidget {
  const _StepperButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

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

class _SourceGrid extends StatelessWidget {
  const _SourceGrid({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  static const _sources = [
    ('kw', '酷我'),
    ('kg', '酷狗'),
    ('tx', 'QQ音乐'),
    ('wy', '网易云'),
    ('mg', '咪咕'),
    ('qs', '汽水'),
  ];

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

class _SourceChip extends StatelessWidget {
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

  static const _brands = {
    'kw': (Color(0xFFFFD100), 'K', Color(0xFFE60012)),
    'kg': (Color(0xFF2E6BE6), 'K', Colors.white),
    'tx': (Color(0xFF31C27C), 'Q', Colors.white),
    'wy': (Color(0xFFEC4141), '云', Colors.white),
    'mg': (Color(0xFFE60026), '咪', Colors.white),
    'qs': (Color(0xFF121216), '汽', Colors.white),
  };

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final brand = _brands[source]!;
    return Stack(
      children: [
        Material(
          color: selected
              ? tokens.colors.surfaceVariant
              : tokens.colors.surface,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected
                      ? tokens.colors.accent
                      : tokens.colors.hairline,
                  width: selected ? 1.5 : 1,
                ),
              ),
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
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (selected)
          Positioned(
            top: 4,
            right: 4,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: tokens.colors.accent,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, size: 11, color: Colors.white),
            ),
          ),
      ],
    );
  }
}

class _FormatPanel extends StatelessWidget {
  const _FormatPanel({required this.source});
  final String source;

  @override
  Widget build(BuildContext context) {
    const names = {
      'kw': '酷我',
      'kg': '酷狗',
      'tx': 'QQ音乐',
      'wy': '网易云',
      'mg': '咪咕',
      'qs': '汽水',
    };
    final examples = switch (source) {
      'kw' => const ['数字 ID：123456789', '链接：公开歌单链接或含链接的分享文案'],
      'kg' => const ['歌单 ID、gcid 或公开歌单分享链接', '数字分享码：打开上方分享码开关后输入'],
      'qs' => const ['支持汽水官方歌单分享链接与短链'],
      _ => const ['歌单 ID：123456789', '分享链接：对应平台的公开歌单分享链接'],
    };
    return _Surface(
      color: Theme.of(context)
          .extension<NoraThemeTokens>()!
          .colors
          .surfaceVariant,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${names[source]} 支持的输入格式',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final example in examples) Text(example),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.value, this.label, this.color);
  final String value;
  final String label;
  final Color color;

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

class InlineEmpty extends StatelessWidget {
  const InlineEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title;
  final String description;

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

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.title, required this.description});
  final String title;
  final String description;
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

class _Notice extends StatelessWidget {
  const _Notice({required this.text});
  final String text;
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

class _Surface extends StatelessWidget {
  const _Surface({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? tokens.colors.surface,
        borderRadius: tokens.shape.rMd,
        border: Border.all(color: tokens.colors.hairline),
      ),
      child: child,
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: tokens.shape.rSm,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: tokens.colors.surface,
            borderRadius: tokens.shape.rSm,
            border: Border.all(color: tokens.colors.hairline),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 18, color: tokens.colors.textPrimary),
        ),
      ),
    );
  }
}

List<Color> libraryPlaylistGradient(String title) {
  const values = [
    [Color(0xFF3B82F6), Color(0xFF22D3EE)],
    [Color(0xFF8B5CF6), Color(0xFFEC4899)],
    [Color(0xFFF59E0B), Color(0xFFF97316)],
    [Color(0xFF10B981), Color(0xFF06B6D4)],
  ];
  return values[title.runes.fold<int>(0, (sum, code) => sum + code) % 4];
}

Future<void> showCreatePlaylistDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('新建歌单'),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 30,
        decoration: const InputDecoration(labelText: '歌单名称'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text),
          child: const Text('创建'),
        ),
      ],
    ),
  );
  await Future<void>.delayed(const Duration(milliseconds: 250));
  controller.dispose();
  if (result == null || !context.mounted) return;
  if (!ref.read(libraryProvider.notifier).createPlaylist(result)) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('歌单名称不能为空或已存在')));
  }
}

class _DownloadTaskCard extends StatelessWidget {
  const _DownloadTaskCard({
    required this.track,
    required this.message,
    required this.status,
    this.onAction,
    this.actionIcon,
    this.actionLabel,
  });

  final Track track;
  final String message;
  final DownloadTaskStatus status;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  final String? actionLabel;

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

  IconData _getStatusIcon() {
    switch (status) {
      case DownloadTaskStatus.queued:
      case DownloadTaskStatus.resolving:
      case DownloadTaskStatus.downloading:
        return Icons.downloading;
      case DownloadTaskStatus.failed:
        return Icons.error_outline;
      case DownloadTaskStatus.cancelled:
        return Icons.cancel_outlined;
      case DownloadTaskStatus.completed:
        return Icons.check_circle_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final statusColor = _getStatusColor(context);
    final statusIcon = _getStatusIcon();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: tokens.shape.rMd,
        border: Border.all(color: tokens.colors.hairline),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: tokens.shape.rMd,
          onTap: onAction,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                // 状态图标
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        statusColor.withValues(alpha: 0.2),
                        statusColor.withValues(alpha: 0.1),
                      ],
                    ),
                    borderRadius: tokens.shape.rSm,
                  ),
                  child: Icon(statusIcon, size: 22, color: statusColor),
                ),
                const SizedBox(width: 14),

                // 曲目信息
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.textPrimary,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        message,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.colors.textSecondary,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),

                // 操作按钮
                if (onAction != null && actionIcon != null) ...[
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: tokens.colors.surfaceVariant,
                      borderRadius: tokens.shape.rSm,
                    ),
                    child: Icon(
                      actionIcon,
                      size: 18,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
