import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/agent/application/agent_catalog_playback.dart';
import 'package:noramusic/features/agent/application/agent_speech_service.dart';
import 'package:noramusic/features/agent/application/agent_track_matching.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';
import 'package:noramusic/features/library/application/collect_playlist.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/library/application/playlist_import.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/application/playback_options.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

final class AgentToolException implements Exception {
  const AgentToolException(this.message);

  final String message;
}

final class AgentToolRegistry {
  AgentToolRegistry(this.ref);

  final Ref ref;
  final _references = <String, Track>{};
  final _playlistReferences = <String, Playlist>{};
  List<String> _lastPlaylistReferences = const [];
  int _referenceCounter = 0;
  int _playlistReferenceCounter = 0;

  void clear() {
    _references.clear();
    _playlistReferences.clear();
    _lastPlaylistReferences = const [];
    _referenceCounter = 0;
    _playlistReferenceCounter = 0;
  }

  /// Kept for compatibility with older clients. Side-effect tools now perform
  /// automatic matching and never require a candidate card click.
  void selectReference(String reference) {
    // A reference remains valid for the current session, but selecting it is
    // no longer a permission boundary.
    if (!_references.containsKey(reference)) return;
  }

  List<Map<String, dynamic>> get definitions => const [
    {
      'type': 'function',
      'name': 'play_song',
      'description': '自动匹配并播放指定歌曲；有当前播放时插入下一首。',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'minLength': 1, 'maxLength': 120},
          'artist': {'type': 'string', 'maxLength': 80},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
        },
        'required': ['query'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'play_artist',
      'description': '播放指定歌手的一首歌曲，优先收藏、歌单、最近播放。',
      'parameters': {
        'type': 'object',
        'properties': {
          'artist': {'type': 'string', 'minLength': 1, 'maxLength': 80},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
        },
        'required': ['artist'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'favorite_song',
      'description': '收藏当前歌曲或自动匹配并收藏指定歌曲，操作幂等。',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'maxLength': 120},
          'artist': {'type': 'string', 'maxLength': 80},
          'track_ref': {'type': 'string'},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
        },
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'add_current_to_playlist',
      'description': '把当前播放歌曲加入指定本地歌单，已存在时保持幂等。',
      'parameters': {
        'type': 'object',
        'properties': {
          'playlist_id': {'type': 'string'},
          'query': {'type': 'string', 'maxLength': 80},
        },
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'play_playlist',
      'description': '播放本地或平台歌单；搜索结果用 playlist_ref 或最近结果序号 result_index。',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'minLength': 1, 'maxLength': 120},
          'playlist_ref': {'type': 'string'},
          'result_index': {'type': 'integer', 'minimum': 1, 'maximum': 10},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
        },
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'set_playback_mode',
      'description': '设置播放模式：sequence、list_loop、shuffle 或 single_loop。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': {
          'mode': {
            'type': 'string',
            'enum': ['sequence', 'list_loop', 'shuffle', 'single_loop'],
          },
        },
        'required': ['mode'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'seek_playback',
      'description': '跳转到指定秒数；relative=true 时按当前进度前进或后退。',
      'parameters': {
        'type': 'object',
        'properties': {
          'seconds': {'type': 'integer'},
          'relative': {'type': 'boolean'},
        },
        'required': ['seconds'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'set_volume',
      'description': '设置播放音量，volume 为 0 到 1 之间的小数。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': {
          'volume': {'type': 'number', 'minimum': 0, 'maximum': 1},
        },
        'required': ['volume'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'set_sleep_timer',
      'description': '设置或取消自动停止播放的定时器。clear=true 取消定时器。',
      'parameters': {
        'type': 'object',
        'properties': {
          'minutes': {'type': 'integer', 'minimum': 1, 'maximum': 1440},
          'clear': {'type': 'boolean'},
        },
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'show_current_lyrics',
      'description': '获取当前歌曲的真实歌词文本。',
      'parameters': {
        'type': 'object',
        'properties': {
          'max_chars': {'type': 'integer', 'minimum': 200, 'maximum': 8000},
        },
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'read_current_lyrics',
      'description': '使用已配置的 TTS 朗读当前歌曲的真实歌词，stop=true 停止朗读。',
      'parameters': {
        'type': 'object',
        'properties': {
          'max_chars': {'type': 'integer', 'minimum': 200, 'maximum': 4000},
          'stop': {'type': 'boolean'},
        },
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'play_chart',
      'description': '读取平台榜单并播放选中的榜单歌单，默认播放第一条。',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'maxLength': 120},
          'category': {'type': 'string', 'maxLength': 80},
          'result_index': {'type': 'integer', 'minimum': 1, 'maximum': 10},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
        },
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'play_category',
      'description': '读取平台分类推荐歌单并播放选中的歌单，默认播放第一条。',
      'parameters': {
        'type': 'object',
        'properties': {
          'category': {'type': 'string', 'minLength': 1, 'maxLength': 80},
          'query': {'type': 'string', 'maxLength': 120},
          'result_index': {'type': 'integer', 'minimum': 1, 'maximum': 10},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
        },
        'required': ['category'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'favorite_playlist',
      'description': '收藏整张平台歌单到本地音乐库。优先用发现结果的 playlist_ref；第一条可用 result_index=1。已收藏时不重复写入。',
      'parameters': {
        'type': 'object',
        'properties': {
          'playlist_ref': {'type': 'string'},
          'result_index': {'type': 'integer', 'minimum': 1, 'maximum': 10},
          'query': {'type': 'string', 'minLength': 1, 'maxLength': 120},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
        },
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'play_album',
      'description': '查询真实专辑详情并替换队列播放专辑歌曲。',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'minLength': 1, 'maxLength': 120},
          'artist': {'type': 'string', 'maxLength': 80},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
        },
        'required': ['query'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'discover_playlists',
      'description': '搜索或推荐歌单，按顺序返回真实 playlist_ref。复合指令中搜索后应继续收藏或播放，不要只展示搜索结果。',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'maxLength': 120},
          'category': {'type': 'string', 'maxLength': 80},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
        },
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'find_song_by_lyrics',
      'description': '用真实歌词行匹配歌曲，不虚构歌词。',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'minLength': 1, 'maxLength': 120},
          'source': {'type': 'string', 'description': '音源代码，默认 all'},
        },
        'required': ['query'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'find_similar_tracks',
      'description': '按同歌手、同专辑或本地歌单关联找相似歌曲，并说明依据。',
      'parameters': {
        'type': 'object',
        'properties': {
          'track_ref': {'type': 'string'},
        },
        'required': <String>[],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'search_tracks',
      'description': '搜索歌曲，只返回候选，不自动播放。',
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
      'name': 'list_library',
      'description': '读取“我的”页面中的真实音乐列表：收藏、本地音乐、最近播放、最常播放、离线随身听或本地歌单。',
      'parameters': {
        'type': 'object',
        'properties': {
          'section': {
            'type': 'string',
            'enum': [
              'favorites',
              'local',
              'recent',
              'frequent',
              'offline',
              'playlists',
            ],
            'description': '收藏 favorites；本地音乐 local；最近播放 recent；最近常听/最常播放 frequent；离线随身听 offline；歌单 playlists',
          },
          'limit': {'type': 'integer', 'minimum': 1, 'maximum': 100},
        },
        'required': ['section'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'play_library',
      'description':
          '播放“我的”页面中的收藏、本地音乐、最近播放、最近常听或离线随身听；歌单请提供 playlist_id 或 query。',
      'parameters': {
        'type': 'object',
        'properties': {
          'section': {
            'type': 'string',
            'enum': [
              'favorites',
              'local',
              'recent',
              'frequent',
              'offline',
              'playlist',
            ],
          },
          'playlist_id': {'type': 'string'},
          'query': {'type': 'string', 'maxLength': 120},
          'mode': {
            'type': 'string',
            'enum': ['sequence', 'list_loop', 'shuffle', 'single_loop'],
            'description': '可选播放模式；用户说随机播放时传 shuffle',
          },
        },
        'required': ['section'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'import_playlist',
      'description': '把支持平台的公开歌单 ID 或分享链接导入“我的”歌单，来源必须是真实平台。',
      'parameters': {
        'type': 'object',
        'properties': {
          'input': {'type': 'string', 'minLength': 1, 'maxLength': 2048},
          'source': {
            'type': 'string',
            'description': '网易/酷我/酷狗/QQ/咪咕/汽水；分享链接可自动识别',
          },
        },
        'required': ['input'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'play_track',
      'description': '播放会话中指定的歌曲引用，直接执行。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': {
          'track_ref': {'type': 'string'},
        },
        'required': ['track_ref'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'enqueue_track',
      'description': '把歌曲引用加入播放队列末尾或下一首。',
      'parameters': {
        'type': 'object',
        'properties': {
          'track_ref': {'type': 'string'},
          'position': {
            'type': 'string',
            'enum': ['end', 'next'],
          },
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
      'description': '创建一个本地歌单，直接执行。',
      'strict': true,
      'parameters': {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'minLength': 1, 'maxLength': 40},
        },
        'required': ['title'],
        'additionalProperties': false,
      },
    },
    {
      'type': 'function',
      'name': 'add_track_to_playlist',
      'description': '把歌曲加入指定本地歌单，已存在时保持幂等。',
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

  Future<AgentToolResult> execute(
    String name,
    Map<String, dynamic> args,
  ) async {
    try {
      return await switch (name) {
        'play_song' => _playSong(args),
        'play_artist' => _playArtist(args),
        'favorite_song' => _favoriteSong(args),
        'add_current_to_playlist' => _addCurrentToPlaylist(args),
        'play_playlist' => _playPlaylist(args),
        'set_playback_mode' => _setPlaybackMode(args),
        'seek_playback' => _seekPlayback(args),
        'set_volume' => _setVolume(args),
        'set_sleep_timer' => _setSleepTimer(args),
        'show_current_lyrics' => _showCurrentLyrics(args),
        'read_current_lyrics' => _readCurrentLyrics(args),
        'play_chart' => _playDiscovery(args, charts: true),
        'play_category' => _playDiscovery(args, charts: false),
        'favorite_playlist' => _favoritePlaylist(args),
        'play_album' => _playAlbum(args),
        'discover_playlists' => _discoverPlaylists(args),
        'find_song_by_lyrics' => _findSongByLyrics(args),
        'find_similar_tracks' => _findSimilarTracks(args),
        'search_tracks' => _search(args),
        'get_current_playback' => _currentPlayback(),
        'list_playlists' => _listPlaylists(),
        'list_library' => _listLibrary(args),
        'play_library' => _playLibrary(args),
        'import_playlist' => _importPlaylist(args),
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
    } on CatalogException catch (error) {
      throw AgentToolException(error.error.message);
    } on AgentSpeechException catch (error) {
      throw AgentToolException(error.message);
    } on TimeoutException {
      throw const AgentToolException('操作超时，请稍后重试');
    } on StateError catch (error) {
      throw AgentToolException(error.message);
    }
  }

  Future<AgentToolResult> _playSong(Map<String, dynamic> args) async {
    final query = _string(args, 'query');
    final artist = _optionalString(args, 'artist');
    final source = _source(args);
    final track = await _resolveTrack(
      query: query,
      artist: artist,
      source: source,
    );
    final inserted = await _playSingle(track);
    return AgentToolResult(
      message: inserted ? '已将《${track.title}》插入下一首' : '已开始播放《${track.title}》',
      data: {'title': track.title, 'artists': _artists(track)},
    );
  }

  Future<AgentToolResult> _playArtist(Map<String, dynamic> args) async {
    final artist = _string(args, 'artist');
    final source = _source(args);
    Track? track;
    for (final group in _localTrackGroups(source)) {
      track = group
          .where((item) => agentArtistMatches(item, artist))
          .firstOrNull;
      if (track != null) break;
    }
    track ??= await _resolveRemoteArtistTrack(artist, source);
    final inserted = await _playSingle(track);
    return AgentToolResult(
      message: inserted
          ? '已将${_artists(track)}的一首歌曲《${track.title}》插入下一首'
          : '已开始播放${_artists(track)}的《${track.title}》',
      data: {'title': track.title, 'artists': _artists(track)},
    );
  }

  Future<AgentToolResult> _favoriteSong(Map<String, dynamic> args) async {
    final query = _optionalString(args, 'query');
    final artist = _optionalString(args, 'artist');
    final reference = _optionalString(args, 'track_ref');
    final source = _source(args);
    Track? track;
    if (reference != null) {
      track = _references[reference];
      if (track == null) throw const AgentToolException('歌曲引用已失效，请重新搜索');
    } else if (query != null) {
      track = await _resolveTrack(query: query, artist: artist, source: source);
    } else {
      track = _currentTrack();
      if (track == null) throw const AgentToolException('当前没有可收藏的歌曲');
    }
    final state = ref.read(playerProvider);
    final key = track.key.toString();
    final already =
        state.favorites.contains(key) ||
        state.favoriteCatalogTracks.containsKey(key);
    if (!already) {
      ref.read(playerProvider.notifier).toggleFav(key, track: track);
    }
    return AgentToolResult(
      message: already ? '《${track.title}》已经收藏' : '已收藏《${track.title}》',
      data: {
        'title': track.title,
        'artists': _artists(track),
        'added': !already,
      },
    );
  }

  Future<AgentToolResult> _addCurrentToPlaylist(
    Map<String, dynamic> args,
  ) async {
    final track = _currentTrack();
    if (track == null) throw const AgentToolException('当前没有可收藏的歌曲');
    final playlistId = _optionalString(args, 'playlist_id');
    final query = _optionalString(args, 'query');
    if (playlistId == null && query == null) {
      throw const AgentToolException('请提供本地歌单名称或 playlist_id');
    }
    final notifier = ref.read(libraryProvider.notifier);
    final playlist = playlistId == null
        ? _findLocalPlaylist(query!, SourceCode('all'))
        : notifier.byId(playlistId);
    if (playlist == null) throw const AgentToolException('找不到指定本地歌单');
    final added = notifier.addTrack(playlist.id, track);
    await _flushLibrary();
    return AgentToolResult(
      message: added
          ? '已将《${track.title}》加入「${playlist.title}」'
          : '《${track.title}》已经在「${playlist.title}」中',
      data: {
        'playlist_id': playlist.id,
        'track_key': track.key.toString(),
        'added': added,
      },
    );
  }

  Future<AgentToolResult> _setPlaybackMode(Map<String, dynamic> args) async {
    final mode = _playbackMode(args['mode']);
    ref.read(playerProvider.notifier).setMode(mode);
    return AgentToolResult(
      message: '已切换为${_playbackModeLabel(mode)}',
      data: {'mode': mode.name},
    );
  }

  Future<AgentToolResult> _seekPlayback(Map<String, dynamic> args) async {
    final rawSeconds = args['seconds'];
    if (rawSeconds is! num ||
        !rawSeconds.isFinite ||
        rawSeconds != rawSeconds.round() ||
        rawSeconds.abs() > 86400) {
      throw const AgentToolException('seconds 必须是 -86400 到 86400 之间的整数');
    }
    final seconds = rawSeconds.toInt();
    final relative = _optionalBool(args, 'relative') ?? false;
    final state = ref.read(playerProvider);
    final current = state.playbackPosition?.inSeconds ?? state.progress;
    if (!relative && seconds < 0) {
      throw const AgentToolException('绝对播放进度不能为负数');
    }
    final target = relative ? current + seconds : seconds;
    if (state.currentTrack == null) {
      throw const AgentToolException('当前没有正在播放的歌曲');
    }
    await ref
        .read(playerProvider.notifier)
        .seekPosition(Duration(seconds: target));
    final bounded = state.duration == null
        ? target.clamp(0, 1 << 31)
        : target.clamp(0, state.duration!.inSeconds);
    return AgentToolResult(
      message: '已跳转到 $bounded 秒',
      data: {'position_seconds': bounded, 'relative': relative},
    );
  }

  Future<AgentToolResult> _setVolume(Map<String, dynamic> args) async {
    final raw = args['volume'];
    if (raw is! num || !raw.isFinite || raw < 0 || raw > 1) {
      throw const AgentToolException('volume 必须是 0 到 1 之间的数字');
    }
    final volume = raw.toDouble();
    await ref.read(playerProvider.notifier).setVolume(volume);
    return AgentToolResult(
      message: '已将音量设置为 ${(volume * 100).round()}%',
      data: {'volume': volume},
    );
  }

  Future<AgentToolResult> _setSleepTimer(Map<String, dynamic> args) async {
    if (_optionalBool(args, 'clear') == true) {
      ref.read(playbackOptionsProvider.notifier).setSleep(null);
      return const AgentToolResult(message: '已取消定时停止');
    }
    final rawMinutes = args['minutes'];
    if (rawMinutes is! num ||
        !rawMinutes.isFinite ||
        rawMinutes != rawMinutes.round() ||
        rawMinutes < 1 ||
        rawMinutes > 1440) {
      throw const AgentToolException('minutes 必须是 1 到 1440 之间的整数');
    }
    final minutes = rawMinutes.toInt();
    ref.read(playbackOptionsProvider.notifier).setSleep(minutes);
    return AgentToolResult(
      message: '已设置 $minutes 分钟后停止播放',
      data: {'minutes': minutes},
    );
  }

  Future<AgentToolResult> _showCurrentLyrics(Map<String, dynamic> args) async {
    final current = await _currentLyrics();
    final maxChars = _boundedInt(
      args['max_chars'],
      fallback: 4000,
      minimum: 200,
      maximum: 8000,
    );
    final text = _lyricsText(current.lyrics, maxChars);
    if (text.isEmpty) throw const AgentToolException('当前歌曲没有可显示的歌词');
    final fullLength = _lyricsPlainText(current.lyrics).length;
    return AgentToolResult(
      message: '已获取《${current.track.title}》歌词',
      displayText: '《${current.track.title}》\n$text\n\n',
      data: {
        'title': current.track.title,
        'artists': _artists(current.track),
        'characters': text.length,
        'truncated': fullLength > maxChars,
      },
    );
  }

  Future<AgentToolResult> _readCurrentLyrics(Map<String, dynamic> args) async {
    if (_optionalBool(args, 'stop') == true) {
      await ref.read(agentNarratorProvider).stopSpeaking();
      return const AgentToolResult(message: '已停止朗读');
    }
    final current = await _currentLyrics();
    final maxChars = _boundedInt(
      args['max_chars'],
      fallback: 2000,
      minimum: 200,
      maximum: 4000,
    );
    final text = _lyricsText(current.lyrics, maxChars);
    if (text.isEmpty) throw const AgentToolException('当前歌曲没有可朗读的歌词');
    await ref.read(agentNarratorProvider).speak(text, waitForCompletion: false);
    return AgentToolResult(
      message: '已开始朗读《${current.track.title}》歌词',
      data: {'title': current.track.title, 'characters': text.length},
    );
  }

  Future<AgentToolResult> _playDiscovery(
    Map<String, dynamic> args, {
    required bool charts,
  }) async {
    final source = _source(args);
    final sources = _catalogSources(source);
    final query = _optionalString(args, 'query');
    final category = _optionalString(args, 'category');
    if (!charts && category == null) {
      throw const AgentToolException('请提供真实的平台分类名称');
    }
    final resultIndex = _boundedInt(
      args['result_index'],
      fallback: 1,
      minimum: 1,
      maximum: 10,
    );
    final scope = _scope(charts ? 'play-chart' : 'play-category');
    late final Playlist playlist;
    try {
      playlist = await resolveAgentCatalogPlaylist(
        repository: ref.read(musicCatalogRepositoryProvider),
        sources: sources,
        scope: scope,
        charts: charts,
        query: query,
        category: category,
        resultIndex: resultIndex,
      );
    } finally {
      scope.cancellation.cancel();
    }
    final loaded = await _loadPlaylistTracks(playlist);
    if (loaded.tracks.isEmpty) {
      throw AgentToolException(
        '${charts ? '榜单' : '分类推荐'}「${playlist.title}」没有可播放歌曲',
      );
    }
    await _playQueue(loaded.tracks);
    return AgentToolResult(
      message: loaded.partial
          ? '已播放${charts ? '榜单' : '分类推荐'}「${playlist.title}」已取得的 ${loaded.tracks.length} 首歌曲'
          : '已开始播放${charts ? '榜单' : '分类推荐'}「${playlist.title}」，共 ${loaded.tracks.length} 首',
      data: {
        'title': playlist.title,
        'source': playlist.sourceCode?.value,
        'track_count': loaded.tracks.length,
        'partial': loaded.partial,
      },
    );
  }

  Future<({Track track, LyricsDocument lyrics})> _currentLyrics() async {
    final track = _currentTrack();
    if (track == null) throw const AgentToolException('当前没有正在播放的歌曲');
    var state = ref.read(playerProvider);
    if (state.lyricsLoading) {
      final completed = Completer<PlayerState>();
      final subscription = ref.listen(playerProvider, (_, next) {
        if (!completed.isCompleted &&
            (!next.lyricsLoading ||
                next.currentTrack?.id != track.key.toString())) {
          completed.complete(next);
        }
      });
      try {
        state = await completed.future.timeout(const Duration(seconds: 15));
      } on TimeoutException {
        throw const AgentToolException('歌词加载超时，请稍后重试');
      } finally {
        subscription.close();
      }
    } else if (state.lyrics?.trackKey != track.key &&
        state.catalogTrack != null) {
      await ref
          .read(playerProvider.notifier)
          .retryLyrics()
          .timeout(const Duration(seconds: 15));
      state = ref.read(playerProvider);
    }
    if (_currentTrack()?.key != track.key) {
      throw const AgentToolException('当前歌曲已切换，请重试歌词操作');
    }
    final lyrics = state.lyrics;
    if (lyrics == null || lyrics.trackKey != track.key) {
      throw AgentToolException(state.lyricsError ?? '当前歌曲没有可用歌词');
    }
    return (track: track, lyrics: lyrics);
  }

  String _lyricsPlainText(LyricsDocument lyrics) => lyrics.lines
      .map((line) => line.text.trim())
      .where((line) => line.isNotEmpty)
      .join('\n');

  String _lyricsText(LyricsDocument lyrics, int maxChars) {
    final text = _lyricsPlainText(lyrics);
    if (text.length <= maxChars) return text;
    return '${text.substring(0, maxChars - 1).trimRight()}…';
  }

  PlaybackMode _playbackMode(Object? value) => switch (value) {
    'sequence' || '顺序' => PlaybackMode.sequence,
    'list_loop' || 'listLoop' || '列表循环' || '歌单循环' => PlaybackMode.listLoop,
    'shuffle' || 'random' || '随机' => PlaybackMode.shuffle,
    'single_loop' || 'singleLoop' || '单曲循环' => PlaybackMode.singleLoop,
    _ => throw const AgentToolException(
      '播放模式无效，请使用 sequence、list_loop、shuffle 或 single_loop',
    ),
  };

  String _playbackModeLabel(PlaybackMode mode) => switch (mode) {
    PlaybackMode.sequence => '顺序播放',
    PlaybackMode.listLoop => '列表循环',
    PlaybackMode.shuffle => '随机播放',
    PlaybackMode.singleLoop => '单曲循环',
  };

  Future<AgentToolResult> _playPlaylist(Map<String, dynamic> args) async {
    final target = await _resolvePlaylistArgument(args);
    final query = _optionalString(args, 'query');
    final source = _source(args);
    final local = target == null && query != null
        ? _findLocalPlaylist(query, source)
        : null;
    if (local != null && local.tracks.isNotEmpty) {
      final tracks = _dedupe(local.tracks);
      await _playQueue(tracks);
      return AgentToolResult(
        message: '已开始播放本地歌单「${local.title}」，共 ${tracks.length} 首',
        data: {
          'title': local.title,
          'track_count': tracks.length,
          'local': true,
        },
      );
    }
    final playlist =
        target ??
        (query == null
            ? throw const AgentToolException(
                '请提供歌单名称、playlist_ref 或 result_index',
              )
            : await _resolveRemotePlaylist(query, source));
    final loaded = await _loadPlaylistTracks(playlist);
    if (loaded.tracks.isEmpty) throw const AgentToolException('歌单没有可播放歌曲');
    await _playQueue(loaded.tracks);
    return AgentToolResult(
      message: loaded.partial
          ? '已播放歌单「${playlist.title}」已取得的 ${loaded.tracks.length} 首歌曲（部分分页失败）'
          : '已开始播放歌单「${playlist.title}」，共 ${loaded.tracks.length} 首',
      data: {
        'title': playlist.title,
        'track_count': loaded.tracks.length,
        'partial': loaded.partial,
        'local': false,
      },
    );
  }

  Future<AgentToolResult> _favoritePlaylist(Map<String, dynamic> args) async {
    final source = _source(args);
    final target = await _resolvePlaylistArgument(args);
    final query = _optionalString(args, 'query');
    final local = target == null && query != null
        ? _findLocalPlaylist(query, source)
        : null;
    if (local != null) {
      return AgentToolResult(
        message: '歌单「${local.title}」已经在本地音乐库中',
        data: {
          'title': local.title,
          'playlist_id': local.id,
          'collected': false,
          'already_collected': true,
        },
      );
    }
    final playlist =
        target ??
        (query == null
            ? throw const AgentToolException(
                '请提供歌单名称、playlist_ref 或 result_index',
              )
            : await _resolveRemotePlaylist(query, source));
    final playlistSource = playlist.sourceCode;
    if (playlistSource == null || playlist.id.trim().isEmpty) {
      throw const AgentToolException('歌单缺少真实的平台标识，无法收藏');
    }
    final existingId = collectedPlaylistId(playlistSource.value, playlist.id);
    final library = ref.read(libraryProvider.notifier);
    if (library.byId(existingId) != null) {
      return AgentToolResult(
        message: '歌单「${playlist.title}」已经收藏',
        data: {
          'title': playlist.title,
          'playlist_id': existingId,
          'collected': false,
          'already_collected': true,
        },
      );
    }
    final capabilities = ref
        .read(musicCatalogRepositoryProvider)
        .capabilities(playlistSource);
    if (!capabilities.playlistTracks) {
      throw const AgentToolException('当前平台不支持读取歌单歌曲，无法收藏整张歌单');
    }
    await library.collectPlaylist(playlist, playlistSource.value);
    final saved = library.byId(existingId);
    final collectionError = library.collectionError(existingId);
    if (saved == null) {
      throw AgentToolException(collectionError ?? '歌单收藏失败，请稍后重试');
    }
    return AgentToolResult(
      message: '已收藏歌单「${playlist.title}」，共 ${saved.tracks.length} 首歌曲',
      data: {
        'title': playlist.title,
        'playlist_id': saved.id,
        'track_count': saved.tracks.length,
        'collected': true,
      },
    );
  }

  Future<Playlist?> _resolvePlaylistArgument(Map<String, dynamic> args) async {
    final reference = _optionalString(args, 'playlist_ref');
    if (reference != null) {
      final playlist = _playlistReferences[reference];
      if (playlist == null) {
        throw const AgentToolException('歌单引用已失效，请重新搜索歌单');
      }
      return playlist;
    }
    final rawIndex = args['result_index'];
    if (rawIndex != null) {
      if (rawIndex is! num || rawIndex.toInt() < 1 || rawIndex.toInt() > 10) {
        throw const AgentToolException('result_index 必须是 1 到 10 之间的序号');
      }
      final index = rawIndex.toInt() - 1;
      if (index >= _lastPlaylistReferences.length) {
        throw const AgentToolException('歌单结果序号已失效，请重新搜索歌单');
      }
      final playlist = _playlistReferences[_lastPlaylistReferences[index]];
      if (playlist == null) {
        throw const AgentToolException('歌单结果已失效，请重新搜索歌单');
      }
      return playlist;
    }
    return null;
  }

  Future<AgentToolResult> _playAlbum(Map<String, dynamic> args) async {
    final query = _string(args, 'query');
    final artist = _optionalString(args, 'artist');
    final source = _source(args);
    final album = await _resolveAlbum(query, artist, source);
    final sourceCode = album.sourceCode;
    final remoteId = album.remoteId;
    if (sourceCode == null || remoteId == null) {
      throw const AgentToolException('平台没有提供可用的专辑详情标识');
    }
    final capabilities = ref
        .read(musicCatalogRepositoryProvider)
        .capabilities(sourceCode);
    if (!capabilities.albumDetails || !capabilities.albumTracks) {
      throw const AgentToolException('当前平台不支持专辑详情或曲目接口');
    }
    final loaded = await _loadPagedTracks(
      source: sourceCode,
      kind: CatalogEntityKind.album,
      remoteId: remoteId,
      load: (key, page, scope) => ref
          .read(musicCatalogRepositoryProvider)
          .albumTracks(key, page, scope: scope),
    );
    if (loaded.tracks.isEmpty) throw const AgentToolException('专辑没有可播放歌曲');
    await _playQueue(loaded.tracks);
    return AgentToolResult(
      message: loaded.partial
          ? '已播放专辑「${album.title}」已取得的 ${loaded.tracks.length} 首歌曲'
          : '已开始播放专辑「${album.title}」，共 ${loaded.tracks.length} 首',
      data: {
        'title': album.title,
        'track_count': loaded.tracks.length,
        'partial': loaded.partial,
      },
    );
  }

  Future<AgentToolResult> _discoverPlaylists(Map<String, dynamic> args) async {
    final query = _optionalString(args, 'query');
    final category = _optionalString(args, 'category');
    final source = _source(args);
    final playlists = query != null
        ? (await _searchPlaylists(query, source)).playlists
        : await _recommendedPlaylists(source, category);
    if (playlists.isEmpty) return const AgentToolResult(message: '没有找到可用歌单');
    final unique = <String, Playlist>{};
    for (final playlist in playlists) {
      unique.putIfAbsent(
        '${playlist.sourceCode?.value}:${playlist.id}',
        () => playlist,
      );
    }
    final visible = unique.values.take(10).toList(growable: false);
    _lastPlaylistReferences = [
      for (final playlist in visible) _rememberPlaylist(playlist),
    ];
    return AgentToolResult(
      message: unique.length > visible.length
          ? '找到 ${unique.length} 个歌单，展示前 ${visible.length} 个'
          : '找到 ${unique.length} 个歌单',
      data: {
        'total_count': unique.length,
        'returned_count': visible.length,
        'playlists': [
          for (var index = 0; index < visible.length; index++)
            _playlistResultJson(visible[index], index, source),
        ],
      },
    );
  }

  Map<String, dynamic> _playlistResultJson(
    Playlist playlist,
    int index,
    SourceCode source,
  ) => {
    'title': playlist.title,
    'source': playlist.sourceCode?.value,
    'playlist_id': playlist.id,
    'playlist_ref': _lastPlaylistReferences[index],
    'result_index': index + 1,
    'track_count': _findLocalPlaylist(playlist.title, source)?.tracks.length,
    'description': _shortText(playlist.description),
  };

  String _rememberPlaylist(Playlist playlist) {
    final reference = 'playlist-${++_playlistReferenceCounter}';
    _playlistReferences[reference] = playlist;
    return reference;
  }

  Future<AgentToolResult> _findSongByLyrics(Map<String, dynamic> args) async {
    final query = _string(args, 'query');
    final source = _source(args);
    final search = await _searchTracks(query, source, limit: 20);
    final matched = <Track>[];
    final repository = ref.read(musicCatalogRepositoryProvider);
    await Future.wait([
      for (final track in search.tracks.take(20))
        Future<void>(() async {
          try {
            final lyrics = await repository.lyrics(
              track,
              scope: _scope('lyrics'),
            );
            if (_lyricsContain(lyrics, query)) matched.add(track);
          } catch (_) {
            // One unavailable lyrics endpoint must not hide other matches.
          }
        }),
    ]);
    final candidates = _rememberCandidates(_dedupe(matched).take(8));
    return AgentToolResult(
      message: candidates.isEmpty
          ? '没有找到包含这句歌词的歌曲'
          : '找到 ${candidates.length} 首歌词匹配歌曲',
      candidates: candidates,
      data: {'lyrics_query': query},
    );
  }

  Future<AgentToolResult> _findSimilarTracks(Map<String, dynamic> args) async {
    final reference = _optionalString(args, 'track_ref');
    final base = reference == null ? _currentTrack() : _references[reference];
    if (base == null) throw const AgentToolException('没有可用于相似推荐的当前歌曲');
    final candidates = <Track, String>{};
    final baseArtist = base.artists
        .map((item) => normalizeAgentText(item.name))
        .toSet();
    final baseAlbum = normalizeAgentText(base.album?.title ?? '');
    final localTracks = _localTracks(_source(args));
    for (final track in localTracks) {
      if (track.key == base.key) continue;
      final sameArtist = track.artists.any(
        (item) => baseArtist.contains(normalizeAgentText(item.name)),
      );
      final sameAlbum =
          baseAlbum.isNotEmpty &&
          normalizeAgentText(track.album?.title ?? '') == baseAlbum;
      if (sameArtist || sameAlbum) {
        candidates[track] = sameAlbum ? '同专辑' : '同歌手';
      }
    }
    final localPlaylists = ref.read(libraryProvider.notifier).playlists;
    for (final playlist in localPlaylists) {
      if (!playlist.tracks.any((track) => track.key == base.key)) continue;
      for (final track in playlist.tracks) {
        if (track.key != base.key &&
            localTracks.any((item) => item.key == track.key)) {
          candidates.putIfAbsent(track, () => '同歌单「${playlist.title}」');
        }
      }
    }
    if (candidates.isEmpty && baseArtist.isNotEmpty) {
      final remote = await _searchTracks(
        base.artists.first.name,
        _source(args),
        limit: 20,
      );
      for (final track in remote.tracks) {
        if (track.key != base.key &&
            agentArtistMatches(track, base.artists.first.name)) {
          candidates[track] = '同歌手搜索结果';
        }
      }
    }
    final remembered = _rememberCandidates(candidates.keys.take(8));
    return AgentToolResult(
      message: remembered.isEmpty
          ? '没有找到可解释的相似歌曲'
          : '基于同歌手、同专辑或本地关联找到 ${remembered.length} 首歌曲',
      candidates: remembered,
      data: {
        'basis': [for (final track in remembered) candidates[track.track]],
      },
    );
  }

  Future<AgentToolResult> _search(Map<String, dynamic> args) async {
    final query = _string(args, 'query');
    final source = _source(args);
    final limit = _limit(args['limit'], fallback: 5, maximum: 8);
    final page = await _searchTracks(query, source, limit: limit);
    final candidates = _rememberCandidates(page.tracks.take(limit));
    return AgentToolResult(
      message: candidates.isEmpty
          ? '没有找到匹配歌曲'
          : '找到 ${candidates.length} 首候选歌曲',
      data: {'query': query},
      candidates: candidates,
    );
  }

  Future<CatalogSearchPage> _searchTracks(
    String query,
    SourceCode source, {
    int limit = 20,
  }) async {
    final registry = ref.read(musicPlatformRegistryProvider);
    if (source.value != 'all' && !registry.isRegistered(source)) {
      throw AgentToolException('指定音源未注册：${source.value}，可用代码为 kw、kg、tx、wy、mg');
    }
    final result = await searchCatalog(
      repository: ref.read(musicCatalogRepositoryProvider),
      request: SearchRequest(
        query: query,
        source: source,
        pageSize: limit,
        type: SearchType.track,
      ),
      scope: _scope('search-track'),
      registeredSources: registry.registeredSources,
    );
    return result.page;
  }

  Future<CatalogSearchPage> _searchPlaylists(
    String query,
    SourceCode source,
  ) async {
    final registry = ref.read(musicPlatformRegistryProvider);
    if (source.value != 'all' && !registry.isRegistered(source)) {
      throw AgentToolException('指定音源未注册：${source.value}，可用代码为 kw、kg、tx、wy、mg');
    }
    final result = await searchCatalog(
      repository: ref.read(musicCatalogRepositoryProvider),
      request: SearchRequest(
        query: query,
        source: source,
        pageSize: 20,
        type: SearchType.playlist,
      ),
      scope: _scope('search-playlist'),
      registeredSources: registry.registeredSources,
    );
    return result.page;
  }

  Future<List<Playlist>> _recommendedPlaylists(
    SourceCode source,
    String? category,
  ) async {
    final repository = ref.read(musicCatalogRepositoryProvider);
    final registry = ref.read(musicPlatformRegistryProvider);
    final sources = source.value == 'all'
        ? registry.registeredSources
        : [source];
    final result = <Playlist>[];
    for (final code in sources) {
      if (!registry.isRegistered(code)) continue;
      final capabilities = repository.capabilities(code);
      if (capabilities.recommendedPlaylists) {
        try {
          final page = await repository.recommendedPlaylists(
            CatalogListRequest(
              source: code,
              page: PageRequest(pageSize: 20),
              category: category,
            ),
            scope: _scope('recommended-playlist'),
          );
          result.addAll(page.items);
        } catch (_) {
          // Try the next registered source.
        }
      }
      if (result.isEmpty && capabilities.charts) {
        try {
          final page = await repository.charts(
            CatalogListRequest(
              source: code,
              page: PageRequest(pageSize: 20),
              category: category,
            ),
            scope: _scope('chart-playlist'),
          );
          result.addAll(page.items);
        } catch (_) {}
      }
    }
    return result;
  }

  Future<Track> _resolveTrack({
    required String query,
    String? artist,
    required SourceCode source,
  }) async {
    final localPool = _localTracks(source);
    final localArtistMatches = artist == null
        ? localPool
        : localPool.where((track) => agentArtistMatches(track, artist));
    final local = rankAgentTracks(
      localArtistMatches,
      query: query,
      artist: artist,
    );
    if (local.isNotEmpty) return local.first;
    final remote = await _searchTracks(query, source, limit: 20);
    final remoteArtistMatches = artist == null
        ? remote.tracks
        : remote.tracks.where((track) => agentArtistMatches(track, artist));
    if (artist != null && remoteArtistMatches.isEmpty) {
      throw AgentToolException('没有找到歌手「$artist」的匹配歌曲');
    }
    final ranked = rankAgentTracks(
      remoteArtistMatches,
      query: query,
      artist: artist,
    );
    if (ranked.isEmpty) throw const AgentToolException('没有找到可播放的匹配歌曲');
    return ranked.first;
  }

  Future<Track> _resolveRemoteArtistTrack(
    String artist,
    SourceCode source,
  ) async {
    final result = await _searchTracks(artist, source, limit: 20);
    final tracks = result.tracks.where(
      (track) => agentArtistMatches(track, artist),
    );
    if (tracks.isEmpty) throw const AgentToolException('没有找到该歌手的歌曲');
    return tracks.first;
  }

  Future<Playlist> _resolveRemotePlaylist(
    String query,
    SourceCode source,
  ) async {
    final page = await _searchPlaylists(query, source);
    final exact = page.playlists.where(
      (item) => normalizeAgentText(item.title) == normalizeAgentText(query),
    );
    final match =
        exact.firstOrNull ??
        page.playlists
            .where(
              (item) =>
                  normalizeAgentText(item.title)
                      .contains(normalizeAgentText(query)),
            )
            .firstOrNull;
    if (match == null) throw const AgentToolException('没有找到可播放的歌单');
    if (match.sourceCode == null || match.id.trim().isEmpty) {
      throw const AgentToolException('歌单缺少真实的平台标识');
    }
    return match;
  }

  Future<AlbumRef> _resolveAlbum(
    String query,
    String? artist,
    SourceCode source,
  ) async {
    final page = await _searchAlbums(query, source);
    final ranked = page.albums.where((album) {
      if (artist == null) return true;
      return normalizeAgentText(album.title) == normalizeAgentText(query) ||
          (album.remoteId != null && normalizeAgentText(artist).isNotEmpty);
    }).toList();
    final match = (ranked.isNotEmpty ? ranked : page.albums).where((album) {
      final title = normalizeAgentText(album.title);
      final wanted = normalizeAgentText(query);
      return title == wanted ||
          title.contains(wanted) ||
          wanted.contains(title);
    }).firstOrNull;
    if (match == null) throw const AgentToolException('没有找到真实专辑');
    return match;
  }

  Future<CatalogSearchPage> _searchAlbums(
    String query,
    SourceCode source,
  ) async {
    final registry = ref.read(musicPlatformRegistryProvider);
    if (source.value != 'all' && !registry.isRegistered(source)) {
      throw AgentToolException('指定音源未注册：${source.value}，可用代码为 kw、kg、tx、wy、mg');
    }
    final result = await searchCatalog(
      repository: ref.read(musicCatalogRepositoryProvider),
      request: SearchRequest(
        query: query,
        source: source,
        pageSize: 20,
        type: SearchType.album,
      ),
      scope: _scope('search-album'),
      registeredSources: registry.registeredSources,
    );
    if (result.page.albums.isEmpty) {
      throw const AgentToolException('当前平台不支持专辑搜索或没有结果');
    }
    return result.page;
  }

  LibraryPlaylist? _findLocalPlaylist(String query, SourceCode source) {
    final playlists = ref
        .read(libraryProvider.notifier)
        .playlists
        .where((playlist) => _matchesSource(playlist.platform, source));
    final normalized = normalizeAgentText(query);
    return playlists
            .where((item) => normalizeAgentText(item.title) == normalized)
            .firstOrNull ??
        playlists
            .where(
              (item) => normalizeAgentText(item.title).contains(normalized),
            )
            .firstOrNull;
  }

  Iterable<Iterable<Track>> _localTrackGroups(SourceCode source) sync* {
    final player = ref.read(playerProvider);
    yield player.favoriteCatalogTracks.values.where(
      (track) => _matchesSource(track, source),
    );
    final playlists = ref.read(libraryProvider.notifier).playlists;
    yield playlists
        .expand((playlist) => playlist.tracks)
        .where((track) => _matchesSource(track, source));
    yield player.recentTracks.where((track) => _matchesSource(track, source));
    yield ref
        .read(localMusicProvider)
        .files
        .map((file) => file.track)
        .where((track) => _matchesSource(track, source));
  }

  List<Track> _localTracks(SourceCode source) =>
      _dedupe(_localTrackGroups(source).expand((tracks) => tracks));

  List<Track> _dedupe(Iterable<Track> tracks) {
    final seen = <String>{};
    return [
      for (final track in tracks)
        if (seen.add(track.key.toString())) track,
    ];
  }

  Future<({List<Track> tracks, bool partial})> _loadPlaylistTracks(
    Playlist playlist,
  ) {
    final source = playlist.sourceCode;
    if (source == null) throw const AgentToolException('歌单缺少真实的平台来源');
    final capabilities = ref
        .read(musicCatalogRepositoryProvider)
        .capabilities(source);
    if (!capabilities.playlistTracks) {
      throw const AgentToolException('当前平台不支持歌单曲目接口');
    }
    return _loadPagedTracks(
      source: source,
      kind: CatalogEntityKind.playlist,
      remoteId: playlist.id,
      load: (key, page, scope) => ref
          .read(musicCatalogRepositoryProvider)
          .playlistTracks(key, page, scope: scope),
    );
  }

  Future<({List<Track> tracks, bool partial})> _loadPagedTracks({
    required SourceCode source,
    required CatalogEntityKind kind,
    required String remoteId,
    required Future<CatalogPage<Track>> Function(
      CatalogEntityKey,
      PageRequest,
      RequestScope,
    )
    load,
  }) async {
    final key = CatalogEntityKey(
      source: source,
      remoteId: remoteId,
      kind: kind,
    );
    final tracks = <Track>[];
    final seen = <String>{};
    final scope = _scope('load-${kind.name}');
    final lifetime = RequestLifetime(scope);
    var partial = false;
    var page = 1;
    String? cursor;
    try {
      while (tracks.length < 500) {
        try {
          final result = await lifetime.wait(
            load(
              key,
              PageRequest(page: page, pageSize: 100, cursor: cursor),
              scope,
            ),
          );
          final before = tracks.length;
          var exceededLimit = false;
          for (final track in result.items) {
            final key = track.key.toString();
            if (seen.contains(key)) continue;
            if (tracks.length >= 500) {
              exceededLimit = true;
              break;
            }
            seen.add(key);
            tracks.add(track);
          }
          partial = partial || result.warnings.isNotEmpty;
          if (tracks.length >= 500) {
            partial = partial || result.pageInfo.hasMore || exceededLimit;
            break;
          }
          if (!result.pageInfo.hasMore) break;
          // Providers occasionally repeat a page while claiming more results.
          // Stop rather than issuing an unbounded sequence of requests.
          if (tracks.length == before) {
            if (tracks.isEmpty) throw requestFailure('PaginationStalled');
            partial = true;
            break;
          }
          cursor = result.pageInfo.nextCursor;
          page++;
        } catch (_) {
          if (tracks.isEmpty) rethrow;
          partial = true;
          break;
        }
      }
    } finally {
      scope.cancellation.cancel();
    }
    return (tracks: tracks, partial: partial);
  }

  Future<bool> _playSingle(Track track) async {
    final hadCurrent = ref.read(playerProvider).currentTrack != null;
    if (!hadCurrent) {
      await ref.read(playerProvider.notifier).playCatalogTrack(track);
      final error = ref.read(playerProvider).playbackError;
      if (error != null) throw AgentToolException(error);
      return false;
    }
    ref.read(playerProvider.notifier).playCatalogNext(track);
    return true;
  }

  Future<void> _playQueue(List<Track> tracks) async {
    if (tracks.isEmpty) throw const AgentToolException('没有可播放歌曲');
    await ref.read(playerProvider.notifier).playCatalogQueue(tracks);
    final error = ref.read(playerProvider).playbackError;
    if (error != null) throw AgentToolException(error);
  }

  bool _lyricsContain(LyricsDocument? lyrics, String query) {
    if (lyrics == null) return false;
    final wanted = normalizeAgentText(query);
    if (wanted.isEmpty) return false;
    return lyrics.lines.any(
      (line) => normalizeAgentText(line.text).contains(wanted),
    );
  }

  Track? _currentTrack() {
    final state = ref.read(playerProvider);
    return state.catalogTrack ??
        state.currentTrack?.catalogTrack ??
        state.currentTrack?.track;
  }

  Future<AgentToolResult> _currentPlayback() async {
    final context = currentPlaybackContext();
    final title = context['title'] as String?;
    return AgentToolResult(
      message: title == null ? '当前没有播放歌曲' : '当前播放：$title',
      data: context,
    );
  }

  Map<String, dynamic> currentPlaybackContext() {
    final state = ref.read(playerProvider);
    final track = _currentTrack();
    return {
      'is_playing': state.isPlaying,
      if (track != null) ...{'title': track.title, 'artists': _artists(track)},
      'queue_size': state.queue.length,
    };
  }

  Future<AgentToolResult> _listPlaylists() async {
    final playlists = ref.read(libraryProvider.notifier).playlists;
    return AgentToolResult(
      message: playlists.isEmpty ? '还没有本地歌单' : '共有 ${playlists.length} 个本地歌单',
      data: {
        'playlists': [
          for (final item in playlists)
            {
              'id': item.id,
              'title': item.title,
              'track_count': item.tracks.length,
            },
        ],
      },
    );
  }

  Future<AgentToolResult> _listLibrary(Map<String, dynamic> args) async {
    final section = _librarySection(_string(args, 'section'));
    final limit = _boundedInt(
      args['limit'],
      fallback: 30,
      minimum: 1,
      maximum: 100,
    );
    if (section == 'playlists') {
      final playlists = ref.read(libraryProvider.notifier).playlists;
      final items = playlists
          .take(limit)
          .map(
            (playlist) => {
              'id': playlist.id,
              'title': playlist.title,
              'track_count': playlist.tracks.length,
              'origin': playlist.originLabel,
            },
          )
          .toList();
      return AgentToolResult(
        message: items.isEmpty ? '还没有本地歌单' : '共有 ${playlists.length} 个本地歌单',
        data: {'section': section, 'items': items, 'total': playlists.length},
      );
    }
    final tracks = (await _libraryTracks(section)).take(limit).toList();
    final candidates = _rememberCandidates(tracks);
    return AgentToolResult(
      message: tracks.isEmpty
          ? '${_librarySectionLabel(section)}还没有歌曲'
          : '${_librarySectionLabel(section)}共有 ${tracks.length} 首（最多展示 $limit 首）',
      candidates: candidates,
      data: {
        'section': section,
        'total': tracks.length,
        'tracks': [
          for (final candidate in candidates)
            {
              'track_ref': candidate.reference,
              'title': candidate.track.title,
              'artists': _artists(candidate.track),
              'source': candidate.track.sourceLabel,
            },
        ],
      },
    );
  }

  Future<AgentToolResult> _playLibrary(Map<String, dynamic> args) async {
    final section = _librarySection(_string(args, 'section'));
    final requestedMode = args['mode'];
    if (requestedMode != null) {
      ref.read(playerProvider.notifier).setMode(_playbackMode(requestedMode));
    }
    if (section == 'playlist') {
      final playlistId = _optionalString(args, 'playlist_id');
      final query = _optionalString(args, 'query');
      final notifier = ref.read(libraryProvider.notifier);
      final playlist = playlistId == null
          ? (query == null
                ? null
                : _findLocalPlaylist(query, SourceCode('all')))
          : notifier.byId(playlistId);
      if (playlist == null) {
        throw const AgentToolException('请提供有效的本地歌单名称或 playlist_id');
      }
      final tracks = _dedupe(playlist.tracks);
      if (tracks.isEmpty) throw AgentToolException('歌单「${playlist.title}」没有歌曲');
      await _playQueue(tracks);
      return AgentToolResult(
        message: '已开始播放本地歌单「${playlist.title}」，共 ${tracks.length} 首',
        data: {
          'section': section,
          'playlist_id': playlist.id,
          'track_count': tracks.length,
          if (requestedMode != null) 'mode': _playbackMode(requestedMode).name,
        },
      );
    }
    final tracks = await _libraryTracks(section);
    if (tracks.isEmpty) {
      throw AgentToolException('${_librarySectionLabel(section)}还没有歌曲');
    }
    await ref
        .read(playerProvider.notifier)
        .playCatalogQueue(tracks, offlineOnly: section == 'offline');
    final error = ref.read(playerProvider).playbackError;
    if (error != null) throw AgentToolException(error);
    return AgentToolResult(
      message: '已开始播放${_librarySectionLabel(section)}，共 ${tracks.length} 首',
      data: {
        'section': section,
        'track_count': tracks.length,
        'offline_only': section == 'offline',
        if (requestedMode != null) 'mode': _playbackMode(requestedMode).name,
      },
    );
  }

  Future<AgentToolResult> _importPlaylist(Map<String, dynamic> args) async {
    final input = _string(args, 'input');
    final suppliedSource = _optionalString(args, 'source');
    final source = suppliedSource == null
        ? detectPlaylistSource(input)
        : normalizeAgentSourceCode(suppliedSource);
    if (source == null ||
        !{'kw', 'kg', 'tx', 'wy', 'mg', 'qs'}.contains(source)) {
      throw const AgentToolException(
        '无法识别歌单平台，请提供网易、酷我、酷狗、QQ、咪咕或汽水歌单链接，并可附带 source',
      );
    }
    final scope = _scope('import-playlist');
    try {
      final imported = await ref
          .read(playlistImportServiceProvider)
          .preview(input, source, scope);
      await ref.read(libraryProvider.notifier).importPlaylist(imported);
      await _flushLibrary();
      return AgentToolResult(
        message:
            '已将歌单「${imported.playlist.title}」导入“我的”，共 ${imported.tracks.length} 首歌曲',
        data: {
          'playlist_id': imported.localId,
          'title': imported.playlist.title,
          'source': source,
          'track_count': imported.tracks.length,
        },
      );
    } on FormatException catch (error) {
      throw AgentToolException(error.message);
    } finally {
      scope.cancellation.cancel();
    }
  }

  Future<List<Track>> _libraryTracks(String section) async {
    final tracks = switch (section) {
      'favorites' => _favoriteTracks(),
      'local' => await _localLibraryTracks(),
      'recent' => ref.read(playerProvider).recentTracks,
      'frequent' => ListeningSummary(
        ref.read(listeningHistoryProvider),
        DateTime.now(),
      ).frequent,
      'offline' => await ref.read(offlineTracksProvider.future),
      _ => const <Track>[],
    };
    return _dedupe(tracks);
  }

  List<Track> _favoriteTracks() {
    final player = ref.read(playerProvider);
    return [
      for (final id in player.favorites) ?player.favoriteCatalogTracks[id],
    ];
  }

  Future<List<Track>> _localLibraryTracks() async {
    final notifier = ref.read(localMusicProvider.notifier);
    await notifier.ensureLoaded();
    return [for (final file in ref.read(localMusicProvider).files) file.track];
  }

  String _librarySection(String value) => switch (value.toLowerCase()) {
    'favorites' || 'favorite' || '收藏' || '我的收藏' => 'favorites',
    'local' || '本地' || '本地音乐' => 'local',
    'recent' || '最近' || '最近播放' => 'recent',
    'frequent' || '最常播放' || '最近常听' || '常听' => 'frequent',
    'offline' || '离线' || '离线随身听' => 'offline',
    'playlist' || '歌单' || '本地歌单' => 'playlist',
    'playlists' || '歌单列表' => 'playlists',
    _ => throw AgentToolException('不支持的音乐库分类：$value'),
  };

  String _librarySectionLabel(String section) => switch (section) {
    'favorites' => '收藏',
    'local' => '本地音乐',
    'recent' => '最近播放',
    'frequent' => '最近常听',
    'offline' => '离线随身听',
    'playlist' || 'playlists' => '本地歌单',
    _ => '音乐库',
  };

  Future<AgentToolResult> _playTrack(Map<String, dynamic> args) async {
    final track = _track(args);
    final inserted = await _playSingle(track);
    return AgentToolResult(
      message: inserted ? '已将《${track.title}》插入下一首' : '已开始播放《${track.title}》',
    );
  }

  Future<AgentToolResult> _enqueue(Map<String, dynamic> args) async {
    final track = _track(args);
    if (args['position'] == 'next') {
      ref.read(playerProvider.notifier).playCatalogNext(track);
      return AgentToolResult(message: '已将《${track.title}》加入下一首');
    }
    ref.read(playerProvider.notifier).enqueueCatalogTrack(track);
    return AgentToolResult(message: '已将《${track.title}》加入队列末尾');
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
    final existing = notifier.playlists
        .where(
          (item) => normalizeAgentText(item.title) == normalizeAgentText(title),
        )
        .firstOrNull;
    if (existing != null) {
      return AgentToolResult(
        message: '歌单「$title」已经存在',
        data: {'playlist_id': existing.id, 'created': false},
      );
    }
    if (!notifier.createPlaylist(title)) {
      throw const AgentToolException('歌单创建失败');
    }
    await _flushLibrary();
    final playlist = notifier.playlists
        .where((item) => item.title == title)
        .firstOrNull;
    return AgentToolResult(
      message: '已创建歌单「$title」',
      data: {'playlist_id': playlist?.id, 'created': true},
    );
  }

  Future<AgentToolResult> _addToPlaylist(Map<String, dynamic> args) async {
    final playlistId = _string(args, 'playlist_id');
    final track = _track(args);
    final notifier = ref.read(libraryProvider.notifier);
    final playlist = notifier.playlists
        .where((item) => item.id == playlistId)
        .firstOrNull;
    if (playlist == null) throw const AgentToolException('找不到指定本地歌单');
    final added = notifier.addTrack(playlist.id, track);
    await _flushLibrary();
    return AgentToolResult(
      message: added
          ? '已将《${track.title}》加入「${playlist.title}」'
          : '歌曲已经在「${playlist.title}」中',
      data: {'playlist_id': playlist.id, 'added': added},
    );
  }

  Track _track(Map<String, dynamic> args) {
    final reference = _string(args, 'track_ref');
    final track = _references[reference];
    if (track == null) throw const AgentToolException('歌曲引用已失效，请重新搜索');
    return track;
  }

  List<AgentTrackCandidate> _rememberCandidates(Iterable<Track> tracks) => [
    for (final track in tracks) _remember(track),
  ];

  AgentTrackCandidate _remember(Track track) {
    final reference = 'track-${++_referenceCounter}';
    _references[reference] = track;
    return AgentTrackCandidate(reference: reference, track: track);
  }

  SourceCode _source(Map<String, dynamic> args) {
    final value = _optionalString(args, 'source');
    if (value == null || value.isEmpty) {
      return SourceCode('all');
    }
    final code = normalizeAgentSourceCode(value);
    try {
      return SourceCode(code);
    } on FormatException {
      throw const AgentToolException('音源代码无效');
    }
  }

  List<SourceCode> _catalogSources(SourceCode source) {
    final registry = ref.read(musicPlatformRegistryProvider);
    if (source.value != 'all') {
      if (!registry.isRegistered(source)) {
        throw AgentToolException(
          '指定音源未注册：${source.value}，可用代码为 kw、kg、tx、wy、mg',
        );
      }
      return [source];
    }
    return registry.registeredSources.toList(growable: false);
  }

  bool _matchesSource(Object? value, SourceCode source) {
    if (source.value == 'all') return true;
    if (value is String) return value == source.value;
    if (value is Track) {
      return value.key.sourceCode == source || value.importSource == source;
    }
    return true;
  }

  String _artists(Track track) =>
      track.artists.map((artist) => artist.name).join(' / ');

  String? _shortText(String? value) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return null;
    return text.length <= 160 ? text : '${text.substring(0, 157)}...';
  }

  String _string(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is! String || value.trim().isEmpty || value.length > 160) {
      throw AgentToolException('参数 $key 无效');
    }
    return value.trim();
  }

  String? _optionalString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! String || value.trim().isEmpty || value.length > 160) {
      throw AgentToolException('参数 $key 无效');
    }
    return value.trim();
  }

  bool? _optionalBool(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! bool) throw AgentToolException('参数 $key 无效');
    return value;
  }

  int _limit(Object? value, {required int fallback, required int maximum}) =>
      (value is num ? value.toInt() : fallback).clamp(1, maximum).toInt();

  int _boundedInt(
    Object? value, {
    required int fallback,
    required int minimum,
    required int maximum,
  }) {
    if (value == null) return fallback;
    if (value is! num || !value.isFinite || value != value.round()) {
      throw const AgentToolException('参数必须是整数');
    }
    if (value < minimum || value > maximum) {
      throw AgentToolException('参数必须在 $minimum 到 $maximum 之间');
    }
    return value.toInt();
  }

  RequestScope _scope(String operation) => RequestScope(
    requestId: 'agent-$operation-${DateTime.now().microsecondsSinceEpoch}',
    generation: 0,
    deadline: DateTime.now().toUtc().add(const Duration(seconds: 45)),
    cancellation: CancellationSignal(),
  );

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

String normalizeAgentSourceCode(String value) {
  final normalized = value.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
  return switch (normalized) {
    'all' || '聚合' || '全部' || '所有音源' => 'all',
    'kw' || '酷我' || '酷我音乐' || 'kuwo' => 'kw',
    'kg' || '酷狗' || '酷狗音乐' || 'kugou' => 'kg',
    'tx' || 'qq' || 'qq音乐' || '腾讯' || '腾讯音乐' || 'tencent' => 'tx',
    'wy' ||
    '网易' ||
    '网易云' ||
    '网易云音乐' ||
    'netease' ||
    'neteasecloudmusic' => 'wy',
    'mg' || '咪咕' || '咪咕音乐' || 'migu' => 'mg',
    'qs' || '汽水' || '汽水音乐' || 'qishui' => 'qs',
    _ => value.trim(),
  };
}

final agentToolRegistryProvider = Provider<AgentToolRegistry>(
  (ref) => AgentToolRegistry(ref),
);
