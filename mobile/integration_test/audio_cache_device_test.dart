import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:path_provider/path_provider.dart';

Uint8List silence() {
  const length = 44100 * 2 * 6;
  final bytes = Uint8List(44 + length);
  final data = ByteData.sublistView(bytes);
  void tag(int offset, String value) =>
      bytes.setRange(offset, offset + value.length, value.codeUnits);
  tag(0, 'RIFF');
  data.setUint32(4, 36 + length, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, 44100, Endian.little);
  data.setUint32(28, 88200, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, length, Endian.little);
  return bytes;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real playback shares transfer, native verification, seek and offline replay',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final root = Directory(
        '${(await getTemporaryDirectory()).path}/NoraMusic/audio-cache',
      );
      await root.create(recursive: true);
      final bytes = silence();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      var requests = 0;
      server.listen((request) async {
        requests++;
        request.response.headers.contentType = ContentType('audio', 'wav');
        request.response.contentLength = bytes.length;
        request.response.add(bytes);
        await request.response.close();
      });
      final key = SongKey(
        sourceCode: SourceCode.kw,
        remoteSongId: 'cache-device-fixture',
      );
      final track = Track(
        key: key,
        title: 'Cache test silence',
        artists: const [ArtistRef.unknown],
        duration: const Duration(seconds: 6),
        sourceLabel: 'kw',
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );
      final cache = AudioFileCache(directory: () async => root);
      final source = cache.source(
        track,
        ResolvedTrackUrl(
          key: key,
          url: 'http://127.0.0.1:${server.port}/fixture.wav',
          quality: '128k',
          platform: SourceCode.kw,
          fromCache: false,
          runtimeGeneration: 1,
        ),
      );
      final player = AudioPlayer();
      AudioCacheLease? lease;
      try {
        await player.setVolume(0);
        final duration = await player
            .setAudioSource(source)
            .timeout(const Duration(seconds: 15));
        expect(duration!.inSeconds, 6);
        unawaited(player.play());
        await player.seek(const Duration(seconds: 3));
        await player.pause();
        for (var i = 0; i < 100 && lease == null; i++) {
          lease = await cache.acquire(track, AudioQuality.standard);
          if (lease == null) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        }
        expect(lease, isNotNull, reason: cache.lastError);
        expect(requests, 1);
        await player.stop();
        await source.close();
        await server.close(force: true);
        expect(await player.setFilePath(lease!.file.path), isNotNull);
        await player.seek(const Duration(seconds: 4));
        expect(player.position.inSeconds, 4);
        await cache.clear();
        expect(await lease.file.exists(), isTrue);
        await player.stop();
        lease.release();
        await cache.trim();
        expect(await lease.file.exists(), isFalse);
      } finally {
        await player.dispose();
        await source.close();
        lease?.release();
        await server.close(force: true);
      }
    },
  );
  testWidgets('native full decode rejects preview and truncated container', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final root = Directory(
      '${(await getTemporaryDirectory()).path}/NoraMusic/audio-cache',
    );
    await root.create(recursive: true);
    final file = File('${root.path}/native-validator-fixture.part');
    try {
      await file.writeAsBytes(silence());
      await validateAndroidAudio(file, const Duration(seconds: 6));
      await expectLater(
        validateAndroidAudio(file, const Duration(seconds: 60)),
        throwsA(isA<PlatformException>()),
      );
      await file.writeAsBytes(silence().sublist(0, 100));
      await expectLater(
        validateAndroidAudio(file, const Duration(seconds: 6)),
        throwsA(isA<PlatformException>()),
      );
    } finally {
      await file.delete();
    }
  });
}
