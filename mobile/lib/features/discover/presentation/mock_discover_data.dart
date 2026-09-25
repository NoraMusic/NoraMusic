import 'package:flutter/material.dart';

/// Presentation-layer mock data for P0-05A UI pages.
/// These lightweight models are replaced by real catalog / playback states in P1.

final class MockTrack {
  const MockTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    required this.source,
    required this.duration,
    required this.coverGradient,
  });

  final String id;
  final String title;
  final String artist;
  final String? album;
  final String source;
  final Duration duration;
  final List<Color> coverGradient;

  String get durationText {
    final total = duration.inSeconds;
    final m = total ~/ 60;
    final s = total % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  String get firstChar => title.characters.isEmpty ? '?' : title.characters.first;
}

final class MockPlaylist {
  const MockPlaylist({
    required this.id,
    required this.title,
    this.description,
    required this.coverGradient,
    required this.playCount,
    required this.source,
    required this.trackIds,
    this.creator,
  });

  final String id;
  final String title;
  final String? description;
  final List<Color> coverGradient;
  final String playCount;
  final String source;
  final List<String> trackIds;
  final String? creator;

  String get firstChar => title.characters.isEmpty ? '?' : title.characters.first;
}

final class MockArtist {
  const MockArtist({
    required this.id,
    required this.name,
    required this.fans,
    required this.trackIds,
    required this.albumIds,
    this.genre = '华语流行',
  });

  final String id;
  final String name;
  final String fans;
  final List<String> trackIds;
  final List<String> albumIds;
  final String genre;

  String get firstChar => name.characters.isEmpty ? '?' : name.characters.first;
}

final class MockAlbum {
  const MockAlbum({
    required this.id,
    required this.title,
    required this.artist,
    required this.year,
    required this.source,
    required this.trackIds,
    required this.coverGradient,
  });

  final String id;
  final String title;
  final String artist;
  final int year;
  final String source;
  final List<String> trackIds;
  final List<Color> coverGradient;

  String get firstChar => title.characters.isEmpty ? '?' : title.characters.first;
}

final class MockChart {
  const MockChart({
    required this.id,
    required this.name,
    required this.update,
    required this.gradient,
    required this.trackIds,
  });

  final String id;
  final String name;
  final String update;
  final List<Color> gradient;
  final List<String> trackIds;
}

final class MockLyricLine {
  const MockLyricLine({required this.seconds, required this.text});

  final int seconds;
  final String text;
}

final class MockCommentReply {
  const MockCommentReply(this.user, this.text, this.time);

  final String user;
  final String text;
  final String time;
}

final class MockComment {
  const MockComment({
    required this.user,
    required this.time,
    required this.likes,
    required this.text,
    this.replies = const [],
  });

  final String user;
  final String time;
  final int likes;
  final String text;
  final List<MockCommentReply> replies;
}

abstract final class MockDiscoverData {
  static const sourceCodes = [
    ('all', '聚合'),
    ('kw', '酷我'),
    ('kg', '酷狗'),
    ('tx', 'QQ'),
    ('wy', '网易'),
    ('mg', '咪咕'),
  ];

  static const categories = [
    ('热门', ''),
    ('流行', '流行|情歌|回忆|R&B|粤语|爱'),
    ('摇滚', '摇滚|乐队'),
    ('电子', '电子|电音|BGM|魔性'),
    ('民谣', '民谣|田园|乡村|校园'),
    ('说唱', '说唱|嘻哈|Rap'),
    ('古风', '古风|国风|诗意|逍遥|酒'),
    ('轻音乐', '轻音乐|纯音乐|学习|工作|白噪音'),
  ];

  static const hotWords = [
    ('周杰伦', false),
    ('告五人', true),
    ('薛之谦', false),
    ('邓紫棋', true),
    ('林俊杰', false),
    ('陈奕迅', true),
    ('毛不易', false),
    ('李荣浩', false),
  ];

