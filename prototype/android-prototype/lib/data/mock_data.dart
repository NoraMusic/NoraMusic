import 'package:flutter/material.dart';

import 'models.dart';
import 'real_data.dart';

const SRC_NAMES = {
  'kw': '酷我',
  'kg': '酷狗',
  'tx': 'QQ',
  'wy': '网易',
  'mg': '咪咕',
  'local': '本地',
};

final SONGS = <Song>[
  Song(
    id: 's01',
    title: '晴天',
    artist: '周杰伦',
    album: '叶惠美',
    duration: 269,
    source: 'wy',
    cover: [hexColor('#3B82F6'), hexColor('#22D3EE')],
  ),
  Song(
    id: 's02',
    title: '夜曲',
    artist: '周杰伦',
    album: '11月的萧邦',
    duration: 226,
    source: 'kw',
    cover: [hexColor('#1E3A8A'), hexColor('#3B82F6')],
  ),
  Song(
    id: 's03',
    title: '起风了',
    artist: '买辣椒也用券',
    album: '起风了',
    duration: 325,
    source: 'wy',
    cover: [hexColor('#0EA5E9'), hexColor('#34D399')],
  ),
  Song(
    id: 's04',
    title: '孤勇者',
    artist: '陈奕迅',
    album: '孤勇者',
    duration: 256,
    source: 'tx',
    cover: [hexColor('#F59E0B'), hexColor('#EF4444')],
  ),
  Song(
    id: 's05',
    title: '如愿',
    artist: '王菲',
    album: '如愿',
    duration: 261,
    source: 'mg',
    cover: [hexColor('#38BDF8'), hexColor('#2563EB')],
  ),
  Song(
    id: 's06',
    title: '花海',
    artist: '周杰伦',
    album: '魔杰座',
    duration: 264,
    source: 'kg',
    cover: [hexColor('#F472B6'), hexColor('#F97316')],
  ),
  Song(
    id: 's07',
    title: '平凡之路',
    artist: '朴树',
    album: '猎户星座',
    duration: 302,
    source: 'wy',
    cover: [hexColor('#64748B'), hexColor('#0EA5E9')],
  ),
  Song(
    id: 's08',
    title: '光年之外',
    artist: '邓紫棋',
    album: '光年之外',
    duration: 235,
    source: 'tx',
    cover: [hexColor('#2563EB'), hexColor('#0EA5E9')],
  ),
  Song(
    id: 's09',
    title: '水星记',
    artist: '郭顶',
    album: '飞行器的执行周期',
    duration: 325,
    source: 'wy',
    cover: [hexColor('#0F766E'), hexColor('#22D3EE')],
  ),
  Song(
    id: 's10',
    title: '红色高跟鞋',
    artist: '蔡健雅',
    album: '若你碰到他',
    duration: 206,
    source: 'kg',
    cover: [hexColor('#EF4444'), hexColor('#F59E0B')],
  ),
  Song(
    id: 's11',
    title: '南山南',
    artist: '马頔',
    album: '孤岛',
    duration: 347,
    source: 'kw',
    cover: [hexColor('#334155'), hexColor('#64748B')],
  ),
  Song(
    id: 's12',
    title: '演员',
    artist: '薛之谦',
    album: '绅士',
    duration: 261,
    source: 'mg',
    cover: [hexColor('#1D4ED8'), hexColor('#38BDF8')],
  ),
  Song(
    id: 's13',
    title: '夜空中最亮的星',
    artist: '逃跑计划',
    album: '世界',
    duration: 252,
    source: 'wy',
    cover: [hexColor('#0C4A6E'), hexColor('#38BDF8')],
  ),
  Song(
    id: 's14',
    title: '小幸运',
    artist: '田馥甄',
    album: '我的少女时代',
    duration: 266,
    source: 'tx',
    cover: [hexColor('#34D399'), hexColor('#0EA5E9')],
  ),
  Song(
    id: 's15',
    title: '斑马,斑马',
    artist: '宋冬野',
    album: '安和桥北',
    duration: 253,
    source: 'kw',
    cover: [hexColor('#92400E'), hexColor('#F59E0B')],
  ),
  Song(
    id: 's16',
    title: '海阔天空',
    artist: 'Beyond',
    album: '乐与怒',
    duration: 326,
    source: 'mg',
    cover: [hexColor('#0EA5E9'), hexColor('#1E40AF')],
  ),
];

