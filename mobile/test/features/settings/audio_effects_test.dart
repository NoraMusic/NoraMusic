import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/features/settings/presentation/audio_effects_page.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';

class FakeEffects implements AudioEffectGateway {
  final calls = <(int?, AudioEffectSettings)>[];
  bool fail = false;
  Completer<AudioEffectCapabilities>? pending;
  AudioEffectCapabilities capabilities = const AudioEffectCapabilities(
    equalizer: true,
    reverb: true,
    balance: true,
    compressor: true,
  );

  @override
  Future<AudioEffectCapabilities> apply(
    int? sessionId,
    AudioEffectSettings settings,
  ) async {
    calls.add((sessionId, settings));
    if (fail) throw StateError('Unavailable');
    return pending?.future ?? capabilities;
  }
}

class FailingPersistence extends LibraryPersistence {
  bool fail = true;
  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    if (fail) throw StateError('Disk full');
    await super.write(key, value);
  }
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pump();
}

void main() {
  test('new audio settings default to high quality', () {
    expect(AudioEffectSettings().quality, AudioQuality.high);
  });

  test('settings validate ranges and round trip without mutable lists', () {
    final bands = List.filled(10, 3);
    final settings = AudioEffectSettings(bands: bands, balance: -0.5);
    bands[0] = 10;
    expect(settings.bands.first, 3);
    expect(
      AudioEffectSettings.fromJson(settings.toJson()).toJson(),
      settings.toJson(),
    );
    expect(() => AudioEffectSettings(bands: [1]), throwsFormatException);
    expect(
      () => AudioEffectSettings(balance: double.nan),
      throwsFormatException,
    );
  });

  test('settings survive actual database reopen', () async {
    final dir = await Directory.systemTemp.createTemp('audio-effects-test');
    final file = File('${dir.path}/settings.sqlite');
    final store = LibraryPersistence(CloudStore(NativeDatabase(file)));
    await store.initialize();
    final settings = AudioEffectSettings(
      quality: AudioQuality.standard,
      bass: true,
      balance: 0.3,
      balanceEnabled: true,
      bands: List.filled(10, -3),
    );
    await store.write(AudioEffectsController.storageKey, settings.toJson());
    await store.store!.close();
    final reopened = LibraryPersistence(CloudStore(NativeDatabase(file)));
    await reopened.initialize();
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(reopened)],
    );
    expect(
      container.read(audioEffectsProvider).settings.toJson(),
      settings.toJson(),
    );
    container.dispose();
    await reopened.store!.close();
    store.dispose();
    reopened.dispose();
    await dir.delete(recursive: true);
  });

  testWidgets('rapid edits coalesce, custom curve survives preset switching', (
    tester,
  ) async {
    final effects = FakeEffects();
    final container = ProviderContainer(
      overrides: [audioEffectGatewayProvider.overrideWithValue(effects)],
    );
    addTearDown(container.dispose);
    final controller = container.read(audioEffectsProvider.notifier);
    controller.setBand(0, 8);
    controller.setBand(1, -5);
    controller.setQuality(AudioQuality.standard);
    await settle(tester);
    expect(effects.calls, hasLength(1));
    expect(effects.calls.last.$2.quality, AudioQuality.standard);
    controller.setPreset('摇滚');
    controller.setPreset('自定义');
    expect(container.read(audioEffectsProvider).settings.bands.take(2), [
      8,
      -5,
    ]);
    await settle(tester);
  });

  testWidgets('save failure and application failure retry latest state', (
    tester,
  ) async {
    final persistence = FailingPersistence();
    final effects = FakeEffects()..fail = true;
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        audioEffectGatewayProvider.overrideWithValue(effects),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(persistence.dispose);
    final controller = container.read(audioEffectsProvider.notifier);
    controller.setDsp(0, true);
    await settle(tester);
    expect(container.read(audioEffectsProvider).saveError, isNotNull);
    expect(container.read(audioEffectsProvider).applyError, isNotNull);
    persistence.fail = false;
    effects.fail = false;
    controller.retry();
    await settle(tester);
    expect(container.read(audioEffectsProvider).saveError, isNull);
    expect(container.read(audioEffectsProvider).applyError, isNull);
    expect(persistence.read(AudioEffectsController.storageKey)!['bass'], true);
  });

  testWidgets(
    'session replacement drops old completion and reapplies latest settings',
    (tester) async {
      final sessions = StreamController<int?>();
      final first = Completer<AudioEffectCapabilities>();
      final effects = FakeEffects()..pending = first;
      final container = ProviderContainer(
        overrides: [
          audioEffectGatewayProvider.overrideWithValue(effects),
          audioEffectSessionProvider.overrideWith((ref) => sessions.stream),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await sessions.close();
      });
      container.listen(audioEffectsProvider, (_, _) {});
      final controller = container.read(audioEffectsProvider.notifier);
      sessions.add(1);
      await tester.pump();
      await settle(tester);
      expect(effects.calls.single.$1, 1);
      controller.setBand(0, 9);
      sessions.add(2);
      await tester.pump();
      await settle(tester);
      effects.pending = null;
      first.complete(const AudioEffectCapabilities());
      await tester.pump();
      await tester.pump();
      expect(effects.calls.last.$1, 2);
      expect(effects.calls.last.$2.bands.first, 9);
      expect(container.read(audioEffectsProvider).capabilities.equalizer, true);
    },
  );

  testWidgets('corrupt settings are not overwritten until explicit reset', (
    tester,
  ) async {
    final persistence = LibraryPersistence();
    await persistence.write(AudioEffectsController.storageKey, {'version': 99});
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        audioEffectGatewayProvider.overrideWithValue(FakeEffects()),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(persistence.dispose);
    final controller = container.read(audioEffectsProvider.notifier);
    expect(container.read(audioEffectsProvider).loadError, true);
    controller.setQuality(AudioQuality.high);
    await settle(tester);
    expect(persistence.read(AudioEffectsController.storageKey), {
      'version': 99,
    });
    controller.reset();
    await settle(tester);
    expect(container.read(audioEffectsProvider).loadError, false);
    expect(persistence.read(AudioEffectsController.storageKey)!['version'], 1);
  });

  for (final width in [320.0, 430.0, 800.0]) {
    for (final dark in [false, true]) {
      testWidgets('effects controls width=$width dark=$dark enlarged text', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final effects = FakeEffects();
        final container = ProviderContainer(
          overrides: [
            audioEffectGatewayProvider.overrideWithValue(effects),
            audioEffectSessionProvider.overrideWith((ref) => Stream.value(42)),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildThemeData(noraLightTokens),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.5)),
                child: child!,
              ),
              home: const AudioEffectsPage(),
            ),
          ),
        );
        await tester.pump();
        await settle(tester);
        await tester.tap(find.text('流畅'));
        await settle(tester);
        expect(
          container.read(audioEffectsProvider).settings.quality,
          AudioQuality.standard,
        );
        await tester.tap(find.text('摇滚'));
        await settle(tester);
        expect(
          container.read(audioEffectsProvider).settings.bands,
          equalizerPresets['摇滚'],
        );
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(find.text('声道平衡'), 200);
        final balanceSwitch = find.descendant(
          of: find
              .ancestor(of: find.text('声道平衡'), matching: find.byType(Row))
              .first,
          matching: find.byType(Switch),
        );
        await tester.ensureVisible(balanceSwitch);
        await settle(tester);
        await tester.tap(balanceSwitch);
        await settle(tester);
        expect(find.byKey(const ValueKey('audio-balance')), findsOneWidget);
        await tester.scrollUntilVisible(find.text('全部重置'), 200);
        await tester.tap(find.text('全部重置'));
        await settle(tester);
        await tester.tap(find.text('重置'));
        await settle(tester);
        expect(container.read(audioEffectsProvider).settings.bass, false);
        expect(
          container.read(audioEffectsProvider).settings.bands,
          List.filled(10, 0),
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('unsupported effects are disabled rather than claiming success', (
    tester,
  ) async {
    final effects = FakeEffects()
      ..capabilities = const AudioEffectCapabilities();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioEffectGatewayProvider.overrideWithValue(effects),
          audioEffectSessionProvider.overrideWith((ref) => Stream.value(42)),
        ],
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const AudioEffectsPage(),
        ),
      ),
    );
    await tester.pump();
    await settle(tester);
    expect(find.text('当前设备不支持十段均衡器'), findsOneWidget);
    for (final widget in tester.widgetList<Switch>(find.byType(Switch))) {
      expect(widget.onChanged, isNull);
    }
  });

  testWidgets(
    'saving never shifts slider geometry and endpoints match +/-12dB',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer(
        overrides: [
          audioEffectGatewayProvider.overrideWithValue(FakeEffects()),
          audioEffectSessionProvider.overrideWith((ref) => Stream.value(42)),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildThemeData(noraLightTokens),
            home: const AudioEffectsPage(),
          ),
        ),
      );
      await tester.pump();
      await settle(tester);
      final band = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == '31 Hz',
      );
      final before = tester.getRect(band);
      await tester.tapAt(before.topCenter + const Offset(0, 1));
      await tester.pump();
      expect(container.read(audioEffectsProvider).settings.bands.first, 12);
      expect(tester.getRect(band), before);
      await settle(tester);
      expect(tester.getRect(band), before);
      await tester.tapAt(before.bottomCenter - const Offset(0, 1));
      await tester.pump();
      expect(container.read(audioEffectsProvider).settings.bands.first, -12);
      await settle(tester);
    },
  );
}
