import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/domain/track_transition.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/infrastructure/audio/track_edge_analyzer.dart';
import 'package:path_provider/path_provider.dart';

import '../test/features/player/playback_test_support.dart' show FakeCloud;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('local and complete cache play through both overlap modes', (
    _,
  ) async {
    final documents = Platform.isIOS
        ? await getApplicationSupportDirectory()
        : await getApplicationDocumentsDirectory();
    final imports = await Directory(
      '${documents.path}/NoraMusic/${Platform.isIOS ? 'Imports' : 'imports'}',
    ).create(recursive: true);
    final cacheRoot = await Directory(
      '${(await getTemporaryDirectory()).path}/NoraMusic/audio-cache',
    ).create(recursive: true);
    final fixtures = await imports.createTemp('transition-test-');
    final cacheDirectory = await cacheRoot.createTemp('transition-test-');
    addTearDown(() async {
      await fixtures.delete(recursive: true);
      await cacheDirectory.delete(recursive: true);
    });
    final outgoing = await File('${fixtures.path}/outgoing.wav')
        .writeAsBytes(_tone(330));
    final incoming = await File('${fixtures.path}/incoming.wav')
        .writeAsBytes(_tone(520, silentMilliseconds: 500));
    final a = _track(SourceCode.local, 'outgoing');
    final b = _track(SourceCode.kw, 'incoming');
    final cache = AudioFileCache(
      directory: () async => cacheDirectory,
      // The deterministic PCM fixture is complete before it enters the cache.
      validate: (_, _) async {},
    );
    addTearDown(cache.changes.close);
    final resolved = ResolvedTrackUrl(
      key: b.key,
      url: incoming.uri.toString(),
      quality: '128k',
      platform: SourceCode.kw,
      fromCache: false,
      runtimeGeneration: 0,
    );
    final cached = await cache.cacheFile(b, resolved, canWrite: () => true);
    expect(cached, isNotNull);
    final head = await analyzeTrackEdge(cached!.file.uri, tail: false);
    expect(head, isNotNull);
    expect(head!.take(5), everyElement(lessThan(0.001)));
    expect(head.skip(5).first, greaterThan(0.1));
    cached.release();

    final handler = NoraAudioHandler(manageIosSession: Platform.isIOS)
      ..setTrackFadesEnabled(true)
      ..bindCache(cache, () => true);
    final service = AudioPlaybackService(
      handler,
      _LocalCatalog(),
      resolveLocal: (_) async => outgoing.uri,
    );
    addTearDown(() async {
      service.dispose();
      await handler.dispose();
    });
    await handler.configureSession();
    await service.setVolume(0.2);
    for (final mode in [
      TrackTransitionMode.fixedThreeSeconds,
      TrackTransitionMode.adaptive,
    ]) {
      handler.setTrackTransitionMode(mode);
      final playing = service.playbackStates.firstWhere(
        (state) =>
            state.playing &&
            state.processingState == AudioProcessingState.ready,
      );
      await service.play(a, offlineOnly: true);
      await playing.timeout(const Duration(seconds: 7));
      final preparation = mode == TrackTransitionMode.fixedThreeSeconds
          ? PlaybackPreparation(
              originalTrack: b,
              resourceTrack: b,
              resolvedResource: resolved,
            )
          : (await service.prepareNext(b, offlineOnly: true))!;
      if (mode == TrackTransitionMode.adaptive) {
        expect(preparation.cacheLease, isNotNull);
      }
      addTearDown(preparation.release);
      final operation = handler.operation;
      final requested = Completer<Duration>();
      final switched = Completer<void>();
      await service.prepareTrackTransition(
        preparation,
        stillExpected: () => true,
        requestNext: () {
          requested.complete(service.currentPlaybackState.updatePosition);
          switched.complete(
            service.playPrepared(b, preparation, offlineOnly: true),
          );
        },
      );
      await service.seek(
        Duration(
          milliseconds: mode == TrackTransitionMode.adaptive ? 5900 : 4000,
        ),
      );
      final position = await requested.future.timeout(
        const Duration(seconds: 6),
      );
      await switched.future.timeout(const Duration(seconds: 4));
      expect(
        position.inMilliseconds,
        mode == TrackTransitionMode.fixedThreeSeconds
            ? inInclusiveRange(4500, 5350)
            : inInclusiveRange(6850, 7700),
      );
      expect(service.currentMediaItem?.id, b.key.toString());
      expect(service.currentPlaybackState.playing, isTrue);
      if (Platform.isIOS) {
        // The local lane is still rendering its tail after the cache lane starts.
        final channel = mode == TrackTransitionMode.fixedThreeSeconds
            ? 'noramusic/ios_file_player'
            : 'noramusic/ios_file_player_secondary';
        Future<int?> outgoingPosition() =>
            MethodChannel(channel)
                .invokeMethod<int>('position', {'operation': operation});
        final oldPosition = await outgoingPosition();
        expect(oldPosition, isNotNull);
        await Future<void>.delayed(const Duration(milliseconds: 70));
        expect(await outgoingPosition(), greaterThan(oldPosition!));
      }
      await service.stop();
    }

    final persistence = LibraryPersistence();
    await persistence.writeConfirmed('playback-settings', {
      'crossfade': true,
      'trackTransition': TrackTransitionMode.fixedThreeSeconds.name,
    });
    addTearDown(persistence.dispose);
    final cloud = FakeCloud();
    addTearDown(() async {
      cloud.dispose();
      await cloud.store.close();
    });
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        audioFileCacheProvider.overrideWithValue(cache),
        audioPlaybackServiceProvider.overrideWithValue(service),
        cloudRepositoryProvider.overrideWithValue(cloud),
      ],
    );
    addTearDown(container.dispose);
    handler.setTrackTransitionMode(TrackTransitionMode.fixedThreeSeconds);
    final player = container.read(playerProvider.notifier);
    final autoNext = Completer<void>();
    final subscription = container.listen(playerProvider, (_, state) {
      if (state.catalogTrack?.key == b.key &&
          state.isPlaying &&
          !autoNext.isCompleted) {
        autoNext.complete();
      }
    });
    addTearDown(subscription.close);
    await player.playCatalogQueue([a, b], offlineOnly: true);
    final operation = handler.operation;
    await player.seekPosition(const Duration(seconds: 4));
    await autoNext.future.timeout(const Duration(seconds: 7));
    if (Platform.isIOS) {
      final outgoingPosition = await const MethodChannel(
        'noramusic/ios_file_player',
      ).invokeMethod<int>('position', {'operation': operation});
      expect(outgoingPosition, isNotNull);
    }
    await service.stop();
  }, skip: !Platform.isAndroid && !Platform.isIOS);
}

