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

/// AI 工具执行失败时抛出的异常，[message] 会作为可读错误反馈给模型。
final class AgentToolException implements Exception {
  /// 以面向用户/模型的失败说明创建异常。
  const AgentToolException(this.message);

  final String message;
}

/// AI 助手的工具注册表：维护暴露给模型的工具定义，按名称分发工具调用，
/// 并在会话内缓存曲目/歌单引用（track_ref / playlist_ref）。
final class AgentToolRegistry {
  /// 注入 [Ref]，通过 provider 访问播放器、目录搜索与音乐库等业务层。
  AgentToolRegistry(this.ref);

  final Ref ref;
  final _references = <String, Track>{};
  final _playlistReferences = <String, Playlist>{};
  List<String> _lastPlaylistReferences = const [];
  int _referenceCounter = 0;
  int _playlistReferenceCounter = 0;

  /// 清空会话内登记的曲目/歌单引用与序号计数。
  void clear() {
    _references.clear();
    _playlistReferences.clear();
    _lastPlaylistReferences = const [];
    _referenceCounter = 0;
    _playlistReferenceCounter = 0;
  }

  /// 为兼容旧客户端保留；副作用工具现在自动匹配曲目，不再要求点击候选卡片。
  void selectReference(String reference) {
    // 引用在当前会话内保持有效，但选择引用不再是权限边界。
    if (!_references.containsKey(reference)) return;
  }

