import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/app/app.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/domain/track_transition.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/features/player/presentation/player_bottom_controls.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/features/settings/application/cache_storage.dart';
import 'package:noramusic/features/settings/presentation/permission_onboarding.dart';
import 'package:noramusic/features/settings/presentation/remaining_pages.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_page.dart';
import 'package:noramusic/features/settings/presentation/settings_search_page.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/settings/presentation/theme_about_pages.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

class _TestPlayer extends PlayerNotifier {
  @override
  PlayerState build() => PlayerState(
    currentTrack: PlaybackQueueItem(
      track: Track(
        key: SongKey(sourceCode: SourceCode.local, remoteSongId: 'test-track'),
        title: '测试歌曲',
        artists: const [ArtistRef(name: '测试歌手')],
        sourceLabel: '本地',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    ),
  );
}

Widget _wrap({
  required bool dark,
  double textScale = 1.0,
  GoRouter? router,
  LibraryPersistence? persistence,
}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  final theme = ThemeData(brightness: tokens.brightness, extensions: [tokens]);
  Widget applyTextScale(BuildContext context, Widget? child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: router != null,
    ),
    child: child!,
  );

  return ProviderScope(
    overrides: [
      if (router != null) playerProvider.overrideWith(_TestPlayer.new),
      if (persistence != null)
        libraryPersistenceProvider.overrideWithValue(persistence),
    ],
    child: router == null
        ? MaterialApp(
            theme: theme,
            builder: applyTextScale,
            home: const SettingsPage(),
          )
        : MaterialApp.router(
            theme: theme,
            builder: applyTextScale,
            routerConfig: router,
          ),
  );
}