final LOCAL_SONGS = <Song>[
  Song(
    id: 'l01',
    title: '菊次郎的夏天',
    artist: '久石让',
    album: '本地文件',
    duration: 189,
    source: 'local',
    cover: [hexColor('#34D399'), hexColor('#0EA5E9')],
  ),
  Song(
    id: 'l02',
    title: 'River Flows',
    artist: 'Yiruma',
    album: '本地文件',
    duration: 198,
    source: 'local',
    cover: [hexColor('#38BDF8'), hexColor('#2563EB')],
  ),
  Song(
    id: 'l03',
    title: '卡农',
    artist: '帕赫贝尔',
    album: '本地文件',
    duration: 305,
    source: 'local',
    cover: [hexColor('#64748B'), hexColor('#334155')],
  ),
  Song(
    id: 'l04',
    title: '天空之城',
    artist: '久石让',
    album: '本地文件',
    duration: 176,
    source: 'local',
    cover: [hexColor('#0EA5E9'), hexColor('#22D3EE')],
  ),
  Song(
    id: 'l05',
    title: '月光',
    artist: '德彪西',
    album: '本地文件',
    duration: 322,
    source: 'local',
    cover: [hexColor('#1E3A8A'), hexColor('#38BDF8')],
  ),
  Song(
    id: 'l06',
    title: 'Spring',
    artist: '久石让',
    album: '本地文件',
    duration: 241,
    source: 'local',
    cover: [hexColor('#059669'), hexColor('#34D399')],
  ),
];

final allSongs = List<Song>.unmodifiable([
  ...SONGS,
  ...REAL_SONGS,
  ...LOCAL_SONGS,
]);
final _songById = {for (final song in allSongs) song.id: song};

// Legacy fixture references are resolved here only; feature state stores source:remoteId.
Song? findSong(String id) {
  if (id.contains(':')) return _songById[id];
  final matches = allSongs.where((s) => s.remoteId == id).toList();
  return matches.length == 1 ? matches.single : null;
}

List<Song> resolveSongs(Iterable<String> ids) =>
    ids.map(findSong).whereType<Song>().toList();

List<String> songIdsOf(Iterable<String> ids) =>
    resolveSongs(ids).map((s) => s.id).toSet().toList();

List<Song> albumTracks(AlbumInfo album) => allSongs
    .where(
      (s) =>
          s.artist == album.artist &&
          s.album == album.name &&
          (album.source.isEmpty || s.source == album.source),
    )
    .toList();

List<AlbumInfo> albumsForArtist(String artist) {
  final albums = <String, AlbumInfo>{};
  for (final song in allSongs.where((s) => s.artist == artist)) {
    final known = ARTIST_ALBUMS.where(
      (a) => a.artist == artist && a.name == song.album,
    );
    final album = AlbumInfo(
      song.album,
      known.isEmpty ? 0 : known.first.year,
      song.cover,
      artist: artist,
      source: song.source,
    );
    albums.putIfAbsent(album.id, () => album);
  }
  return albums.values.toList();
}

List<Playlist> searchPlaylists(
  Iterable<Playlist> playlists,
  String query, {
  String source = 'all',
}) {
  final q = query.trim().toLowerCase();
  return playlists
      .where(
        (p) =>
            (source == 'all' || p.src == source) &&
            (p.name.toLowerCase().contains(q) ||
                p.creator.toLowerCase().contains(q)),
      )
      .toList();
}

// 封面资源:优先 MOCK_COVER_ASSETS 中的真实封面
String? coverAssetOf(Song s) => s.coverAsset ?? MOCK_COVER_ASSETS[s.remoteId];

final PLAYLISTS = <Playlist>[
  Playlist(
    id: 'p1',
    name: '深夜电台|温柔治愈系慢歌',
    plays: '236万',
    cover: [hexColor('#1D4ED8'), hexColor('#22D3EE')],
  ),
  Playlist(
    id: 'p2',
    name: '华语经典|一人一首成名曲',
    plays: '518万',
    cover: [hexColor('#0EA5E9'), hexColor('#34D399')],
  ),
  Playlist(
    id: 'p3',
    name: '学习专注|纯音乐白噪音',
    plays: '189万',
    cover: [hexColor('#334155'), hexColor('#38BDF8')],
  ),
  Playlist(
    id: 'p4',
    name: '运动燃脂|节奏感爆棚电音',
    plays: '402万',
    cover: [hexColor('#F59E0B'), hexColor('#EF4444')],
  ),
];

final CHARTS = <Chart>[
  Chart(
    id: 'c1',
    name: '飙升榜',
    update: '每小时更新',
    grad: [hexColor('#EF4444'), hexColor('#F97316')],
    topIds: ['s04', 's03', 's13'],
  ),
  Chart(
    id: 'c2',
    name: '热歌榜',
    update: '每日更新',
    grad: [hexColor('#2563EB'), hexColor('#22D3EE')],
    topIds: ['s01', 's05', 's08'],
  ),
  Chart(
    id: 'c3',
    name: '新歌榜',
    update: '每日更新',
    grad: [hexColor('#0F766E'), hexColor('#34D399')],
    topIds: ['s09', 's14', 's07'],
  ),
];

