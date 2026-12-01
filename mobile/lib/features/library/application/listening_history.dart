import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/song_key.dart';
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
  int _revision = 0;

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
      if (available == 0) {
        start = midnight;
        continue;
      }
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
    _revision++;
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
  static const _saveInterval = Duration(seconds: 30);
  static const _transitionDelay = Duration(seconds: 2);

  late ListeningRecorder _recorder;
  late LibraryPersistence _persistence;
  List<ListeningEntry> _remoteEntries = const [];
  String? _remotePartition;
  int _savedRevision = 0;
  int _publishedRevision = 0;
  Timer? _periodic;
  Timer? _transition;
  Future<void>? _saving;
  int? _session;
  bool _audible = false;
  SongKey? _trackKey;

  @override
  List<ListeningEntry> build() {
    _persistence = ref.read(libraryPersistenceProvider);
    final entries = _parseEntries(_persistence.read('listening-history')?['entries']);
    _recorder = ListeningRecorder(
      now: DateTime.now,
      elapsed: ref.read(listeningElapsedProvider),
      entries: entries,
    );
    ref.onDispose(() {
      _periodic?.cancel();
      _transition?.cancel();
      _recorder.sample();
      unawaited(_save().catchError((Object _) {}));
    });
    return entries;
  }

  List<ListeningEntry> _parseEntries(Object? raw) => [
    for (final item in raw as List? ?? const [])
      ListeningEntry.fromJson(Map<String, dynamic>.from(item as Map)),
  ];

  /// Keep the track during buffering so brief stalls do not trigger writes.
  void update({Track? track, required int session, required bool audible}) {
    final key = track?.key;
    final boundary = _session != session || _trackKey != key;
    if (!boundary && _audible == audible) return;
    _session = session;
    _audible = audible;
    _trackKey = key;
    _recorder.update(track: track, session: session, audible: audible);
    _publishIfChanged();
    if (track != null) {
      _periodic ??= Timer.periodic(_saveInterval, (_) => _flushInBackground());
    } else {
      _periodic?.cancel();
      _periodic = null;
    }
    if (boundary && _savedRevision != _recorder._revision) {
      _transition ??= Timer(_transitionDelay, _flushInBackground);
    }
  }

  /// Commit the current partial interval when the app leaves the foreground.
  Future<void> flush() {
    _transition?.cancel();
    _transition = null;
    _recorder.sample();
    _publishIfChanged();
    return _save();
  }

  void _flushInBackground() => unawaited(flush().catchError((Object _) {}));

  void _publishIfChanged() {
    final revision = _recorder._revision;
    if (_publishedRevision == revision) return;
    _publishedRevision = revision;
    _publishCombined();
  }

  void _publishCombined() {
    final entries = <String, ListeningEntry>{};
    for (final entry in [..._recorder.entries, ..._remoteEntries]) {
      final key = '${entry.day}/${entry.track.key}';
      final old = entries[key];
      entries[key] = old == null ? entry : ListeningEntry(
        track: entry.lastPlayed.isAfter(old.lastPlayed) ? entry.track : old.track,
        day: entry.day,
        milliseconds: old.milliseconds + entry.milliseconds,
        plays: old.plays + entry.plays,
        lastPlayed: entry.lastPlayed.isAfter(old.lastPlayed)
            ? entry.lastPlayed : old.lastPlayed,
      );
    }
    state = entries.values.toList();
  }

  // 只保存本机累计值；其它设备的累计值绝不再以本机名义上传。
  Future<void> _save() {
    if (_saving case final saving?) return saving;
    if (_savedRevision == _recorder._revision) return Future.value();
    // Register the in-flight write before the store can notify listeners.
    final completion = Completer<void>();
    _saving = completion.future;
    completion.complete(_writeChanges());
    return completion.future;
  }

  Future<void> _writeChanges() async {
    try {
      while (_savedRevision != _recorder._revision) {
        final revision = _recorder._revision;
        await _persistence.writeConfirmed('listening-history', {
          'entries': _recorder.entries.map((entry) => entry.toJson()).toList(),
        });
        _savedRevision = revision;
      }
    } finally {
      _saving = null;
    }
  }

  /// 恢复当前账号的远端统计缓存，断网重启也可以展示已同步统计。
  Future<void> restoreRemotePartition(String? partition) async {
    final cached = partition == null ? null : _persistence.read(
      'listening-history-remote:${stableId(partition)}',
    );
    _remoteEntries = _parseEntries(cached?['entries']);
    _remotePartition = partition;
    if (ref.mounted) _publishCombined();
  }

  /// 远端统计只参与展示；替换快照保证重复同步不会重复累加。
  Future<void> applyRemoteEntries(
    Iterable<Map<String, dynamic>> rawEntries, {
    required String localDeviceId,
    required String partition,
    VoidCallback? check,
  }) async {
    final entries = <ListeningEntry>[];
    for (final raw in rawEntries) {
      check?.call();
      if (raw['deviceId'] is! String) {
        throw const FormatException('Missing listening device ID');
      }
      if (raw['deviceId'] == localDeviceId) continue;
      entries.add(ListeningEntry.fromJson(raw));
    }
    entries.sort((a, b) {
      final day = a.day.compareTo(b.day);
      return day != 0 ? day : a.track.key.toString().compareTo(b.track.key.toString());
    });
    check?.call();
    final value = {'entries': entries.map((entry) => entry.toJson()).toList()};
    final key = 'listening-history-remote:${stableId(partition)}';
    final changed = jsonEncode(_persistence.read(key)) != jsonEncode(value);
    if (changed) {
      await _persistence.writeConfirmed(
        key,
        value,
        fromSync: true,
        check: check,
      );
    }
    if (!ref.mounted) return;
    check?.call();
    if (!changed && _remotePartition == partition) return;
    _remotePartition = partition;
    _remoteEntries = entries;
    _publishCombined();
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
