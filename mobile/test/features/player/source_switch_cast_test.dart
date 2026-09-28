import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/cast_repository.dart';
import 'package:noramusic/features/player/application/player_cast.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/sources/application/source_switch_providers.dart';

import '../../support/source_switch_test_support.dart';

class _RejectingCast extends CastRepository {
  int attempts = 0;
  @override
  Future<void> play(
    CastDevice device,
    Uri uri,
    ServiceCall call, {
    String? key,
  }) async {
    attempts++;
    throw const ServiceFailure('DEVICE_REJECTED');
  }
}

void main() {
  late SourceSwitchFixture fixture;
  late ProviderContainer container;
  late ServiceCall call;
  setUp(() {
    fixture = SourceSwitchFixture();
    call = ServiceCall();
    container = ProviderContainer(
      overrides: [
        sourceSwitchCoordinatorProvider.overrideWithValue(fixture.coordinator),
      ],
    );
  });
  tearDown(() {
    call.cancel();
    container.dispose();
    fixture.dispose();
  });

  test(
    'cast forces Qishui matching without changing settings or queue',
    () async {
      final uri = await container.read(castTrackResolverProvider)(
        matchingTrack('qs'),
        call,
      );
      expect(uri.path, '/kw.mp3');
      expect(container.read(settingsProvider).autoSourceSwitchEnabled, isFalse);
      expect(container.read(playerProvider).queue, isEmpty);
    },
  );

  test('cast honors global switching for missing normal tracks', () async {
    await container
        .read(settingsProvider.notifier)
        .setAutoSourceSwitchEnabled(true);
    fixture.runtime.onResolve = (source, _) async {
      if (source.value == 'tx') throw sourceFailure();
    };
    final uri = await container.read(castTrackResolverProvider)(
      matchingTrack('tx'),
      call,
    );
    expect(uri.path, '/kw.mp3');
    expect(fixture.runtime.calls, ['tx', 'kw']);
    expect(container.read(playerProvider).queue, isEmpty);
  });

  test('cancelling cast stops matching without later fallback', () async {
    final started = Completer<void>();
    final pending = Completer<void>();
    fixture.runtime.onResolve = (_, _) async {
      started.complete();
      await pending.future;
    };
    final assertion = expectLater(
      container.read(castTrackResolverProvider)(matchingTrack('qs'), call),
      throwsException,
    );
    await started.future;
    call.cancel();
    await assertion;
    pending.complete();
    await Future<void>.delayed(Duration.zero);
    expect(fixture.catalog.searches, ['kw']);
    expect(fixture.runtime.cancellations.single.isCancelled, isTrue);
  });

  test('device control failure neither switches resources nor advances the phone queue', () async {
    final original = matchingTrack('qs');
    final repository = _RejectingCast();
    addTearDown(repository.dispose);
    container.dispose();
    container = ProviderContainer(
      overrides: [
        sourceSwitchCoordinatorProvider.overrideWithValue(fixture.coordinator),
        castRepositoryProvider.overrideWithValue(repository),
        playerProvider.overrideWithBuild(
          (_, _) => PlayerState(catalogTrack: original),
        ),
      ],
    );
    final subscription = container.listen(playerCastProvider, (_, _) {});
    addTearDown(subscription.close);
    await container
        .read(settingsProvider.notifier)
        .setSkipOnPlaybackFailure(true);
    await container
        .read(playerCastProvider.notifier)
        .play(
          CastDevice(
            'test',
            'Renderer',
            Uri.parse('http://192.168.1.2/control'),
          ),
          original,
        );
    expect(repository.attempts, 1);
    expect(fixture.runtime.calls, ['kw']);
    expect(container.read(playerProvider).catalogTrack!.key, original.key);
    expect(container.read(playerCastProvider).message, contains('投屏操作失败'));
  });
}