Track _track(SourceCode source, String name) => Track(
  key: SongKey(sourceCode: source, remoteSongId: name),
  title: name,
  artists: const [ArtistRef.unknown],
  sourceLabel: source.value,
  duration: const Duration(seconds: 8),
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

Uint8List _tone(int frequency, {int silentMilliseconds = 0}) {
  const rate = 16000;
  const dataLength = rate * 8 * 2;
  final wave = ByteData(44 + dataLength);
  void text(int offset, String value) {
    for (var index = 0; index < value.length; index++) {
      wave.setUint8(offset + index, value.codeUnitAt(index));
    }
  }

  text(0, 'RIFF');
  wave.setUint32(4, 36 + dataLength, Endian.little);
  text(8, 'WAVEfmt ');
  wave.setUint32(16, 16, Endian.little);
  wave.setUint16(20, 1, Endian.little);
  wave.setUint16(22, 1, Endian.little);
  wave.setUint32(24, rate, Endian.little);
  wave.setUint32(28, rate * 2, Endian.little);
  wave.setUint16(32, 2, Endian.little);
  wave.setUint16(34, 16, Endian.little);
  text(36, 'data');
  wave.setUint32(40, dataLength, Endian.little);
  for (
    var index = silentMilliseconds * rate ~/ 1000;
    index < dataLength ~/ 2;
    index++
  ) {
    final sample = 16000 * math.sin(2 * math.pi * frequency * index / rate);
    wave.setInt16(44 + index * 2, sample.round(), Endian.little);
  }
  return wave.buffer.asUint8List();
}

final class _LocalCatalog implements MusicCatalogRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