final COMMENTS = <Comment>[
  Comment(
    user: '老白',
    time: '2026年8月21日 23:08',
    likes: 389,
    text: '十年后再听,全是青春。',
  ),
  Comment(
    user: '风铃',
    time: '2026年8月30日 12:46',
    likes: 276,
    text: '深夜emo必备曲目之一。',
  ),
  Comment(
    user: 'Kevin',
    time: '2026年9月2日 09:15',
    likes: 158,
    text: '编曲细节太丰富了,戴耳机细品。',
  ),
  Comment(
    user: '西西里',
    time: '2026年9月8日 20:33',
    likes: 433,
    text: '高音部分鸡皮疙瘩都起来了!',
  ),
  Comment(
    user: '路人甲',
    time: '2026年9月12日 18:02',
    likes: 517,
    text: '现场版比录音室版还要震撼。',
    replies: [
      CommentReply('阿澈', '+1,现场的混响和呼吸感完全不一样。', '2026年9月12日 19:20'),
      CommentReply('路人甲', '回复 阿澈:对,尤其是第二段副歌起的时候。', '2026年9月12日 20:01'),
    ],
  ),
  Comment(
    user: 'Momo',
    time: '2026年9月15日 22:47',
    likes: 642,
    text: '歌词写的就是我的故事吧。',
    replies: [CommentReply('深海鱼', '抱抱,有些歌就是写给特定阶段的人的。', '2026年9月16日 08:12')],
  ),
  Comment(
    user: '阿澈',
    time: '2026年9月20日 01:26',
    likes: 856,
    text: '循环了一整晚,根本停不下来。凌晨三点把歌词抄在本子上,抄到一半发现自己在哭。有些歌就是这样,它不认识你,却比谁都懂你。第二天早上室友问我怎么眼睛肿了,我说昨晚听歌听晚了。其实我们都明白,歌里唱的不是故事,是我们自己舍不得删掉的那段日子。晚上再听一遍,还是会红了眼眶,但已经可以笑着听完了。',
  ),
  Comment(
    user: '深海鱼',
    time: '2026年9月22日 21:14',
    likes: 1024,
    text: '前奏一响,整个人就安静下来了。记得第一次听到这首歌是在大学的自习室,窗外下着小雨,我把音量调到最小,却还是被副歌击中了。后来毕业、工作、搬家,歌单换了一轮又一轮,只有这首一直留在置顶。今天加班到深夜,在回家的地铁上再次听到它,窗外是流动的灯,耳机里是熟悉的声音,突然就觉得,这一路好像也没有那么难。评论区的大家都还在,好像时间根本没走远。',
    replies: [
      CommentReply('阿澈', '同感,我的是高三晚自习的窗外。', '2026年9月22日 21:40'),
      CommentReply('Momo', '看到"大家都还在"突然鼻酸。', '2026年9月22日 22:05'),
      CommentReply('风铃', '置顶+1,这首歌是我的时间胶囊。', '2026年9月23日 07:58'),
    ],
  ),
];

final MEMBERS = <Member>[
  Member('乐小星', const Color(0xFF3B82F6), '房主'),
  Member('Echo', const Color(0xFF22D3EE), '管理员'),
  Member('大圣', const Color(0xFFF59E0B), '成员'),
  Member('青柠', const Color(0xFF34D399), '成员'),
  Member('Violet', const Color(0xFFF472B6), '成员'),
  Member('北岛', const Color(0xFF64748B), '成员', online: false),
];

final CHAT = <ChatMsg>[
  ChatMsg('乐小星', '欢迎大家!今晚华语专场', '21:02'),
  ChatMsg('Echo', '这首的前奏绝了', '21:05'),
  ChatMsg('大圣', '点一首海阔天空!', '21:07'),
  ChatMsg('青柠', '已加入队列,下一首就是', '21:07'),
  ChatMsg('北岛', '音量同步好评,太丝滑了', '21:12'),
];

final ROOMS = <Room>[
  Room('深夜华语金曲房', '836254', 5),
  Room('学习自习室·轻音乐', '520131', 3),
  Room('周末嗨歌派对', '775852', 8),
];

