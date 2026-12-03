import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';

import 'playback_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'iOS resumes an interrupted file at its position and honors pause',
    () async {
      const methods = MethodChannel('noramusic/ios_file_player');
      const fileEvents = EventChannel('noramusic/ios_file_player_events');
      const sessionEvents = EventChannel('noramusic/ios_audio_session');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockStreamHandler(
        fileEvents,
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
      messenger.setMockStreamHandler(
        sessionEvents,
        MockStreamHandler.inline(onListen: (_, _) {}),
      );

      var playCount = 0;
      var revision = 0;
      var operation = 0;
      var position = Duration.zero;
      var playing = false;
      Map<String, Object> snapshot({required bool playing, String? event}) => {
        'operation': operation,
        'revision': ++revision,
        'state': 'ready',
        'playing': playing,
        'position': position.inMicroseconds,
        'duration': const Duration(seconds: 24).inMicroseconds,
        'event': ?event,
      };
      messenger.setMockMethodCallHandler(methods, (call) async {
        if (call.method == 'stop') return null;
        if (call.method == 'speed') return snapshot(playing: playing);
        operation = call.arguments['operation'] as int;
        switch (call.method) {
          case 'play':
            playCount++;
            playing = true;
          case 'seek':
            position = Duration(
              microseconds: call.arguments['position'] as int,
            );
          case 'load':
          case 'pause':
            playing = false;
        }
        return snapshot(playing: playing);
      });

      final directory = await Directory.systemTemp.createTemp(
        'nora-file-recovery-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final audio = await File('${directory.path}/test.wav')
          .writeAsString('audio');
      final handler = NoraAudioHandler(manageIosSession: true);
      addTearDown(handler.dispose);
      await handler.configureSession();
      final now = DateTime.utc(2026);
      final track = Track(
        key: SongKey(sourceCode: SourceCode.local, remoteSongId: 'recovery'),
        title: 'Test track',
        artists: const [ArtistRef.unknown],
        sourceLabel: 'local',
        createdAt: now,
        updatedAt: now,
      );
      await handler.playTrack(track, localUri: audio.uri, generation: 1);
      await handler.playbackState.firstWhere((state) => state.playing);

      Future<void> sendFileState({String? event}) =>
          messenger.handlePlatformMessage(
            fileEvents.name,
            fileEvents.codec.encodeSuccessEnvelope(
              snapshot(playing: playing, event: event),
            ),
            null,
          );
      Future<void> reconfigure(String event) {
        playing = false;
        return sendFileState(event: event);
      }

      final anchor = handler.playbackState.value;
      position = const Duration(milliseconds: 350);
      final appTick = handler.engineEvents.firstWhere(
        (event) => event.state.updatePosition == position,
      );
      await sendFileState();
      expect((await appTick).state.playing, isTrue);
      expect(handler.playbackState.value, same(anchor));

      await handler.localSeek(const Duration(seconds: 1));
      expect(
        handler.playbackState.value.updatePosition,
        const Duration(seconds: 1),
      );
      await handler.setSpeed(1.25);
      expect(handler.playbackState.value.speed, 1.25);

      position = const Duration(milliseconds: 2300);
      final recovered = handler.playbackState.firstWhere(
        (state) => state.playing && state.updatePosition == position,
      );
      await reconfigure('configurationChanged');
      await recovered.timeout(const Duration(seconds: 2));
      expect(playCount, 2);

      await reconfigure('configurationChanged');
      await handler.localPause();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(playCount, 2);
      expect(handler.playbackState.value.playing, isFalse);

      await handler.localPlay();
      await handler.playbackState.firstWhere((state) => state.playing);
      await reconfigure('routeLost');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(playCount, 3);
      expect(handler.playbackState.value.playing, isFalse);
    },
  );

  test(
    'iOS file playback fades at the end using the native position',
    () async {
      const methods = MethodChannel('noramusic/ios_file_player');
      const events = EventChannel('noramusic/ios_file_player_events');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
      addTearDown(() => messenger.setMockStreamHandler(events, null));
      addTearDown(() => messenger.setMockMethodCallHandler(methods, null));

      const duration = Duration(seconds: 1);
      const baseVolume = 0.55;
      final volumeChanges = StreamController<double>.broadcast();
      addTearDown(volumeChanges.close);
      final startVolumes = <double>[];
      var volume = 1.0;
      var positionChecks = 0;
      var revision = 0;
      messenger.setMockMethodCallHandler(methods, (call) async {
        switch (call.method) {
          case 'volume':
            volume = call.arguments['value'] as double;
            volumeChanges.add(volume);
            return null;
          case 'position':
            positionChecks++;
            return (duration - const Duration(milliseconds: 200))
                .inMicroseconds;
          case 'stop':
            return null;
          case 'play':
            startVolumes.add(volume);
        }
        return {
          'operation': call.arguments['operation'],
          'revision': ++revision,
          'state': 'ready',
          'playing': call.method == 'play',
          'position': 0,
          'duration': duration.inMicroseconds,
        };
      });

      final dir = await Directory.systemTemp.createTemp('nora-file-fade-');
      addTearDown(() => dir.delete(recursive: true));
      final file = await File('${dir.path}/test.wav').writeAsString('audio');
      final handler = NoraAudioHandler(manageIosSession: true)
        ..setTrackFadesEnabled(true);
      addTearDown(handler.dispose);
      await handler.setVolume(baseVolume);

      final fading = volumeChanges.stream.firstWhere(
        (value) => value > 0 && value < baseVolume,
      );
      final faded = volumeChanges.stream.firstWhere((value) => value == 0);
      await handler.playTrack(
        song('first', source: SourceCode.local),
        localUri: file.uri,
      );
      await fading.timeout(const Duration(seconds: 3));
      await faded.timeout(const Duration(seconds: 1));
      expect(positionChecks, 1);

      await handler.localStop();
      final restored = volumeChanges.stream.firstWhere(
        (value) => value == baseVolume,
      );
      await handler.playTrack(
        song('second', source: SourceCode.local),
        localUri: file.uri,
        fadeIn: true,
      );
      await restored.timeout(const Duration(seconds: 2));
      expect(startVolumes, [baseVolume, 0]);
    },
  );
}
