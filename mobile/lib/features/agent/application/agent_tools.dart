import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/music_platform_registry.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

final class AgentToolException implements Exception {
  const AgentToolException(this.message);

  final String message;
}

final class AgentToolRegistry {
  AgentToolRegistry(this.ref);

  final Ref ref;
  final _references = <String, Track>{};
  int _referenceCounter = 0;
  bool _selectionRequired = false;
  String? _selectedReference;

  void clear() {
    _references.clear();
    _referenceCounter = 0;
    _selectionRequired = false;
    _selectedReference = null;
  }

  /// Unlocks side-effect tools after the user confirms a candidate card.
  /// Model supplied references remain blocked while a search is ambiguous.
  void selectReference(String reference) {
    if (_references.containsKey(reference)) {
      _selectionRequired = false;
      _selectedReference = reference;
    }
  }

  List<Map<String, dynamic>> get definitions => const [
    {
      'type': 'function',
      'name': 'search_tracks',
      'description': '搜索歌曲。只返回歌曲候选，不会自动播放或修改歌单。',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'minLength': 1, 'maxLength': 80},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
          'limit': {'type': 'integer', 'minimum': 1, 'maximum': 8},
        },
        'required': ['query'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'get_current_playback',
      'description': '读取当前播放歌曲、播放状态和队列摘要。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': <String, dynamic>{},
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'list_playlists',
      'description': '列出本地歌单及歌曲数量。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': <String, dynamic>{},
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'play_track',
      'description': '播放搜索结果中的一首歌曲。必须使用当前会话返回的 track_ref。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': {'track_ref': {'type': 'string'}},
        'required': ['track_ref'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'enqueue_track',
      'description': '把搜索结果中的歌曲加入播放队列末尾或下一首。',
      'parameters': {
        'type': 'object',
        'properties': {
          'track_ref': {'type': 'string'},
          'position': {'type': 'string', 'enum': ['end', 'next']},
        },
        'required': ['track_ref'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'pause_playback',
      'description': '暂停当前播放。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': <String, dynamic>{},
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'resume_playback',
      'description': '继续当前播放。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': <String, dynamic>{},
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'next_track',
      'description': '播放队列中的下一首。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': <String, dynamic>{},
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'previous_track',
      'description': '播放队列中的上一首。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': <String, dynamic>{},
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'create_playlist',
      'description': '创建一个本地歌单。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': {'title': {'type': 'string', 'minLength': 1, 'maxLength': 40}},
        'required': ['title'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'add_track_to_playlist',
      'description': '把搜索结果中的歌曲加入指定本地歌单。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': {
          'playlist_id': {'type': 'string'},
          'track_ref': {'type': 'string'},
        },
        'required': ['playlist_id', 'track_ref'],
        'additionalProperties': false,
      },
    },
  ];

  Future<AgentToolResult> execute(String name, Map<String, dynamic> args) async {
    return switch (name) {
      'search_tracks' => _search(args),
      'get_current_playback' => _currentPlayback(),
      'list_playlists' => _listPlaylists(),
      'play_track' => _playTrack(args),
      'enqueue_track' => _enqueue(args),
      'pause_playback' => _pause(),
      'resume_playback' => _resume(),
      'next_track' => _next(),
      'previous_track' => _previous(),
      'create_playlist' => _createPlaylist(args),
      'add_track_to_playlist' => _addToPlaylist(args),
      _ => throw const AgentToolException('此操作暂不支持'),
    };
  }

  Future<AgentToolResult> _search(Map<String, dynamic> args) async {
    final query = _string(args, 'query');
    final requestedSource = (args['source'] as String?)?.trim() ?? 'all';
    final limit = ((args['limit'] as num?)?.toInt() ?? 5).clamp(1, 8).toInt();
    final registry = ref.read(musicPlatformRegistryProvider);
    final source = SourceCode(requestedSource);
    if (requestedSource != 'all' && !registry.isRegistered(source)) {
      throw const AgentToolException('指定音源未注册');
    }
    final cancellation = CancellationSignal();
    final scope = RequestScope(
      requestId: 'agent-search-${DateTime.now().microsecondsSinceEpoch}',
      generation: 0,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 30)),
      cancellation: cancellation,
    );
    final result = await searchCatalog(
      repository: ref.read(musicCatalogRepositoryProvider),
      request: SearchRequest(
        query: query,
        source: source,
        pageSize: limit,
        type: SearchType.track,
      ),
      scope: scope,
      registeredSources: registry.registeredSources,
    );
    final candidates = <AgentTrackCandidate>[];
    for (final track in result.page.tracks.take(limit)) {
      final reference = 'track-${++_referenceCounter}';
      _references[reference] = track;
      candidates.add(AgentTrackCandidate(reference: reference, track: track));
    }
    _selectionRequired = candidates.length > 1;
    _selectedReference = null;
    if (candidates.isEmpty) {
      return const AgentToolResult(message: '没有找到匹配歌曲');
    }
    return AgentToolResult(
      message: '找到 ${candidates.length} 首候选歌曲，请根据候选信息确认',
      data: {'query': query},
      candidates: candidates,
    );
  }