final LYRICS = <LyricLine>[
  LyricLine(0, '♪ 前奏 ♪'),
  LyricLine(12, '微风掠过窗台 光影慢慢铺开'),
  LyricLine(24, '耳机里的旋律 陪我走过人海'),
  LyricLine(36, '城市灯火阑珊 心事轻轻摇摆'),
  LyricLine(48, '把烦恼都交给 此刻的节拍'),
  LyricLine(60, '啦啦啦 跟着节奏哼起来'),
  LyricLine(72, '把回忆都装进口袋'),
  LyricLine(84, '明天的路 依旧值得期待'),
  LyricLine(96, '♪ 间奏 ♪'),
  LyricLine(108, '星光落在肩膀 晚风轻轻吹来'),
  LyricLine(120, '把烦恼都交给 此刻的节拍'),
  LyricLine(132, '啦啦啦 一起大声唱出来'),
  LyricLine(144, '♪ 尾奏 ♪'),
];

const ARTIST_NAME = '周杰伦';
const ARTIST_FANS = '1286万';
final ARTIST_ALBUMS = <AlbumInfo>[
  AlbumInfo(
    '叶惠美',
    2003,
    [hexColor('#3B82F6'), hexColor('#22D3EE')],
    artist: '周杰伦',
    source: 'wy',
  ),
  AlbumInfo(
    '11月的萧邦',
    2005,
    [hexColor('#1E3A8A'), hexColor('#3B82F6')],
    artist: '周杰伦',
    source: 'kw',
  ),
  AlbumInfo(
    '魔杰座',
    2008,
    [hexColor('#F472B6'), hexColor('#F97316')],
    artist: '周杰伦',
    source: 'kg',
  ),
  AlbumInfo(
    '范特西',
    2001,
    [hexColor('#0EA5E9'), hexColor('#34D399')],
    artist: '周杰伦',
    source: 'wy',
  ),
];
const EQ_FREQ = [
  '31',
  '62',
  '125',
  '250',
  '500',
  '1k',
  '2k',
  '4k',
  '8k',
  '16k',
];
const EQ_PRESETS = {
  '流行': [2, 4, 6, 4, 0, -2, 0, 2, 4, 5],
  '摇滚': [5, 4, 2, -2, -4, -2, 2, 5, 6, 6],
  '古典': [4, 3, 0, 0, 0, 0, -2, -2, 0, 3],
  '人声': [-2, -4, -2, 2, 5, 6, 5, 3, 1, 0],
  '自定义': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
};

const HOT_WORDS = [
  ('周杰伦', true),
  ('晴天', false),
  ('起风了', true),
  ('陈奕迅', false),
  ('孤勇者', true),
  ('王菲', false),
  ('林俊杰', false),
  ('海阔天空', false),
  ('新歌榜', true),
  ('邓紫棋', false),
];

const SUGGEST = {
  '周': ['周杰伦', '晴天 - 周杰伦', '夜曲 - 周杰伦', '花海 - 周杰伦'],
  '晴天': ['晴天 - 周杰伦', '晴天(Live)'],
  '陈': ['陈奕迅', '孤勇者 - 陈奕迅'],
  '海': ['海阔天空 - Beyond', '花海 - 周杰伦'],
};

const PLU_ORDER = [
  's01',
  's05',
  's03',
  's09',
  's13',
  's07',
  's16',
  's02',
  's06',
  's08',
  's14',
  's04',
  's10',
  's12',
  's11',
  's15',
];
const PLU_DEMO = {
  'm1': PLU_ORDER,
  'm2': ['s02', 's04', 's06', 's10', 's12', 's14'],
  'm3': ['s01', 's03', 's07', 's09', 's13', 's16'],
};

final USER_PL_FALLBACK = <Playlist>[
  Playlist(
    id: 'm1',
    name: '通勤路上',
    count: 42,
    cover: [hexColor('#3B82F6'), hexColor('#22D3EE')],
    desc: '上下班路上听的节奏感歌单,每周手动整理。',
  ),
  Playlist(
    id: 'm2',
    name: '睡前安静听',
    count: 27,
    cover: [hexColor('#1E3A8A'), hexColor('#38BDF8')],
    desc: '低音量、慢节奏,助眠不吵人。',
  ),
  Playlist(
    id: 'm3',
    name: '跑步节奏',
    count: 35,
    cover: [hexColor('#F59E0B'), hexColor('#EF4444')],
    desc: '配速 180 步频专用,鼓点够劲。',
  ),
];

const DISCOVER_CATS = ['热门', '流行', '摇滚', '电子', '民谣', '说唱', '古风', '轻音乐'];

const EMOJIS = [
  '😀',
  '😂',
  '🤣',
  '😊',
  '😍',
  '😘',
  '🥰',
  '😎',
  '🤩',
  '😭',
  '😅',
  '😉',
  '🥳',
  '😴',
  '🤔',
  '😤',
  '😱',
  '🥺',
  '👍',
  '👏',
  '🙏',
  '💪',
  '🎵',
  '🎶',
  '🔥',
  '❤️',
];

const RATE_OPTIONS = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
const MODE_NAMES = ['顺序播放', '随机播放', '单曲循环', '列表循环'];