  static final tracks = <MockTrack>[
    MockTrack(
      id: 'kw:track-001',
      title: '晴天',
      artist: '周杰伦',
      album: '叶惠美',
      source: 'kw',
      duration: const Duration(minutes: 4, seconds: 29),
      coverGradient: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
    ),
    MockTrack(
      id: 'kw:track-002',
      title: '七里香',
      artist: '周杰伦',
      album: '七里香',
      source: 'kw',
      duration: const Duration(minutes: 4, seconds: 59),
      coverGradient: const [Color(0xFF8B5CF6), Color(0xFFA78BFA)],
    ),
    MockTrack(
      id: 'wy:track-003',
      title: '泡沫',
      artist: '邓紫棋',
      album: 'Xposed',
      source: 'wy',
      duration: const Duration(minutes: 4, seconds: 18),
      coverGradient: const [Color(0xFFEC4899), Color(0xFFF472B6)],
    ),
    MockTrack(
      id: 'wy:track-004',
      title: '光年之外',
      artist: '邓紫棋',
      source: 'wy',
      duration: const Duration(minutes: 3, seconds: 55),
      coverGradient: const [Color(0xFFF59E0B), Color(0xFFF97316)],
    ),
    MockTrack(
      id: 'tx:track-005',
      title: '演员',
      artist: '薛之谦',
      album: '初学者',
      source: 'tx',
      duration: const Duration(minutes: 4, seconds: 20),
      coverGradient: const [Color(0xFF10B981), Color(0xFF34D399)],
    ),
    MockTrack(
      id: 'tx:track-006',
      title: '刚刚好',
      artist: '薛之谦',
      source: 'tx',
      duration: const Duration(minutes: 4, seconds: 5),
      coverGradient: const [Color(0xFF06B6D4), Color(0xFF22D3EE)],
    ),
    MockTrack(
      id: 'mg:track-007',
      title: '消愁',
      artist: '毛不易',
      album: '平凡的一天',
      source: 'mg',
      duration: const Duration(minutes: 4, seconds: 18),
      coverGradient: const [Color(0xFF6366F1), Color(0xFF818CF8)],
    ),
    MockTrack(
      id: 'mg:track-008',
      title: '像我这样的人',
      artist: '毛不易',
      source: 'mg',
      duration: const Duration(minutes: 5, seconds: 15),
      coverGradient: const [Color(0xFF64748B), Color(0xFF334155)],
    ),
    MockTrack(
      id: 'kg:track-009',
      title: '年少有为',
      artist: '李荣浩',
      album: '耳朵',
      source: 'kg',
      duration: const Duration(minutes: 4, seconds: 28),
      coverGradient: const [Color(0xFF1E3A8A), Color(0xFF38BDF8)],
    ),
    MockTrack(
      id: 'kg:track-010',
      title: '不将就',
      artist: '李荣浩',
      source: 'kg',
      duration: const Duration(minutes: 5, seconds: 9),
      coverGradient: const [Color(0xFF0EA5E9), Color(0xFF34D399)],
    ),
    MockTrack(
      id: 'wy:track-011',
      title: '十年',
      artist: '陈奕迅',
      album: '黑·白·灰',
      source: 'wy',
      duration: const Duration(minutes: 3, seconds: 25),
      coverGradient: const [Color(0xFFF472B6), Color(0xFFEF4444)],
    ),
    MockTrack(
      id: 'wy:track-012',
      title: '富士山下',
      artist: '陈奕迅',
      source: 'wy',
      duration: const Duration(minutes: 4, seconds: 19),
      coverGradient: const [Color(0xFF3B82F6), Color(0xFF8B5CF6)],
    ),
    MockTrack(
      id: 'tx:track-013',
      title: '爱人错过',
      artist: '告五人',
      source: 'tx',
      duration: const Duration(minutes: 4, seconds: 55),
      coverGradient: const [Color(0xFF22D3EE), Color(0xFF3B82F6)],
    ),
    MockTrack(
      id: 'tx:track-014',
      title: '唯一',
      artist: '告五人',
      source: 'tx',
      duration: const Duration(minutes: 4, seconds: 14),
      coverGradient: const [Color(0xFFFF6B35), Color(0xFFF7931E)],
    ),
    MockTrack(
      id: 'kw:track-015',
      title: '修炼爱情',
      artist: '林俊杰',
      source: 'kw',
      duration: const Duration(minutes: 4, seconds: 38),
      coverGradient: const [Color(0xFF8B5CF6), Color(0xFFEC4899)],
    ),
    MockTrack(
      id: 'kw:track-016',
      title: '江南',
      artist: '林俊杰',
      source: 'kw',
      duration: const Duration(minutes: 4, seconds: 28),
      coverGradient: const [Color(0xFF10B981), Color(0xFF0EA5E9)],
    ),
    MockTrack(
      id: 'mg:track-017',
      title: '起风了',
      artist: '买辣椒也用券',
      source: 'mg',
      duration: const Duration(minutes: 5, seconds: 13),
      coverGradient: const [Color(0xFF64748B), Color(0xFF94A3B8)],
    ),
    MockTrack(
      id: 'wy:track-018',
      title: '孤勇者',
      artist: '陈奕迅',
      source: 'wy',
      duration: const Duration(minutes: 4, seconds: 16),
      coverGradient: const [Color(0xFFF59E0B), Color(0xFFEF4444)],
    ),
    MockTrack(
      id: 'tx:track-019',
      title: '漠河舞厅',
      artist: '柳爽',
      source: 'tx',
      duration: const Duration(minutes: 5, seconds: 32),
      coverGradient: const [Color(0xFF06B6D4), Color(0xFF3B82F6)],
    ),
    MockTrack(
      id: 'kg:track-020',
      title: '海底',
      artist: '一支榴莲',
      source: 'kg',
      duration: const Duration(minutes: 4, seconds: 16),
      coverGradient: const [Color(0xFF1E3A8A), Color(0xFF22D3EE)],
    ),
  ];