  /// 暴露给模型的工具定义列表（function + JSON Schema 形式），
  /// 逐项声明工具能力、参数含义与校验约束。
  List<Map<String, dynamic>> get definitions => const [
    // play_song：按歌名（可加歌手）自动匹配并播放，有当前播放时插入下一首；
    // query 必填，source 为音源代码（默认 all 聚合搜索）。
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
    // play_artist：播放指定歌手的一首歌，优先本地收藏/歌单/最近播放；artist 必填。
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
    // favorite_song：收藏当前播放、track_ref 指向或 query+artist 匹配到的歌曲；
    // 参数可全缺省（此时收藏当前歌曲），已收藏时幂等返回。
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
    // add_current_to_playlist：把当前播放加入本地歌单；playlist_id 精确定位或
    // query 按名称匹配，二者至少提供一个，已存在时幂等。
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
    // play_playlist：播放本地或平台歌单；playlist_ref 引用发现结果的登记表，
    // result_index 取最近一次歌单结果序号，均未提供时按 query 匹配本地或远程歌单。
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
    // set_playback_mode：切换播放模式；mode 必填，枚举 sequence/list_loop/
    // shuffle/single_loop（执行时也兼容中文说法）。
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
    // seek_playback：跳转播放进度；seconds 必填整数（±86400 内），
    // relative=true 时按当前进度前进或后退，否则视为绝对秒数。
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
    // set_volume：设置播放音量；volume 必填，取值 0~1。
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
    // set_sleep_timer：设定 minutes（1~1440 整数）分钟后自动停止播放；
    // clear=true 时取消定时器，二者取其一。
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
    // show_current_lyrics：返回当前歌曲的真实歌词文本；max_chars 限制返回长度
    // （200~8000，默认 4000），超出时截断。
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
    // read_current_lyrics：用已配置的 TTS 朗读当前歌曲真实歌词；max_chars 限制
    // 朗读长度（200~4000），stop=true 时改为停止朗读。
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
    // play_chart：读取平台榜单并以选中榜单歌单入队播放；result_index 选择
    // 第几条榜单（默认 1），可按 query/category 过滤。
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
    // play_category：按 category（必填）读取平台分类推荐歌单并播放选中项；
    // result_index 选择第几条（默认 1）。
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
    // favorite_playlist：把平台歌单整张收藏到本地音乐库；优先 playlist_ref，
    // 其次 result_index，都没有时按 query 远程搜索；已收藏时幂等。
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
    // play_album：查询真实专辑详情并用专辑曲目替换播放队列；query 必填，
    // artist 用于辅助筛选。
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
    // discover_playlists：按 query 搜索或按 category 推荐歌单，返回结果并按
    // 顺序登记 playlist_ref，供后续收藏或播放工具引用。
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
    // find_song_by_lyrics：用歌词原文反查歌曲，query 为歌词片段（必填）；
    // 只在真实歌词中匹配并返回候选，不虚构歌词。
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
    // find_similar_tracks：以当前播放或 track_ref 指向的曲目为基准，按同歌手、
    // 同专辑或本地歌单关联推荐相似歌曲，并在结果中说明依据。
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
    // search_tracks：搜索歌曲仅返回候选（不自动播放）；query 必填，
    // limit 1~8 控制候选数量。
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
    // get_current_playback：无参数，只读返回当前歌曲、播放状态与队列摘要。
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
    // list_playlists：无参数，只读列出本地歌单及各自歌曲数量。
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
    // list_library：只读音乐库指定分区（section 必填：favorites/local/recent/
    // frequent/offline/playlists），limit 1~100 控制返回条数。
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
    // play_library：播放音乐库指定分区（section 必填）；playlist 分区需
    // playlist_id 或 query 定位歌单，mode 可选、播放前先切换播放模式。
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
    // import_playlist：导入支持平台的公开歌单到本地"我的"；input 必填（歌单
    // ID 或分享链接），source 缺省时从链接自动识别平台。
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
    // play_track：直接播放本会话已登记的 track_ref 对应歌曲，无需再次搜索。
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
    // enqueue_track：把 track_ref 歌曲加入播放队列；position 取 end（默认，
    // 队尾）或 next（下一首）。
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
    // pause_playback：无参数，暂停当前播放。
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
    // resume_playback：无参数，继续当前播放。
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
    // next_track：无参数，切换到队列中的下一首。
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
    // previous_track：无参数，切换到队列中的上一首。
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
    // create_playlist：创建本地歌单；title 必填（1~40 字符），同名已存在时幂等。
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
    // add_track_to_playlist：把 track_ref 歌曲加入 playlist_id 指定的本地歌单；
    // 两个参数均必填，已存在时幂等。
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

  /// 工具调用统一入口：按 [name] 分发到对应处理器，并把目录、语音、超时等
  /// 底层异常统一转换为 [AgentToolException] 反馈给模型。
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

  /// play_song 的实现：先本地后远程解析出唯一曲目，当前无播放时直接开播，
  /// 否则插入下一首。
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

  /// play_artist 的实现：优先在收藏、歌单、最近播放、本地音乐中匹配该歌手的
  /// 歌曲，找不到再远程搜索；命中后复用单曲播放逻辑。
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

  /// favorite_song 的实现：按 track_ref、query 匹配或当前播放确定曲目，
  /// 未收藏时切换收藏状态；已收藏时幂等返回不重复写入。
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

  /// add_current_to_playlist 的实现：按 playlist_id 或名称定位本地歌单，
  /// 把当前播放曲目加入后立即持久化。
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

  /// set_playback_mode 的实现：解析模式字符串（兼容中文说法）并写入播放器。
  Future<AgentToolResult> _setPlaybackMode(Map<String, dynamic> args) async {
    final mode = _playbackMode(args['mode']);
    ref.read(playerProvider.notifier).setMode(mode);
    return AgentToolResult(
      message: '已切换为${_playbackModeLabel(mode)}',
      data: {'mode': mode.name},
    );
  }

  /// seek_playback 的实现：校验 seconds 为 -86400~86400 的整数，按绝对或相对
  /// 方式计算目标进度并跳转；返回的秒数以歌曲时长为上限。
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

  /// set_volume 的实现：校验 volume 为 0~1 的有限数并设置到播放器。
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

  /// set_sleep_timer 的实现：clear=true 取消定时器，否则校验 minutes 为
  /// 1~1440 的整数并设置定时停止。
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

  /// show_current_lyrics 的实现：取当前歌词文本，按 max_chars 截断并在结果
  /// 中标记是否发生截断。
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

  /// read_current_lyrics 的实现：stop=true 时停止 TTS 朗读，否则取歌词文本
  /// 交给朗读服务后台播放，不等待朗读完成。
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

  /// play_chart / play_category 的共用实现：[charts] 决定读取榜单还是分类
  /// 推荐，解析出目标歌单后加载曲目并整队列播放。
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

  /// 获取当前曲目的歌词文档：歌词加载中时监听状态直到完成（15 秒超时），
  /// 必要时触发重试；曲目切换或歌词缺失时抛出 [AgentToolException]。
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

  /// 把歌词行拼接为纯文本，跳过空白行。
  String _lyricsPlainText(LyricsDocument lyrics) => lyrics.lines
      .map((line) => line.text.trim())
      .where((line) => line.isNotEmpty)
      .join('\n');

  /// 拼接歌词纯文本并按 [maxChars] 截断，截断时以省略号结尾。
  String _lyricsText(LyricsDocument lyrics, int maxChars) {
    final text = _lyricsPlainText(lyrics);
    if (text.length <= maxChars) return text;
    return '${text.substring(0, maxChars - 1).trimRight()}…';
  }

  /// 把模型传入的模式字符串（英文标识或中文说法）映射为 [PlaybackMode]，
  /// 无法识别时抛出参数错误。
  PlaybackMode _playbackMode(Object? value) => switch (value) {
    'sequence' || '顺序' => PlaybackMode.sequence,
    'list_loop' || 'listLoop' || '列表循环' || '歌单循环' => PlaybackMode.listLoop,
    'shuffle' || 'random' || '随机' => PlaybackMode.shuffle,
    'single_loop' || 'singleLoop' || '单曲循环' => PlaybackMode.singleLoop,
    _ => throw const AgentToolException(
      '播放模式无效，请使用 sequence、list_loop、shuffle 或 single_loop',
    ),
  };

  /// 返回播放模式的中文标签，用于生成给模型的结果消息。
  String _playbackModeLabel(PlaybackMode mode) => switch (mode) {
    PlaybackMode.sequence => '顺序播放',
    PlaybackMode.listLoop => '列表循环',
    PlaybackMode.shuffle => '随机播放',
    PlaybackMode.singleLoop => '单曲循环',
  };

  /// play_playlist 的实现：优先 playlist_ref/result_index 引用，其次本地同名
  /// 歌单，最后远程搜索歌单；加载曲目后整队列播放并报告是否部分成功。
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

  /// favorite_playlist 的实现：解析目标歌单，校验平台标识与曲目能力后整张
  /// 收藏；本地已存在或已收藏时幂等返回。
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

  /// 解析 playlist_ref 或 result_index 参数为会话内已登记的歌单；
  /// 两个参数都未提供时返回 null，引用失效时抛错。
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

  /// play_album 的实现：匹配真实专辑后校验平台详情/曲目能力，分页拉取专辑
  /// 曲目并替换队列播放。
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

  /// discover_playlists 的实现：按 query 搜索或按 category 推荐歌单，按来源
  /// 去重后取前 10 条登记为 playlist_ref，供后续播放/收藏工具引用。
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

  /// 构造返回给模型的单条歌单结果 JSON，携带 playlist_ref 与 result_index
  /// 以便后续工具按引用操作。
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

  /// 在会话内登记歌单并生成递增的 playlist-N 引用键。
  String _rememberPlaylist(Playlist playlist) {
    final reference = 'playlist-${++_playlistReferenceCounter}';
    _playlistReferences[reference] = playlist;
    return reference;
  }

  /// find_song_by_lyrics 的实现：先按歌词片段搜索候选曲目，再并发拉取各自
  /// 真实歌词，筛出包含该片段的曲目作为候选返回。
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
            // 单个平台的歌词接口不可用时，不应掩盖其他曲目的匹配结果。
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

  /// find_similar_tracks 的实现：以当前播放或 track_ref 曲目为基准，先在本地
  /// 找同歌手/同专辑/同歌单关联的曲目，无结果时回退到该歌手的远程搜索；
  /// 每条推荐都附带依据说明。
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
    final localKeys = <SongKey>{};
    for (final track in localTracks) {
      if (track.key == base.key) continue;
      localKeys.add(track.key);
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
        if (localKeys.contains(track.key)) {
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

  /// search_tracks 的实现：搜索曲目、登记会话引用并返回候选列表，不触发播放。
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

  /// 调用目录搜索接口检索曲目（[limit] 为单页条数）；指定音源未注册时直接报错。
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

  /// 调用目录搜索接口检索歌单，固定取 20 条候选。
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

  /// 依次在各已注册音源获取推荐歌单（可按 [category] 过滤）；某音源无推荐
  /// 结果但支持榜单时回退到榜单，单个音源失败不影响其余音源。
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
          // 失败时继续尝试下一个已注册音源。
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

  /// 把 query（可带 artist）解析为唯一曲目：先对本地曲目打分匹配，未命中
  /// 再远程搜索排序；指定歌手却无匹配或全部失败时抛错。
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

  /// 远程按歌手名搜索，返回歌手匹配的第一首曲目；无结果时抛错。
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

  /// 远程搜索歌单，按标题先精确后包含匹配 [query]；要求结果携带真实的平台
  /// 来源与标识，否则无法进行后续收藏或加载。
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

  /// 远程搜索专辑并挑选与 [query] 标题互相包含的匹配项；[artist] 仅用于
  /// 初步筛选候选，无匹配时抛错。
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

  /// 调用目录搜索接口检索专辑；平台不支持或无结果时报错。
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

  /// 在本地歌单中按标题查找：归一化后先精确匹配、再退化为包含匹配；
  /// 结果按 [source] 过滤平台归属。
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

  /// 依次产出各本地曲目来源组（收藏、歌单、最近播放、本地音乐），均按
  /// [source] 过滤；产出顺序即匹配优先级顺序。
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

  /// 汇总所有本地来源曲目并按 key 去重。
  List<Track> _localTracks(SourceCode source) =>
      _dedupe(_localTrackGroups(source).expand((tracks) => tracks));

  /// 按曲目 key 去重，保留首次出现的顺序。
  List<Track> _dedupe(Iterable<Track> tracks) {
    final seen = <String>{};
    return [
      for (final track in tracks)
        if (seen.add(track.key.toString())) track,
    ];
  }

  /// 校验平台来源与歌单曲目能力后，分页加载 [playlist] 的全部曲目。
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

  /// 通用分页加载：最多取 500 首并按 key 去重；某页失败或数据停滞时标记
  /// partial 提前返回，仅在完全无结果时向上抛错。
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
          // 部分平台会在声称还有结果时重复返回同一页；此时停止请求，
          // 避免发起无上限的连续分页请求。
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

  /// 播放单曲：当前无播放时直接开播（播放器报错则抛出），否则插入下一首；
  /// 返回值表示是否走了"插入下一首"分支。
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

  /// 用给定曲目替换播放队列并开播，播放器报错时转为 [AgentToolException]。
  Future<void> _playQueue(List<Track> tracks) async {
    if (tracks.isEmpty) throw const AgentToolException('没有可播放歌曲');
    await ref.read(playerProvider.notifier).playCatalogQueue(tracks);
    final error = ref.read(playerProvider).playbackError;
    if (error != null) throw AgentToolException(error);
  }

  /// 判断歌词文档归一化后是否有任意一行包含 [query]。
  bool _lyricsContain(LyricsDocument? lyrics, String query) {
    if (lyrics == null) return false;
    final wanted = normalizeAgentText(query);
    if (wanted.isEmpty) return false;
    return lyrics.lines.any(
      (line) => normalizeAgentText(line.text).contains(wanted),
    );
  }

  /// 读取当前播放曲目，优先返回目录曲目对象。
  Track? _currentTrack() {
    final state = ref.read(playerProvider);
    return state.catalogTrack ??
        state.currentTrack?.catalogTrack ??
        state.currentTrack?.track;
  }

  /// get_current_playback 的实现：返回当前播放上下文摘要。
  Future<AgentToolResult> _currentPlayback() async {
    final context = currentPlaybackContext();
    final title = context['title'] as String?;
    return AgentToolResult(
      message: title == null ? '当前没有播放歌曲' : '当前播放：$title',
      data: context,
    );
  }

  /// 汇总当前播放状态为 JSON 友好的 Map（是否播放中、曲目信息、队列长度），
  /// 供工具结果及系统上下文复用。
  Map<String, dynamic> currentPlaybackContext() {
    final state = ref.read(playerProvider);
    final track = _currentTrack();
    return {
      'is_playing': state.isPlaying,
      if (track != null) ...{'title': track.title, 'artists': _artists(track)},
      'queue_size': state.queue.length,
    };
  }

  /// list_playlists 的实现：返回本地歌单列表及各自曲目数量。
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

  /// list_library 的实现：归一化 section 后读取对应音乐库分区；歌单分区返回
  /// 歌单列表，其余分区返回按 limit 截取的曲目候选。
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

  /// play_library 的实现：playlist 分区播放指定本地歌单，其余分区整区入队
  /// 播放（offline 分区仅离线可用曲目）；提供 mode 时先切换播放模式。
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

  /// import_playlist 的实现：按 source 或从链接自动识别平台，校验为受支持
  /// 音源后预览并导入到本地音乐库，随后持久化。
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

  /// 按分区读取收藏/本地/最近播放/最近常听/离线曲目并统一去重。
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

  /// 读取收藏的目录曲目列表；收藏 id 已无对应曲目对象时跳过。
  List<Track> _favoriteTracks() {
    final player = ref.read(playerProvider);
    return [
      for (final id in player.favorites) ?player.favoriteCatalogTracks[id],
    ];
  }

  /// 确保本地音乐扫描完成后返回其曲目列表。
  Future<List<Track>> _localLibraryTracks() async {
    final notifier = ref.read(localMusicProvider.notifier);
    await notifier.ensureLoaded();
    return [for (final file in ref.read(localMusicProvider).files) file.track];
  }

  /// 把模型传入的音乐库分区名（英文标识或中文别名）归一化为内部 section 键。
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

  /// 返回音乐库分区的中文标签，用于生成结果消息。
  String _librarySectionLabel(String section) => switch (section) {
    'favorites' => '收藏',
    'local' => '本地音乐',
    'recent' => '最近播放',
    'frequent' => '最近常听',
    'offline' => '离线随身听',
    'playlist' || 'playlists' => '本地歌单',
    _ => '音乐库',
  };

  /// play_track 的实现：按 track_ref 取出会话内登记的曲目并播放或插入下一首。
  Future<AgentToolResult> _playTrack(Map<String, dynamic> args) async {
    final track = _track(args);
    final inserted = await _playSingle(track);
    return AgentToolResult(
      message: inserted ? '已将《${track.title}》插入下一首' : '已开始播放《${track.title}》',
    );
  }

  /// enqueue_track 的实现：position=next 时插入下一首，否则追加到队列末尾。
  Future<AgentToolResult> _enqueue(Map<String, dynamic> args) async {
    final track = _track(args);
    if (args['position'] == 'next') {
      ref.read(playerProvider.notifier).playCatalogNext(track);
      return AgentToolResult(message: '已将《${track.title}》加入下一首');
    }
    ref.read(playerProvider.notifier).enqueueCatalogTrack(track);
    return AgentToolResult(message: '已将《${track.title}》加入队列末尾');
  }

  /// pause_playback 的实现：暂停当前播放。
  Future<AgentToolResult> _pause() async {
    await ref.read(playerProvider.notifier).pause();
    return const AgentToolResult(message: '已暂停播放');
  }

  /// resume_playback 的实现：继续当前播放。
  Future<AgentToolResult> _resume() async {
    await ref.read(playerProvider.notifier).resume();
    return const AgentToolResult(message: '已继续播放');
  }

  /// next_track 的实现：切到队列中的下一首。
  Future<AgentToolResult> _next() async {
    ref.read(playerProvider.notifier).next();
    return const AgentToolResult(message: '已切换到下一首');
  }

  /// previous_track 的实现：切到队列中的上一首。
  Future<AgentToolResult> _previous() async {
    ref.read(playerProvider.notifier).prev();
    return const AgentToolResult(message: '已切换到上一首');
  }

  /// create_playlist 的实现：归一化同名歌单已存在时幂等返回，否则创建并持久化。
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

  /// add_track_to_playlist 的实现：校验歌单存在后加入 track_ref 曲目（幂等）并持久化。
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

  /// 按 track_ref 取回会话内登记的曲目；引用缺失或失效时抛错。
  Track _track(Map<String, dynamic> args) {
    final reference = _string(args, 'track_ref');
    final track = _references[reference];
    if (track == null) throw const AgentToolException('歌曲引用已失效，请重新搜索');
    return track;
  }

  /// 批量登记曲目引用并生成候选卡片列表。
  List<AgentTrackCandidate> _rememberCandidates(Iterable<Track> tracks) => [
    for (final track in tracks) _remember(track),
  ];

  /// 在会话内登记曲目并生成递增的 track-N 引用键。
  AgentTrackCandidate _remember(Track track) {
    final reference = 'track-${++_referenceCounter}';
    _references[reference] = track;
    return AgentTrackCandidate(reference: reference, track: track);
  }

  /// 解析并归一化 source 参数；缺省或为空时使用聚合音源 all。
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

  /// 展开本次操作涉及的音源列表：all 时返回全部已注册音源；指定音源未注册时抛错。
  List<SourceCode> _catalogSources(SourceCode source) {
    final registry = ref.read(musicPlatformRegistryProvider);
    if (source.value != 'all') {
      if (!registry.isRegistered(source)) {
        final available = registry.registeredSources.map((code) => code.value);
        throw AgentToolException(
          '指定音源未注册：${source.value}。可用音源：${available.join('、')}',
        );
      }
      return [source];
    }
    return registry.registeredSources.toList(growable: false);
  }

  /// 判断平台标识（字符串或曲目的 key/importSource）是否属于目标音源；
  /// all 恒匹配，无法识别的类型也放行。
  bool _matchesSource(Object? value, SourceCode source) {
    if (source.value == 'all') return true;
    if (value is String) return value == source.value;
    if (value is Track) {
      return value.key.sourceCode == source || value.importSource == source;
    }
    return true;
  }

  /// 把曲目歌手拼接为 " / " 分隔的展示字符串。
  String _artists(Track track) =>
      track.artists.map((artist) => artist.name).join(' / ');

  /// 把文本裁剪到 160 字符以内供结果 JSON 展示；空白时返回 null。
  String? _shortText(String? value) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return null;
    return text.length <= 160 ? text : '${text.substring(0, 157)}...';
  }

  /// 读取必填字符串参数：非空且不超过 160 字符，否则抛出参数错误。
  String _string(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is! String || value.trim().isEmpty || value.length > 160) {
      throw AgentToolException('参数 $key 无效');
    }
    return value.trim();
  }

  /// 读取可选字符串参数：缺省返回 null，非法值抛参数错误。
  String? _optionalString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! String || value.trim().isEmpty || value.length > 160) {
      throw AgentToolException('参数 $key 无效');
    }
    return value.trim();
  }

  /// 读取可选布尔参数：缺省返回 null，非 bool 抛参数错误。
  bool? _optionalBool(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! bool) throw AgentToolException('参数 $key 无效');
    return value;
  }

  /// 读取 limit 数值并夹取到 1~maximum，非法或缺省时回退 fallback。
  int _limit(Object? value, {required int fallback, required int maximum}) =>
      (value is num ? value.toInt() : fallback).clamp(1, maximum).toInt();

  /// 读取整数参数：缺省返回 fallback，非有限整数或越界时抛参数错误。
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

  /// 为单次目录请求创建带 45 秒截止时间与取消信号的请求作用域。
  RequestScope _scope(String operation) => RequestScope(
    requestId: 'agent-$operation-${DateTime.now().microsecondsSinceEpoch}',
    generation: 0,
    deadline: DateTime.now().toUtc().add(const Duration(seconds: 45)),
    cancellation: CancellationSignal(),
  );

  /// 把音乐库变更刷入持久化存储；10 秒内未完成视为保存失败。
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

/// 把模型给出的音源名称（中英文名、别名、大小写与分隔符变体）归一化为
/// 平台音源代码；无法识别时原样返回去空格后的值。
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

/// 全局共享的 AI 工具注册表 provider。
final agentToolRegistryProvider = Provider<AgentToolRegistry>(
  (ref) => AgentToolRegistry(ref),
);
