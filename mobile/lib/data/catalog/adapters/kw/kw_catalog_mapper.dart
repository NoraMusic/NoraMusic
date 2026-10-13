import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_json.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';

/// 酷我（kw）目录 JSON 映射器：把各接口原始响应转成领域模型，
/// 字段缺失或结构不符即抛 schema 变化。
final class KwCatalogJsonMapper implements KwCatalogMapper {
  /// 构造映射器；clock 可注入便于测试固定 fetchedAt。
  KwCatalogJsonMapper({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  /// 时间源，用于歌单/歌曲条目的创建与更新时间。
  final DateTime Function() _clock;

  /// 构造"酷我数据结构已变化"的不可重试异常。
  static CatalogException schema() => const CatalogException(
    AppError(
      code: ErrorCodes.catalogSchemaChanged,
      message: '酷我返回的数据格式已变化',
      kind: AppErrorKind.validation,
      retryable: false,
    ),
  );

  /// 取响应根节点：非 200 或非 Map 视为 schema 变化；success=false 视为酷我风控拒绝。
  Map<String, dynamic> _root(KwCatalogResponse response) {
    if (response.statusCode != 200) throw schema();
    final body = response.body;
    if (body is! Map<String, dynamic>) throw schema();
    if (body['success'] == false) {
      throw const CatalogException(
        AppError(
          code: ErrorCodes.accessRestricted,
          message: '酷我拒绝了此请求',
          kind: AppErrorKind.permission,
          retryable: false,
        ),
      );
    }
    return body;
  }

  /// 解析计数字段，非非负整数即 schema 变化。
  int _count(Object? value) {
    final n = int.tryParse('$value');
    if (n == null || n < 0) throw schema();
    return n;
  }

  /// 取列表节点，非 List 即 schema 变化。
  List<dynamic> _list(Object? value) {
    if (value is! List) throw schema();
    return value;
  }

  /// 批量映射：逐条转换并按 Track key / 歌单 id 去重，单条失败降为警告；
  /// 全部失败才视为 schema 变化。
  KwPageMapping<T> _map<T>(
    List<dynamic> raw,
    T Function(Map<String, dynamic>) convert, {
    int? total,
  }) {
    final items = <T>[];
    final ids = <Object>{};
    final warnings = <AppError>[];
    for (final item in raw) {
      try {
        if (item is! Map<String, dynamic>) throw schema();
        final mapped = convert(item);
        final id = switch (mapped) {
          Track(:final key) => key,
          Playlist(:final id) => id,
          _ => throw StateError('Unsupported catalog item'),
        };
        if (ids.add(id)) items.add(mapped);
      } on FormatException {
        warnings.add(schema().error);
      } on CatalogException catch (error) {
        warnings.add(error.error);
      }
    }
    if (raw.isNotEmpty && items.isEmpty) throw schema();
    return KwPageMapping(
      items: items,
      providerRawCount: raw.length,
      total: total,
      warnings: warnings,
    );
  }

  /// 酷我曲目搜索：读 TOTAL/SHOW 校验命中数，abslist 为结果列表；TOTAL=0 时容忍缺列表。
  @override
  KwPageMapping<Track> mapSearch(KwCatalogResponse response) {
    final root = _root(response);
    final total = _count(root['TOTAL']);
    if (total > 0 && _count(root['SHOW']) == 0) throw schema();
    final list = root['abslist'] ?? (total == 0 ? const [] : null);
    return _map(_list(list), _track, total: total);
  }

  /// 酷我歌单搜索：与曲目搜索共用 abslist 结构，歌单 id 统一编码为 digest-8 前缀。
  @override
  KwPageMapping<Playlist> mapPlaylistSearch(KwCatalogResponse response) {
    final root = _root(response);
    final total = _count(root['TOTAL']);
    if (total > 0 && _count(root['SHOW']) == 0) throw schema();
    final list = root['abslist'] ?? (total == 0 ? const [] : null);
    return _map(
      _list(list),
      (row) => _playlist(row, id: 'digest-8__${_id(row['playlistid'])}'),
      total: total,
    );
  }

  /// 酷我推荐歌单：code=200 且 data.data 为列表；只接受白名单 digest（5/8/13）再拼出稳定 id。
  @override
  KwPageMapping<Playlist> mapRecommendedPlaylists(KwCatalogResponse response) {
    final root = _root(response);
    if ('${root['code']}' != '200' || root['data'] is! Map<String, dynamic>) {
      throw schema();
    }
    final data = root['data'] as Map<String, dynamic>;
    return _map(_list(data['data']), (item) {
      final digest = kwText(item['digest']);
      if (!{'5', '8', '13'}.contains(digest)) throw schema();
      return _playlist(item, id: 'digest-${digest}__${_id(item['id'])}');
    }, total: _count(data['total']));
  }

  /// 校验歌单详情/曲目接口的公共结构（result=ok、total、musiclist）并返回根节点。
  Map<String, dynamic> _playlistRoot(KwCatalogResponse response) {
    final root = _root(response);
    if (root['result'] != 'ok') throw schema();
    _count(root['total']);
    _list(root['musiclist']);
    return root;
  }

  /// 酷我歌单详情：以根节点字段建歌单，id 固定编码为 digest-8（普通歌单）。
  @override
  Playlist mapPlaylist(KwCatalogResponse response) {
    final root = _playlistRoot(response);
    return _playlist(root, id: 'digest-8__${_id(root['id'])}');
  }

  /// 酷我歌单曲目页：musiclist 逐条映射为 Track，total 提供平台总数。
  @override
  KwPageMapping<Track> mapPlaylistTracks(KwCatalogResponse response) {
    final root = _playlistRoot(response);
    return _map(_list(root['musiclist']), _track, total: _count(root['total']));
  }

  /// 酷我同 ID 查询返回单条 abslist；兼容已有网页详情的 data 对象。
  @override
  Track mapTrack(KwCatalogResponse response) {
    final root = _root(response);
    if (root.containsKey('abslist')) {
      return switch (root['abslist']) {
        [final Map<String, dynamic> row] => _track(row),
        _ => throw schema(),
      };
    }
    if ('${root['code']}' != '200' || root['data'] is! Map<String, dynamic>) {
      throw schema();
    }
    return _track(root['data'] as Map<String, dynamic>);
  }

  /// 歌单行公共映射：名称兼容 name/title，简介把 `<br>` 还原为换行，封面按 `img>pic` 优先级取。
  Playlist _playlist(Map<String, dynamic> row, {required String id}) {
    final title = kwText(row['name'] ?? row['title']);
    if (title.isEmpty) throw schema();
    final now = _clock();
    return Playlist(
      id: id,
      kind: PlaylistKind.publicRecommendation,
      title: title,
      description: kwText(row['info'] ?? row['desc'] ?? row['intro'])
          .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n'),
      coverUrl: CatalogCoverParser.first([
        row['img'],
        row['pic'],
      ], source: SourceCode.kw),
      sourceCode: SourceCode.kw,
      isPublic: true,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// 归一化歌曲 rid：去掉 `MUSIC_` 前缀，必须是正整数数字串，否则 schema 变化。
  String _id(Object? value) {
    final id = kwText(value).replaceFirst(RegExp(r'^MUSIC_'), '');
    if (!RegExp(r'^\d+$').hasMatch(id) || int.tryParse(id) == 0) throw schema();
    return id;
  }

  /// 酷我歌曲行 → Track：字段名大小写混用需多路兼容；N_MINFO/MINFO 是
  /// "bitrate:…,format:…,size:…;" 拼接的音质串，逐段解析出可用品质与大小；
  /// 封面缺失完整 URL 时用 web_albumpic_short 拼酷我图床地址。
  Track _track(Map<String, dynamic> row) {
    final id = _id(
      row['MUSICRID'] ?? row['id'] ?? row['rid'] ?? row['musicrid'],
    );
    final title = kwText(row['SONGNAME'] ?? row['name'] ?? row['NAME']);
    final singer = kwText(row['ARTIST'] ?? row['artist']);
    if (title.isEmpty || singer.isEmpty) throw schema();
    final now = _clock();
    final key = SongKey(sourceCode: SourceCode.kw, remoteSongId: id);
    final album = kwText(row['ALBUM'] ?? row['album']);
    final albumId = kwText(row['ALBUMID'] ?? row['albumid'] ?? row['albumId']);
    final artistId = kwText(row['ARTISTID'] ?? row['artistid']);
    // 榜单的 duration 是榜单统计字段；歌曲总秒数在 song_duration。
    // 搜索/普通歌单继续兼容 DURATION 和 duration。
    final seconds = num.tryParse(
      '${row['song_duration'] ?? row['DURATION'] ?? row['duration']}',
    );
    final qualitys = <Map<String, dynamic>>[];
    final hints = <AudioQuality>{};
    final info = kwText(row['N_MINFO'] ?? row['MINFO'] ?? row['n_minfo']);
    for (final entry in info.split(';')) {
      final parts = <String, String>{};
      for (final field in entry.split(',')) {
        final colon = field.indexOf(':');
        if (colon > 0) {
          parts[field.substring(0, colon)] = field.substring(colon + 1);
        }
      }
      final quality = switch ((parts['bitrate'], parts['format'])) {
        ('128', 'mp3') => ('128k', AudioQuality.standard),
        ('320', 'mp3') => ('320k', AudioQuality.high),
        ('2000', 'flac') => ('flac', AudioQuality.lossless),
        ('4000', 'flac') => ('flac24bit', AudioQuality.hires),
        _ => null,
      };
      if (quality != null && hints.add(quality.$2)) {
        qualitys.add({
          'type': quality.$1,
          if (parts['size'] != null) 'size': parts['size'],
        });
      }
    }
    final short = kwText(
      row['web_albumpic_short'] ??
          row['webAlbumpicShort'] ??
          row['albumpic_short'] ??
          row['albumPic'],
    );
    final image = CatalogCoverParser.first([
      row['albumpic'],
      row['albumPic'],
      row['web_albumpic'],
      row['webAlbumpic'],
      row['pic'],
      row['PIC'],
      row['MUSICPIC'],
      if (short.isNotEmpty) 'https://img1.kuwo.cn/star/albumcover/$short',
    ], source: SourceCode.kw);
    return Track(
      key: key,
      title: title,
      artists: [
        ArtistRef(
          name: singer,
          sourceCode: SourceCode.kw,
          remoteId: RegExp(r'^\d+$').hasMatch(artistId) ? artistId : null,
        ),
      ],
      album: album.isEmpty
          ? null
          : AlbumRef(
              title: album,
              sourceCode: SourceCode.kw,
              remoteId: RegExp(r'^\d+$').hasMatch(albumId) ? albumId : null,
            ),
      duration: seconds != null && seconds.isFinite && seconds >= 0
          ? Duration(milliseconds: (seconds * 1000).round())
          : null,
      coverUrl: image,
      sourceLabel: '酷我',
      qualityHints: hints.toList(),
      providerPayload: ProviderPayload(
        key: key,
        fetchedAt: now,
        completeness: qualitys.isEmpty
            ? PayloadCompleteness.partial
            : PayloadCompleteness.complete,
        musicInfo: {
          'source': 'kw',
          'songmid': id,
          'name': title,
          'singer': singer,
          'meta': {
            'songId': id,
            'albumName': album,
            'albumId': albumId,
            'qualitys': qualitys,
            '_qualitys': {
              for (final quality in qualitys)
                quality['type'] as String: quality,
            },
          },
        },
      ),
      createdAt: now,
      updatedAt: now,
    );
  }

  /// 酷我歌词：lrc 为整段 LRC 文本时走本地解析，否则用 data.lrclist 结构化行
  /// （time 为秒、lineLyric 为文本）；两种来源都按开始时间排序。
  @override
  List<LyricLine> mapLyrics(KwCatalogResponse response) {
    final root = _root(response);
    if (root.containsKey('lrc')) {
      final text = root['lrc'];
      if (text is! String) throw schema();
      return _lrcLines(text);
    }
    final data = root['data'];
    if (data is! Map<String, dynamic>) throw schema();
    final raw = data['lrclist'];
    if (raw == null) return const [];
    if (raw is! List) throw schema();
    final lines = <LyricLine>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) throw schema();
      final seconds = double.tryParse('${item['time']}');
      final text = kwText(item['lineLyric']);
      if (seconds == null || !seconds.isFinite || seconds < 0 || text.isEmpty) {
        continue;
      }
      lines.add(
        LyricLine(
          start: Duration(microseconds: (seconds * 1000000).round()),
          text: text,
        ),
      );
    }
    lines.sort((a, b) => a.start.compareTo(b.start));
    return lines;
  }

  /// 酷我评论：按排序取 hot_comments 或 comments；时间戳为秒级并转本地分钟精度，
  /// 子评论挂到 child_comments；总数优先用平台计数字段。
  @override
  KwCommentsMapping mapComments(
    KwCatalogResponse response, {
    CommentSort sort = CommentSort.hot,
  }) {
    final root = _root(response);
    if ('${root['code']}' != '200') throw schema();
    // 两个评论数组可能同时存在，未请求的排序一侧留空，因此必须按 sort 选择字段。
    final raw = root[sort == CommentSort.hot ? 'hot_comments' : 'comments'];
    if (raw is! List) throw schema();
    final items = <CommentItem>[];
    for (final value in raw) {
      if (value is! Map<String, dynamic>) continue;
      final text = kwText(value['msg']);
      final user = kwText(value['u_name']);
      if (text.isEmpty || user.isEmpty) continue;
      final timestamp = int.tryParse('${value['time']}');
      items.add(
        CommentItem(
          id: kwText(value['id']),
          userName: user,
          text: text,
          time: timestamp == null
              ? ''
              : DateTime.fromMillisecondsSinceEpoch(
                  timestamp * 1000,
                  isUtc: true,
                ).toLocal().toString().substring(0, 16),
          likes: int.tryParse('${value['like_num']}') ?? 0,
          replies: _replies(value['child_comments']),
        ),
      );
    }
    if (raw.isNotEmpty && items.isEmpty) throw schema();
    final total = _count(
      root['comments_counts'] ?? root['hot_comments_counts'] ?? items.length,
    );
    return KwCommentsMapping(items: items, total: total);
  }

  /// 解析酷我 lrcx 风格 LRC：支持 [offset:] 全局偏移、一行多时间标签与
  /// <-x,y> 逐字时间戳剔除；时间戳必须位于行首，秒数合法（<60），
  /// 非空文本却解析不出任何行时视为 schema 变化。
  List<LyricLine> _lrcLines(String text) {
    final timestamp = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
    final wordTiming = RegExp(r'<-?\d+,-?\d+(?:,-?\d+)?>');
    final offsetMatch = RegExp(r'\[offset:([+-]?\d+)\]').firstMatch(text);
    final offset = int.tryParse(offsetMatch?.group(1) ?? '') ?? 0;
    final lines = <LyricLine>[];
    for (final row in text.split(RegExp(r'\r?\n'))) {
      final times = timestamp.allMatches(row).toList();
      if (times.isEmpty || times.first.start != 0) continue;
      final content = kwText(
        row.substring(times.last.end).replaceAll(wordTiming, ''),
      );
      if (content.isEmpty) continue;
      for (final time in times) {
        final seconds = int.parse(time[2]!);
        if (seconds >= 60) throw schema();
        final milliseconds =
            (int.parse(time[1]!) * 60 + seconds) * 1000 +
            int.parse((time[3] ?? '').padRight(3, '0')) +
            offset;
        lines.add(
          LyricLine(
            start: Duration(milliseconds: milliseconds < 0 ? 0 : milliseconds),
            text: content,
          ),
        );
      }
    }
    if (text.trim().isNotEmpty && lines.isEmpty) throw schema();
    lines.sort((a, b) => a.start.compareTo(b.start));
    return lines;
  }

  /// 映射子评论列表：缺文本或用户名的条目直接跳过（回复不提供时间字段）。
  List<CommentReply> _replies(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final value in raw)
        if (value is Map<String, dynamic> &&
            kwText(value['msg']).isNotEmpty &&
            kwText(value['u_name']).isNotEmpty)
          CommentReply(
            id: kwText(value['id']),
            userName: kwText(value['u_name']),
            text: kwText(value['msg']),
            time: '',
            likes: int.tryParse('${value['like_num']}') ?? 0,
          ),
    ];
  }
}