  static final playlists = <MockPlaylist>[
    MockPlaylist(
      id: 'tx:pl-efficiency',
      title: '效率加倍｜学习工作专属轻音乐',
      description: '专注时刻，让轻音乐陪伴你高效完成任务。',
      coverGradient: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
      playCount: '2.1亿',
      source: 'tx',
      trackIds: ['kw:track-001', 'wy:track-003', 'tx:track-005', 'mg:track-007'],
      creator: 'QQ音乐',
    ),
    MockPlaylist(
      id: 'kw:pl-90s',
      title: '90后回忆｜MP3时代的流行歌曲',
      description: '那些年我们用 MP3 反复播放的金曲。',
      coverGradient: const [Color(0xFFF59E0B), Color(0xFFF97316)],
      playCount: '1.5亿',
      source: 'kw',
      trackIds: ['kw:track-001', 'kw:track-002', 'kg:track-009', 'kg:track-010'],
      creator: '酷我音乐',
    ),
    MockPlaylist(
      id: 'wy:pl-gufeng',
      title: '国风热歌来袭｜100首',
      description: '国风、古风、诗意，百首精选。',
      coverGradient: const [Color(0xFF8B5CF6), Color(0xFFA78BFA)],
      playCount: '8900万',
      source: 'wy',
      trackIds: ['wy:track-003', 'wy:track-004', 'wy:track-011', 'wy:track-012'],
      creator: '网易云音乐',
    ),
    MockPlaylist(
      id: 'mg:pl-love',
      title: '爱的故事翻唱｜独家',
      description: '每一首歌都是一段爱情故事。',
      coverGradient: const [Color(0xFFEC4899), Color(0xFFF472B6)],
      playCount: '7600万',
      source: 'mg',
      trackIds: ['mg:track-007', 'mg:track-008', 'tx:track-013', 'tx:track-014'],
      creator: '咪咕音乐',
    ),
    MockPlaylist(
      id: 'tx:pl-edm',
      title: '电子舞曲混音',
      description: '电子、电音、BGM，释放节奏。',
      coverGradient: const [Color(0xFF06B6D4), Color(0xFF22D3EE)],
      playCount: '6500万',
      source: 'tx',
      trackIds: ['tx:track-005', 'tx:track-013', 'tx:track-014', 'kw:track-016'],
    ),
    MockPlaylist(
      id: 'wy:pl-folk',
      title: '民谣小调',
      description: '民谣、田园、乡村、校园。',
      coverGradient: const [Color(0xFFF97316), Color(0xFFFB923C)],
      playCount: '5400万',
      source: 'wy',
      trackIds: ['mg:track-007', 'wy:track-011', 'tx:track-019'],
    ),
    MockPlaylist(
      id: 'kg:pl-rap',
      title: '说唱新声代',
      description: '说唱、嘻哈、Rap，新生代力量。',
      coverGradient: const [Color(0xFF6366F1), Color(0xFF818CF8)],
      playCount: '4300万',
      source: 'kg',
      trackIds: ['kg:track-009', 'kg:track-010', 'kg:track-020'],
    ),
    MockPlaylist(
      id: 'kw:pl-classical-gufeng',
      title: '古风雅韵',
      description: '古风、国风、诗意、逍遥、酒。',
      coverGradient: const [Color(0xFF10B981), Color(0xFF34D399)],
      playCount: '3200万',
      source: 'kw',
      trackIds: ['kw:track-001', 'kw:track-002', 'kw:track-015', 'kw:track-016'],
    ),
  ];