void main() {
  test('iOS settings search exposes quality and track fades', () {
    expect(
      searchSettings('最高音质', onIOS: true).single.route,
      '/settings/effects',
    );
    expect(searchSettings('淡入淡出', onIOS: true).single.route, '/settings');
    expect(searchSettings('智能过渡', onIOS: true).single.route, '/settings');
  });

  for (final (size, dark) in [
    (const Size(375, 667), false),
    (const Size(667, 375), true),
  ]) {
    testWidgets('switches between listening modes on ${size.width}px', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      await tester.pumpWidget(
        _wrap(dark: dark, textScale: 1.65, persistence: persistence),
      );
      final row = find.widgetWithText(EntryRow, '自动切歌过渡');
      await Scrollable.ensureVisible(tester.element(row), alignment: 0.4);
      await tester.pumpAndSettle();

      for (final (label, mode) in [
        ('智能过渡', TrackTransitionMode.adaptive),
        ('固定 3 秒交叉淡化', TrackTransitionMode.fixedThreeSeconds),
      ]) {
        await tester.tap(row);
        await tester.pumpAndSettle();
        final option = find.widgetWithText(ListTile, label);
        await Scrollable.ensureVisible(tester.element(option), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: row, matching: find.text(label)),
          findsOneWidget,
        );
        expect(
          persistence.read('playback-settings')?['trackTransition'],
          mode.name,
        );
        expect(tester.takeException(), isNull);
      }
    });
  }

  for (final dark in [false, true]) {
    testWidgets('cache watermarks remain readable at large text (dark=$dark)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final tokens = dark ? noraDarkTokens : noraLightTokens;
      final audio = AudioFileCache(
        directory: () async => throw StateError('Unused audio directory'),
      );
      addTearDown(audio.changes.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioFileCacheProvider.overrideWithValue(audio),
            audioCacheUsageProvider.overrideWith((_) => Stream.value(0)),
            cacheUsageProvider.overrideWith(
              (_) => Stream.value(CacheUsage(0, cacheLimits['4GB']!)),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: const StoragePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final hint = find.textContaining('90% 时，通常回收到 75%');
      await tester.ensureVisible(hint);
      await tester.pumpAndSettle();
      expect(hint.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('theme glass toggle updates shared surfaces and keeps its scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.defaultRouteNameTestValue = '/settings/theme';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final persistence = LibraryPersistence();
    addTearDown(persistence.dispose);
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    await persistence.write(permissionOnboardingStorageKey, {
      'version': permissionOnboardingVersion,
    });

    Widget app() => ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        libraryPersistenceProvider.overrideWithValue(persistence),
        playerProvider.overrideWith(_TestPlayer.new),
      ],
      child: NoraMusicApp(createContainer: AppContainer.create),
    );

    final page = find.byType(ThemeSettingsPage);
    final row = find.widgetWithText(ToggleRow, '磨玻璃效果');
    final control = find.descendant(of: row, matching: find.byType(Switch));
    final lenses = find.descendant(
      of: page,
      matching: find.byType(LiquidGlassLens),
    );
    final scrollEdge = find.descendant(
      of: page,
      matching: find.byType(LiquidGlassScrollEdge),
    );
    final scroll = find.descendant(
      of: page,
      matching: find.byType(Scrollable),
    ).first;

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(scroll).position;
    final offset = position.pixels;
    expect(offset, greaterThan(0));
    expect(tester.widget<Switch>(control).value, isTrue);
    expect(lenses, findsWidgets);
    expect(scrollEdge, findsWidgets);

    await tester.tap(control);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(control).value, isFalse);
    expect(persistence.read('theme-effects')?['frosted'], isFalse);
    expect(lenses, findsNothing);
    expect(scrollEdge, findsNothing);
    expect(tester.state<ScrollableState>(scroll).position, same(position));
    expect(position.pixels, offset);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(control).value, isFalse);
    expect(lenses, findsNothing);

    await tester.tap(control);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(control).value, isTrue);
    expect(persistence.read('theme-effects')?['frosted'], isTrue);
    expect(lenses, findsWidgets);
    expect(scrollEdge, findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('theme settings save the selected playback controls style', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final persistence = LibraryPersistence();
    addTearDown(persistence.dispose);
    await persistence.writeConfirmed('appearance-settings', {
      'playbackMode': 'vinyl',
    });
    final router = AppRouter.create(initialLocation: '/settings');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      _wrap(dark: true, textScale: 2, router: router, persistence: persistence),
    );
    await tester.pumpAndSettle();

    final themeEntry = find.widgetWithText(EntryRow, '主题设置');
    await Scrollable.ensureVisible(tester.element(themeEntry), alignment: 0.45);
    await tester.pumpAndSettle();
    await tester.tap(themeEntry.hitTestable());
    await tester.pumpAndSettle();

    expect(find.text('个性化'), findsOneWidget);
    final controlsEntry = find.widgetWithText(EntryRow, '播放控件');
    await Scrollable.ensureVisible(
      tester.element(controlsEntry),
      alignment: 0.45,
    );
    await tester.pumpAndSettle();
    final summary = find.descendant(
      of: controlsEntry,
      matching: find.byType(Text),
    );
    expect(
      tester.widgetList<Text>(summary).map((text) => text.data),
      contains('简洁'),
    );
    await tester.tap(controlsEntry.hitTestable());
    await tester.pumpAndSettle();

    await tester.tap(find.text('经典'));
    await tester.pumpAndSettle();
    final restored = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    addTearDown(restored.dispose);
    final appearance = restored.read(appearanceControllerProvider);
    expect(appearance.playbackControlsStyle, PlaybackControlsStyle.classic);
    expect(appearance.playbackMode, AppearancePlaybackMode.vinyl);

    router.pop();
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<Text>(summary).map((text) => text.data),
      contains('经典'),
    );
    router.go('/player');
    await tester.pumpAndSettle();
    final glassControls = find.descendant(
      of: find.byType(PlayerBottomControls),
      matching: find.byType(NoraLiquidGlassSurface),
    );
    expect(glassControls, findsNWidgets(7));

    router.go('/settings/theme/playback-controls');
    await tester.pumpAndSettle();
    await tester.tap(find.text('简洁').hitTestable());
    await tester.pumpAndSettle();
    router.go('/player');
    await tester.pumpAndSettle();
    expect(find.byType(PlayerBottomControls), findsOneWidget);
    expect(glassControls, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'renders grouped liquid glass settings cards without BlurStyle.outer shadows',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_wrap(dark: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('设置'), findsOneWidget);
      expect(find.text('搜索设置项…'), findsOneWidget);
      expect(find.text('NAS 备份'), findsOneWidget);
      expect(find.text('外观与主题'), findsOneWidget);
      expect(find.text('主题设置'), findsOneWidget);
      expect(find.text('通知设置'), findsOneWidget);
      expect(find.text('播放'), findsOneWidget);
      expect(find.byType(SettingsGroupCard), findsWidgets);

      // 确认页面内不存在会造成“双下巴”锐利边框伪影的 BlurStyle.outer DecoratedBox 阴影
      final decoratedBoxes = tester.widgetList<DecoratedBox>(
        find.byType(DecoratedBox),
      );
      for (final box in decoratedBoxes) {
        final decoration = box.decoration;
        if (decoration is BoxDecoration && decoration.boxShadow != null) {
          for (final shadow in decoration.boxShadow!) {
            expect(shadow.blurStyle, isNot(BlurStyle.outer));
          }
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('aligns grouped rows and clears the floating bottom bars', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);

    final router = AppRouter.create(initialLocation: '/settings');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      _wrap(dark: false, textScale: 1.35, router: router),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final cards = find.byType(SettingsGroupCard);
    final toggles = find.byType(ToggleRow);
    final sections = find.byType(SettingsSectionHeader);
    final settings = ProviderScope.containerOf(
      tester.element(find.byType(SettingsPage)),
    ).read(settingsProvider.notifier);

    expect(toggles, findsNWidgets(5));
    for (final frosted in [true, false]) {
      settings.setFrostedGlass(frosted);
      await tester.pump();

      final cardLabels = find.descendant(
        of: cards,
        matching: find.byType(Text),
      );
      for (final label in tester.widgetList<Text>(cardLabels)) {
        expect(tester.getTopLeft(find.byWidget(label)).dx, 84);
      }

      for (final card in tester.widgetList<SettingsGroupCard>(cards)) {
        final dividers = find.descendant(
          of: find.byWidget(card),
          matching: find.byType(Divider),
        );
        expect(dividers, findsNWidgets(card.children.length - 1));
        for (final divider in tester.widgetList<Divider>(dividers)) {
          expect(divider.height, 0.5);
          expect(divider.thickness, 0.5);
          expect(
            tester.getTopLeft(find.byWidget(divider)).dx + divider.indent!,
            84,
          );
        }
      }

      for (final toggle in tester.widgetList<ToggleRow>(toggles)) {
        expect(toggle.icon, isNotNull);
        final row = find.byWidget(toggle);
        final control = find.descendant(of: row, matching: find.byType(Switch));
        expect(tester.getCenter(control).dy, tester.getCenter(row).dy);
      }

      final heading = find.descendant(
        of: sections.first,
        matching: find.text('外观与主题'),
      );
      final headingOrigin = tester.getTopLeft(heading);
      expect(headingOrigin.dx, 20);
      expect(headingOrigin.dy - tester.getBottomLeft(cards.first).dy, 18);
    }

    Future<void> checkLastCard() async {
      final scroll = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      scroll.jumpTo(scroll.maxScrollExtent);
      await tester.pump();

      final playerTop = tester.getTopLeft(find.byType(GlobalPlayerBar)).dy;
      expect(tester.getBottomLeft(cards.last).dy, lessThanOrEqualTo(playerTop));
      expect(find.text('NoraMusic').hitTestable(), findsOneWidget);
    }

    await checkLastCard();
    expect(tester.getBottomLeft(cards.last).dy, closeTo(812 - 24 - 148, 0.01));
    await tester.pumpWidget(_wrap(dark: false, textScale: 2, router: router));
    await checkLastCard();
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    for (final size in [const Size(375, 812), const Size(768, 1024)]) {
      testWidgets(
        'renders settings page without overflow dark=$dark size=$size with enlarged text',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(_wrap(dark: dark, textScale: 1.35));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('NAS 备份'), findsOneWidget);
          expect(find.text('主题设置'), findsOneWidget);
          expect(find.text('最高音质'), findsOneWidget);
          expect(find.widgetWithText(ToggleRow, '淡入淡出'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
