import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

/// 把日期归一化为本地时区的 YYYY-MM-DD 天键，用于按天聚合收听记录。
String listeningDay(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

/// 某首歌在某一天的收听汇总：时长、播放次数与最后播放时间。
class ListeningEntry {
  /// 用曲目、天键与统计字段构造收听条目。
  const ListeningEntry({
    required this.track,
    required this.day,
    required this.milliseconds,
    required this.plays,
    required this.lastPlayed,
  });

  final Track track;
  final String day;
  final int milliseconds;
  final int plays;
  final DateTime lastPlayed;

  /// 从持久化 JSON 恢复收听条目（曲目走库内快照的还原逻辑）。
  factory ListeningEntry.fromJson(Map<String, dynamic> json) => ListeningEntry(
    track: restoreLibraryTrack(Map<String, dynamic>.from(json['track'] as Map)),
    day: json['day'] as String,
    milliseconds: json['milliseconds'] as int,
    plays: json['plays'] as int,
    lastPlayed: DateTime.parse(json['lastPlayed'] as String),
  );

  /// 序列化为持久化 JSON；最后播放时间统一转 UTC 存储。
  Map<String, dynamic> toJson() => {
    'track': storeLibraryTrack(track),
    'day': day,
    'milliseconds': milliseconds,
    'plays': plays,
    'lastPlayed': lastPlayed.toUtc().toIso8601String(),
  };
}

/// 统计真实收听的墙钟时间，而非媒体进度（不受拖动进度条和倍速影响）。
class ListeningRecorder {
  /// 注入时钟 [now] 与单调计时 [elapsed]；[entries] 为已持久化的历史条目。
  ListeningRecorder({
    required this.now,
    required this.elapsed,
    List<ListeningEntry> entries = const [],
  }) : _entries = {
         for (final entry in entries) '${entry.day}/${entry.track.key}': entry,
       };

  final DateTime Function() now;
  final Duration Function() elapsed;
  final Map<String, ListeningEntry> _entries;
  Track? _active;
  int? _session;
  bool _counted = false;
  Duration? _lastTick;

  /// 当前所有收听条目的只读快照。
  List<ListeningEntry> get entries => List.unmodifiable(_entries.values);

  /// 切换当前活跃曲目：同一播放会话内首次计入播放次数，静音时停止累计。
  void update({Track? track, required int session, required bool audible}) {
    sample();
    if (_session != session) {
      _session = session;
      _counted = false;
    }
    _active = audible ? track : null;
    _lastTick = _active == null ? null : elapsed();
  }

  /// 采样并累加上次 tick 以来的真实收听时长，按天键写入汇总条目。
  void sample() {
    final track = _active;
    final previous = _lastTick;
    if (track == null || previous == null) return;
    final tick = elapsed();
    _lastTick = tick;
    var remaining = (tick - previous).inMilliseconds;
    if (remaining <= 0) return;
    final end = now().toLocal();
    var start = end.subtract(Duration(milliseconds: remaining));
    // 把跨越本地午夜（含夏令时边界）的真实区间拆到各自的天键里。
    while (remaining > 0) {
      final midnight = DateTime(start.year, start.month, start.day + 1);
      final available = midnight.difference(start).inMilliseconds;
      final amount = remaining < available ? remaining : available;
      final day = listeningDay(start);
      final key = '$day/${track.key}';
      final old = _entries[key];
      final finish = start.add(Duration(milliseconds: amount));
      _entries[key] = ListeningEntry(
        track: track,
        day: day,
        milliseconds: (old?.milliseconds ?? 0) + amount,
        plays: (old?.plays ?? 0) + (_counted ? 0 : 1),
        lastPlayed: finish,
      );
      _counted = true;
      remaining -= amount;
      start = finish;
    }
  }
}

/// 收听历史的全局 provider，供统计页与播放器监听共享。
final listeningHistoryProvider =
    NotifierProvider<ListeningHistoryNotifier, List<ListeningEntry>>(
      ListeningHistoryNotifier.new,
    );

/// 提供单调递增的收听计时时钟：用 Stopwatch 而非墙钟，避免系统时间跳变污染统计。
final listeningElapsedProvider = Provider<Duration Function()>((ref) {
  final clock = Stopwatch()..start();
  ref.onDispose(clock.stop);
  return () => clock.elapsed;
});

/// 收听历史状态控制器：定时采样、发布状态并持久化，负责去抖与退出时落盘。
class ListeningHistoryNotifier extends Notifier<List<ListeningEntry>> {
  late ListeningRecorder _recorder;
  late LibraryPersistence _persistence;
  int? _session;
  bool _audible = false;
  String? _trackKey;

  /// 启动时恢复历史条目，并每 5 秒采样一次；销毁前补采样并落盘，避免丢失尾段时长。
  @override
  List<ListeningEntry> build() {
    _persistence = ref.read(libraryPersistenceProvider);
    final saved = _persistence.read('listening-history');
    final entries = [
      for (final item in saved?['entries'] as List? ?? [])
        ListeningEntry.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    _recorder = ListeningRecorder(
      now: DateTime.now,
      elapsed: ref.read(listeningElapsedProvider),
      entries: entries,
    );
    final timer = Timer.periodic(const Duration(seconds: 5), (_) => _publish());
    ref.onDispose(() {
      timer.cancel();
      _recorder.sample();
      _save();
    });
    return entries;
  }

  /// 转播放器状态：会话、可听状态与曲目键均未变化时直接跳过，避免无谓重绘。
  void update({Track? track, required int session, required bool audible}) {
    final key = track?.key.toString();
    if (_session == session && _audible == audible && _trackKey == key) return;
    _session = session;
    _audible = audible;
    _trackKey = key;
    _recorder.update(track: track, session: session, audible: audible);
    _publish();
  }

  // 采样后若条目内容逐对象相同则不发布新状态，防止每 5 秒无意义重建 UI。
  void _publish() {
    _recorder.sample();
    final entries = _recorder.entries;
    if (entries.length == state.length &&
        List.generate(
          entries.length,
          (i) => identical(entries[i], state[i]),
        ).every((same) => same)) {
      return;
    }
    state = entries;
    _save();
  }

  // 异步落盘且不抛出：收听统计是尽力而为的数据，写失败不应打断播放流程。
  void _save() {
    unawaited(
      _persistence
          .write('listening-history', {
            'entries': _recorder.entries
                .map((entry) => entry.toJson())
                .toList(),
          })
          .catchError((Object _) {}),
    );
  }
}

/// 从收听条目聚合出的统计摘要：今日/本周时长、按天分布、常听歌手与常听歌曲。
class ListeningSummary {
  /// 以 [now] 所在周（周一起算）为窗口聚合全部条目。
  ListeningSummary(List<ListeningEntry> entries, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final monday = DateTime(
      today.year,
      today.month,
      today.day - today.weekday + 1,
    );
    final days = [
      for (var i = 0; i < 7; i++)
        listeningDay(DateTime(monday.year, monday.month, monday.day + i)),
    ];
    final artists = <String, int>{};
    final tracks = <String, Track>{};
    final last = <String, DateTime>{};
    for (final entry in entries) {
      final index = days.indexOf(entry.day);
      if (index >= 0) dailyMilliseconds[index] += entry.milliseconds;
      if (entry.day == listeningDay(today)) {
        todayMilliseconds += entry.milliseconds;
      }
      for (final name in entry.track.artists.map((a) => a.name).toSet()) {
        if (name.trim().isNotEmpty) {
          artists[name] = (artists[name] ?? 0) + entry.milliseconds;
        }
      }
      final key = entry.track.key.toString();
      tracks[key] = entry.track;
      playCounts[key] = (playCounts[key] ?? 0) + entry.plays;
      if (last[key] == null || entry.lastPlayed.isAfter(last[key]!)) {
        last[key] = entry.lastPlayed;
      }
    }
    final rankedArtists = artists.keys.toList()
      ..sort((a, b) {
        final byTime = artists[b]!.compareTo(artists[a]!);
        return byTime == 0 ? a.compareTo(b) : byTime;
      });
    topArtist = rankedArtists.isEmpty ? null : rankedArtists.first;
    frequent = tracks.values.toList()
      ..sort((a, b) {
        final ak = a.key.toString();
        final bk = b.key.toString();
        final byCount = playCounts[bk]!.compareTo(playCounts[ak]!);
        return byCount == 0 ? last[bk]!.compareTo(last[ak]!) : byCount;
      });
  }

  int todayMilliseconds = 0;
  final dailyMilliseconds = List<int>.filled(7, 0);
  /// 本周（周一至周日）累计收听毫秒数。
  int get weekMilliseconds => dailyMilliseconds.fold(0, (a, b) => a + b);
  String? topArtist;
  final playCounts = <String, int>{};
  late final List<Track> frequent;
}

/// 把毫秒数格式化为中文可读时长（分钟/小时），用于统计卡片展示。
String listeningDuration(int milliseconds) {
  if (milliseconds <= 0) return '0 分钟';
  if (milliseconds < 60000) return '不足 1 分钟';
  if (milliseconds < 3600000) return '${milliseconds ~/ 60000} 分钟';
  return '${(milliseconds / 3600000).toStringAsFixed(1)} 小时';
}