  static final charts = <MockChart>[
    MockChart(
      id: 'tx:chart-soaring',
      name: '飙升榜',
      update: '刚刚更新',
      gradient: const [Color(0xFFFF6B35), Color(0xFFF7931E)],
      trackIds: ['tx:track-013', 'wy:track-018', 'tx:track-019'],
    ),
    MockChart(
      id: 'kw:chart-hot',
      name: '热歌榜',
      update: '更新13首',
      gradient: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
      trackIds: ['kw:track-001', 'wy:track-003', 'tx:track-005'],
    ),
    MockChart(
      id: 'mg:chart-new',
      name: '新歌榜',
      update: '每日更新',
      gradient: const [Color(0xFF10B981), Color(0xFF34D399)],
      trackIds: ['tx:track-014', 'mg:track-017', 'kg:track-020'],
    ),
  ];

  static final artists = <MockArtist>[
    MockArtist(
      id: 'kw:artist-jay',
      name: '周杰伦',
      fans: '3412万',
      trackIds: ['kw:track-001', 'kw:track-002', 'kw:track-015', 'kw:track-016'],
      albumIds: ['kw:album-yehuimei', 'kw:album-qilixiang'],
    ),
    MockArtist(
      id: 'wy:artist-gem',
      name: '邓紫棋',
      fans: '2847万',
      trackIds: ['wy:track-003', 'wy:track-004'],
      albumIds: ['wy:album-xposed'],
    ),
    MockArtist(
      id: 'tx:artist-xuezhiqian',
      name: '薛之谦',
      fans: '2156万',
      trackIds: ['tx:track-005', 'tx:track-006'],
      albumIds: ['tx:album-chuxuezhe'],
    ),
    MockArtist(
      id: 'mg:artist-maobuyi',
      name: '毛不易',
      fans: '1890万',
      trackIds: ['mg:track-007', 'mg:track-008'],
      albumIds: ['mg:album-pingfan'],
    ),
    MockArtist(
      id: 'kg:artist-lironghao',
      name: '李荣浩',
      fans: '1765万',
      trackIds: ['kg:track-009', 'kg:track-010'],
      albumIds: ['kg:album-erduo'],
    ),
  ];

  static final albums = <MockAlbum>[
    MockAlbum(
      id: 'kw:album-yehuimei',
      title: '叶惠美',
      artist: '周杰伦',
      year: 2003,
      source: 'kw',
      trackIds: ['kw:track-001'],
      coverGradient: const [Color(0xFF3B82F6), Color(0xFF1E3A8A)],
    ),
    MockAlbum(
      id: 'kw:album-qilixiang',
      title: '七里香',
      artist: '周杰伦',
      year: 2004,
      source: 'kw',
      trackIds: ['kw:track-002'],
      coverGradient: const [Color(0xFF8B5CF6), Color(0xFFA78BFA)],
    ),
    MockAlbum(
      id: 'wy:album-xposed',
      title: 'Xposed',
      artist: '邓紫棋',
      year: 2012,
      source: 'wy',
      trackIds: ['wy:track-003'],
      coverGradient: const [Color(0xFFEC4899), Color(0xFFF472B6)],
    ),
    MockAlbum(
      id: 'tx:album-chuxuezhe',
      title: '初学者',
      artist: '薛之谦',
      year: 2016,
      source: 'tx',
      trackIds: ['tx:track-005'],
      coverGradient: const [Color(0xFF10B981), Color(0xFF34D399)],
    ),
    MockAlbum(
      id: 'mg:album-pingfan',
      title: '平凡的一天',
      artist: '毛不易',
      year: 2018,
      source: 'mg',
      trackIds: ['mg:track-007'],
      coverGradient: const [Color(0xFF6366F1), Color(0xFF818CF8)],
    ),
    MockAlbum(
      id: 'kg:album-erduo',
      title: '耳朵',
      artist: '李荣浩',
      year: 2018,
      source: 'kg',
      trackIds: ['kg:track-009'],
      coverGradient: const [Color(0xFF1E3A8A), Color(0xFF38BDF8)],
    ),
  ];

