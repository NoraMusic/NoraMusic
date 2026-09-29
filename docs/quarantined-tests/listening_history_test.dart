import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';

import '../../mobile/test/support/catalog_test_doubles.dart';

void main() {
  final track = fakeTrack();
  var now = DateTime(2026, 9, 27, 12);
  var elapsed = Duration.zero;
  late ListeningRecorder recorder;

  void advance(int seconds) {
    elapsed += Duration(seconds: seconds);
    now = now.add(Duration(seconds: seconds));
  }

  setUp(() {
    now = DateTime(2026, 9, 27, 12);
    elapsed = Duration.zero;
    recorder = ListeningRecorder(now: () => now, elapsed: () => elapsed);
  });

  test('only audible intervals count; pause/resume does not add a play', () {
    recorder.update(track: track, session: 1, audible: false);
    advance(30);
    recorder.update(track: track, session: 1, audible: true);
    advance(10);
    recorder.update(track: track, session: 1, audible: false);
    advance(100);
    recorder.update(track: track, session: 1, audible: true);
    advance(20);
    recorder.sample();
    expect(recorder.entries.single.milliseconds, 30000);
    expect(recorder.entries.single.plays, 1);
    recorder.sample();
    expect(recorder.entries.single.milliseconds, 30000);
    recorder.update(track: track, session: 2, audible: true);
    advance(5);
    recorder.sample();
    expect(recorder.entries.single.plays, 2);
  });

  test('midnight splits time, week boundary excludes previous Sunday', () {
    now = DateTime(2026, 9, 27, 23, 59, 50);
    recorder.update(track: track, session: 1, audible: true);
    advance(30);
    recorder.sample();
    expect(recorder.entries.map((e) => e.milliseconds), [10000, 20000]);
    expect(recorder.entries.map((e) => e.plays), [1, 0]);
    final summary = ListeningSummary(recorder.entries, now);
    expect(summary.todayMilliseconds, 20000);
    expect(summary.weekMilliseconds, 20000);
    expect(summary.dailyMilliseconds, [20000, 0, 0, 0, 0, 0, 0]);
  });

  test('rankings aggregate real sessions and use deterministic recency', () {
    recorder.update(track: track, session: 1, audible: true);
    advance(60);
    recorder.update(
      track: fakeTrack(remoteSongId: '2'),
      session: 2,
      audible: true,
    );
    advance(30);
    recorder.update(track: track, session: 3, audible: true);
    advance(10);
    recorder.sample();
    final summary = ListeningSummary(recorder.entries, now);
    expect(summary.frequent.first.key, track.key);
    expect(summary.playCounts['${track.key}'], 2);
    expect(summary.todayMilliseconds, 100000);
    expect(summary.weekMilliseconds, 100000);
    expect(summary.topArtist, track.artists.first.name);
    expect(listeningDuration(0), '0 分钟');
    expect(listeningDuration(30000), '不足 1 分钟');
    expect(listeningDuration(120000), '2 分钟');
    expect(listeningDuration(5400000), '1.5 小时');
  });

  test(
    'history survives a real database reopen without a running session',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'listening-history-test',
      );
      final file = File('${dir.path}/history.sqlite');
      var persistence = LibraryPersistence(CloudStore(NativeDatabase(file)));
      await persistence.initialize();
      recorder.update(track: track, session: 1, audible: true);
      advance(90);
      recorder.sample();
      await persistence.write('listening-history', {
        'entries': recorder.entries.map((e) => e.toJson()).toList(),
      });
      await persistence.store!.close();
      persistence.dispose();
      persistence = LibraryPersistence(CloudStore(NativeDatabase(file)));
      await persistence.initialize();
      final container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      final restored = container.read(listeningHistoryProvider);
      expect(restored.single.milliseconds, 90000);
      expect(restored.single.plays, 1);
      expect(restored.single.track.key, track.key);
      container.dispose();
      await persistence.flush();
      await persistence.store!.close();
      persistence.dispose();
      await dir.delete(recursive: true);
    },
  );

  testWidgets('empty statistics contain no sample data or fake bars', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(theme: NoraTheme.dark, home: const RecentPage()),
      ),
    );
    expect(find.text('0 分钟'), findsNWidgets(2));
    expect(find.text('暂无'), findsOneWidget);
    expect(find.text('47 分钟'), findsNothing);
    for (var i = 0; i < 7; i++) {
      expect(
        tester.getSize(find.byKey(ValueKey('listening-bar-$i'))).height,
        0,
      );
    }
    await tester.tap(find.text('最常播放'));
    await tester.pump();
    expect(find.text('还没有播放历史'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'real persisted statistics render and frequent tab lists tracks',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final persistence = LibraryPersistence();
      await persistence.write('listening-history', {
        'entries': [
          ListeningEntry(
            track: track,
            day: listeningDay(DateTime.now()),
            milliseconds: 120000,
            plays: 3,
            lastPlayed: DateTime.now(),
          ).toJson(),
        ],
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryPersistenceProvider.overrideWithValue(persistence),
          ],
          child: MaterialApp(theme: NoraTheme.dark, home: const RecentPage()),
        ),
      );
      expect(find.text('2 分钟'), findsNWidgets(2));
      expect(find.text(track.artists.first.name), findsOneWidget);
      await tester.tap(find.text('最常播放'));
      await tester.pump();
      expect(find.text(track.title), findsOneWidget);
      expect(find.text('3 次'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      persistence.dispose();
    },
  );
}
