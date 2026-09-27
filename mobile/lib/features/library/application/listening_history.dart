import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

String listeningDay(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class ListeningEntry {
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

  factory ListeningEntry.fromJson(Map<String, dynamic> json) => ListeningEntry(
    track: restoreLibraryTrack(Map<String, dynamic>.from(json['track'] as Map)),
    day: json['day'] as String,
    milliseconds: json['milliseconds'] as int,
    plays: json['plays'] as int,
    lastPlayed: DateTime.parse(json['lastPlayed'] as String),
  );

  Map<String, dynamic> toJson() => {
    'track': storeLibraryTrack(track),
    'day': day,
    'milliseconds': milliseconds,
    'plays': plays,
    'lastPlayed': lastPlayed.toUtc().toIso8601String(),
  };
}

/// Measures listening wall time, never media position (seeking and speed).
class ListeningRecorder {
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

  List<ListeningEntry> get entries => List.unmodifiable(_entries.values);

  void update({Track? track, required int session, required bool audible}) {
    sample();
    if (_session != session) {
      _session = session;
      _counted = false;
    }
    _active = audible ? track : null;
    _lastTick = _active == null ? null : elapsed();
  }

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
    // Split a real interval at local midnight, including DST boundaries.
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

final listeningHistoryProvider =
    NotifierProvider<ListeningHistoryNotifier, List<ListeningEntry>>(
      ListeningHistoryNotifier.new,
    );

final listeningElapsedProvider = Provider<Duration Function()>((ref) {
  final clock = Stopwatch()..start();
  ref.onDispose(clock.stop);
  return () => clock.elapsed;
});

class ListeningHistoryNotifier extends Notifier<List<ListeningEntry>> {
  late ListeningRecorder _recorder;
  late LibraryPersistence _persistence;
  int? _session;
  bool _audible = false;
  String? _trackKey;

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

  void update({Track? track, required int session, required bool audible}) {
    final key = track?.key.toString();
    if (_session == session && _audible == audible && _trackKey == key) return;
    _session = session;
    _audible = audible;
    _trackKey = key;
    _recorder.update(track: track, session: session, audible: audible);
    _publish();
  }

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

class ListeningSummary {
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
  int get weekMilliseconds => dailyMilliseconds.fold(0, (a, b) => a + b);
  String? topArtist;
  final playCounts = <String, int>{};
  late final List<Track> frequent;
}

String listeningDuration(int milliseconds) {
  if (milliseconds <= 0) return '0 分钟';
  if (milliseconds < 60000) return '不足 1 分钟';
  if (milliseconds < 3600000) return '${milliseconds ~/ 60000} 分钟';
  return '${(milliseconds / 3600000).toStringAsFixed(1)} 小时';
}