  static final lyrics = <MockLyricLine>[
    const MockLyricLine(seconds: 0, text: '作词 : 方文山'),
    const MockLyricLine(seconds: 3, text: '作曲 : 周杰伦'),
    const MockLyricLine(seconds: 6, text: ''),
    const MockLyricLine(seconds: 10, text: '故事的小黄花'),
    const MockLyricLine(seconds: 14, text: '从出生那年就飘着'),
    const MockLyricLine(seconds: 18, text: '童年的荡秋千'),
    const MockLyricLine(seconds: 22, text: '随记忆一直晃到现在'),
    const MockLyricLine(seconds: 26, text: 'Re So So Si Do Si La'),
    const MockLyricLine(seconds: 30, text: 'So La Si Si Si Si La Si La So'),
    const MockLyricLine(seconds: 34, text: '吹着前奏 望着天空'),
    const MockLyricLine(seconds: 38, text: '我想起花瓣试着掉落'),
    const MockLyricLine(seconds: 42, text: '为你翘课的那一天'),
    const MockLyricLine(seconds: 46, text: '花落的那一天'),
    const MockLyricLine(seconds: 50, text: '教室的那一间'),
    const MockLyricLine(seconds: 54, text: '我怎么看不见'),
    const MockLyricLine(seconds: 58, text: '消失的下雨天'),
    const MockLyricLine(seconds: 62, text: '我好想再淋一遍'),
    const MockLyricLine(seconds: 66, text: '没想到 失去的勇气我还留着'),
    const MockLyricLine(seconds: 70, text: '好想再问一遍'),
    const MockLyricLine(seconds: 74, text: '你会等待还是离开'),
    const MockLyricLine(seconds: 78, text: '刮风这天 我试过握着你手'),
    const MockLyricLine(seconds: 82, text: '但偏偏 雨渐渐'),
    const MockLyricLine(seconds: 86, text: '大到我看你不见'),
    const MockLyricLine(seconds: 90, text: '还要多久 我才能在你身边'),
    const MockLyricLine(seconds: 94, text: '等到放晴的那天'),
    const MockLyricLine(seconds: 98, text: '也许我会比较好一点'),
  ];

  static MockTrack? trackById(String id) {
    try {
      return tracks.firstWhere((t) => t.id == id);
    } on StateError {
      return null;
    }
  }

  static MockPlaylist? playlistById(String id) {
    try {
      return playlists.firstWhere((p) => p.id == id);
    } on StateError {
      return null;
    }
  }

  static MockArtist? artistById(String id) {
    try {
      return artists.firstWhere((a) => a.id == id);
    } on StateError {
      return null;
    }
  }

  static MockAlbum? albumById(String id) {
    try {
      return albums.firstWhere((a) => a.id == id);
    } on StateError {
      return null;
    }
  }

  static MockChart? chartById(String id) {
    try {
      return charts.firstWhere((c) => c.id == id);
    } on StateError {
      return null;
    }
  }

  static String sourceName(String code) {
    return sourceCodes
        .firstWhere(
          (s) => s.$1 == code,
          orElse: () => (code, code),
        )
        .$2;
  }

  static bool matchesCategory(MockPlaylist pl, String category) {
    final pattern = categories
        .firstWhere(
          (c) => c.$1 == category,
          orElse: () => ('', ''),
        )
        .$2;
    if (pattern.isEmpty) return true;
    return RegExp(pattern, caseSensitive: false).hasMatch(pl.title);
  }

  static List<MockTrack> tracksByIds(List<String> ids) =>
      ids.map(trackById).whereType<MockTrack>().toList();

  static List<MockAlbum> albumsByArtist(String artistName) =>
      albums.where((a) => a.artist == artistName).toList();

  static List<MockTrack> tracksByArtist(String artistName) =>
      tracks.where((t) => t.artist == artistName).toList();

  static List<MockTrack> searchTracks(String query, {String source = 'all'}) {
    final q = query.toLowerCase();
    var list = tracks.where(
      (t) =>
          t.title.toLowerCase().contains(q) ||
          t.artist.toLowerCase().contains(q) ||
          (t.album?.toLowerCase().contains(q) ?? false),
    );
    if (source != 'all') {
      list = list.where((t) => t.source == source);
    }
    return list.toList();
  }

  static List<MockPlaylist> searchPlaylists(String query, {String source = 'all'}) {
    final q = query.toLowerCase();
    var list = playlists.where((p) => p.title.toLowerCase().contains(q));
    if (source != 'all') {
      list = list.where((p) => p.source == source);
    }
    return list.toList();
  }