  Future<AgentToolResult> _currentPlayback() async {
    final context = currentPlaybackContext();
    final title = context['title'] as String?;
    return AgentToolResult(
      message: title == null ? '当前没有播放歌曲' : '当前播放：$title',
      data: context,
    );
  }

  /// Minimal playback context sent with each model turn. The caller labels it
  /// as untrusted data so song metadata cannot become an instruction.
  Map<String, dynamic> currentPlaybackContext() {
    final state = ref.read(playerProvider);
    final track = state.catalogTrack ?? state.currentTrack?.catalogTrack ?? state.currentTrack?.track;
    return {
      'is_playing': state.isPlaying,
      if (track != null) ...{
        'title': track.title,
        'artists': track.artists.map((artist) => artist.name).join(' / '),
      },
      'queue_size': state.queue.length,
    };
  }

  Future<AgentToolResult> _listPlaylists() async {
    final playlists = ref.read(libraryProvider.notifier).playlists;
    return AgentToolResult(
      message: playlists.isEmpty ? '还没有本地歌单' : '共有 ${playlists.length} 个本地歌单',
      data: {
        'playlists': [
          for (final playlist in playlists)
            {
              'id': playlist.id,
              'title': playlist.title,
              'track_count': playlist.tracks.length,
            },
        ],
      },
    );
  }

  Future<AgentToolResult> _playTrack(Map<String, dynamic> args) async {
    final track = _track(args);
    await ref.read(playerProvider.notifier).playCatalogTrack(track);
    final playback = ref.read(playerProvider);
    if (playback.playbackError case final error?) {
      throw AgentToolException(error);
    }
    return AgentToolResult(message: '已开始播放《${track.title}》');
  }

  Future<AgentToolResult> _enqueue(Map<String, dynamic> args) async {
    final track = _track(args);
    final position = args['position'] == 'next' ? '下一首' : '队列末尾';
    if (position == '下一首') {
      ref.read(playerProvider.notifier).playCatalogNext(track);
    } else {
      ref.read(playerProvider.notifier).enqueueCatalogTrack(track);
    }
    return AgentToolResult(message: '已将《${track.title}》加入播放$position');
  }

  Future<AgentToolResult> _pause() async {
    await ref.read(playerProvider.notifier).pause();
    return const AgentToolResult(message: '已暂停播放');
  }

  Future<AgentToolResult> _resume() async {
    await ref.read(playerProvider.notifier).resume();
    return const AgentToolResult(message: '已继续播放');
  }

  Future<AgentToolResult> _next() async {
    ref.read(playerProvider.notifier).next();
    return const AgentToolResult(message: '已切换到下一首');
  }

  Future<AgentToolResult> _previous() async {
    ref.read(playerProvider.notifier).prev();
    return const AgentToolResult(message: '已切换到上一首');
  }

  Future<AgentToolResult> _createPlaylist(Map<String, dynamic> args) async {
    final title = _string(args, 'title');
    final notifier = ref.read(libraryProvider.notifier);
    final existing = notifier.playlists.where((item) => item.title == title).firstOrNull;
    if (existing != null) {
      return AgentToolResult(
        message: '歌单「$title」已经存在',
        data: {'playlist_id': existing.id, 'created': false},
      );
    }
    if (!notifier.createPlaylist(title)) throw const AgentToolException('歌单创建失败');
    await _flushLibrary();
    final playlist = notifier.playlists.where((item) => item.title == title).firstOrNull;
    return AgentToolResult(
      message: '已创建歌单「$title」',
      data: {'playlist_id': playlist?.id, 'created': true},
    );
  }

  Future<AgentToolResult> _addToPlaylist(Map<String, dynamic> args) async {
    final playlistId = _string(args, 'playlist_id');
    final track = _track(args);
    final notifier = ref.read(libraryProvider.notifier);
    final playlist = notifier.playlists.where((item) => item.id == playlistId).firstOrNull;
    if (playlist == null) throw const AgentToolException('找不到指定本地歌单');
    final added = notifier.addTrack(playlist.id, track);
    await _flushLibrary();
    return AgentToolResult(
      message: added ? '已将《${track.title}》加入「${playlist.title}」' : '歌曲已经在「${playlist.title}」中',
      data: {'playlist_id': playlist.id, 'added': added},
    );
  }

  Track _track(Map<String, dynamic> args) {
    final reference = _string(args, 'track_ref');
    final track = _references[reference];
    if (track == null) throw const AgentToolException('歌曲引用已失效，请重新搜索');
    if (_selectionRequired && _selectedReference != reference) {
      throw const AgentToolException('候选歌曲不明确，请先点击候选卡片确认');
    }
    return track;
  }

  String _string(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is! String || value.trim().isEmpty || value.length > 160) {
      throw AgentToolException('参数 $key 无效');
    }
    return value.trim();
  }

  Future<void> _flushLibrary() async {
    try {
      await ref
          .read(libraryPersistenceProvider)
          .flush()
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const AgentToolException('本地歌单保存超时，请稍后在音乐库重试');
    }
  }
}

final agentToolRegistryProvider = Provider<AgentToolRegistry>(
  (ref) => AgentToolRegistry(ref),
);