  static List<MockArtist> searchArtists(String query, {String source = 'all'}) {
    final q = query.toLowerCase();
    var list = artists.where((a) => a.name.toLowerCase().contains(q));
    if (source != 'all') {
      list = list.where((a) {
        final tracksOfArtist = tracksByArtist(a.name);
        return tracksOfArtist.any((t) => t.source == source);
      });
    }
    return list.toList();
  }

  static List<String> suggestions(String query) {
    final q = query.toLowerCase();
    final set = <String>{};
    set.add('搜索 "$query"');
    for (final t in tracks) {
      if (t.title.toLowerCase().contains(q)) {
        set.add('${t.title} - ${t.artist}');
      } else if (t.artist.toLowerCase().contains(q)) {
        set.add(t.artist);
      }
    }
    for (final a in artists) {
      if (a.name.toLowerCase().contains(q)) set.add(a.name);
    }
    return set.take(7).toList();
  }

  static const commentAvatarGradients = [
    [Color(0xFF3B82F6), Color(0xFF22D3EE)],
    [Color(0xFFF59E0B), Color(0xFFEF4444)],
    [Color(0xFF0EA5E9), Color(0xFF34D399)],
    [Color(0xFFF472B6), Color(0xFFEF4444)],
    [Color(0xFF64748B), Color(0xFF334155)],
    [Color(0xFF1D4ED8), Color(0xFF38BDF8)],
    [Color(0xFF0F766E), Color(0xFF22D3EE)],
    [Color(0xFF92400E), Color(0xFFF59E0B)],
  ];

  static final comments = <MockComment>[
    const MockComment(
      user: '老白',
      time: '2026年8月21日 23:08',
      likes: 389,
      text: '十年后再听,全是青春。',
    ),
    const MockComment(
      user: '风铃',
      time: '2026年8月30日 12:46',
      likes: 276,
      text: '深夜emo必备曲目之一。',
    ),
    const MockComment(
      user: 'Kevin',
      time: '2026年9月2日 09:15',
      likes: 158,
      text: '编曲细节太丰富了,戴耳机细品。',
    ),
    const MockComment(
      user: '西西里',
      time: '2026年9月8日 20:33',
      likes: 433,
      text: '高音部分鸡皮疙瘩都起来了!',
    ),
    const MockComment(
      user: '路人甲',
      time: '2026年9月12日 18:02',
      likes: 517,
      text: '现场版比录音室版还要震撼。',
      replies: [
        MockCommentReply('阿澈', '+1,现场的混响和呼吸感完全不一样。', '2026年9月12日 19:20'),
        MockCommentReply('路人甲', '回复 阿澈:对,尤其是第二段副歌起的时候。', '2026年9月12日 20:01'),
      ],
    ),
    const MockComment(
      user: 'Momo',
      time: '2026年9月15日 22:47',
      likes: 642,
      text: '歌词写的就是我的故事吧。',
      replies: [
        MockCommentReply('深海鱼', '抱抱,有些歌就是写给特定阶段的人的。', '2026年9月16日 08:12'),
      ],
    ),
    const MockComment(
      user: '阿澈',
      time: '2026年9月20日 01:26',
      likes: 856,
      text: '循环了一整晚,根本停不下来。凌晨三点把歌词抄在本子上,抄到一半发现自己在哭。有些歌就是这样,它不认识你,却比谁都懂你。第二天早上室友问我怎么眼睛肿了,我说昨晚听歌听晚了。其实我们都明白,歌里唱的不是故事,是我们自己舍不得删掉的那段日子。晚上再听一遍,还是会红了眼眶,但已经可以笑着听完了。',
    ),
    const MockComment(
      user: '深海鱼',
      time: '2026年9月22日 21:14',
      likes: 1024,
      text: '前奏一响,整个人就安静下来了。记得第一次听到这首歌是在大学的自习室,窗外下着小雨,我把音量调到最小,却还是被副歌击中了。后来毕业、工作、搬家,歌单换了一轮又一轮,只有这首一直留在置顶。今天加班到深夜,在回家的地铁上再次听到它,窗外是流动的灯,耳机里是熟悉的声音,突然就觉得,这一路好像也没有那么难。评论区的大家都还在,好像时间根本没走远。',
      replies: [
        MockCommentReply('阿澈', '同感,我的是高三晚自习的窗外。', '2026年9月22日 21:40'),
        MockCommentReply('Momo', '看到"大家都还在"突然鼻酸。', '2026年9月22日 22:05'),
        MockCommentReply('风铃', '置顶+1,这首歌是我的时间胶囊。', '2026年9月23日 07:58'),
      ],
    ),
  ];
}
