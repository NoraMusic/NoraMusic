import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/app/app.dart';
import 'package:noramusic/app/app_config.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/discover/presentation/discover_page.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/song_key.dart';

import '../../mobile/test/support/catalog_test_doubles.dart';

void main() {
  final catalogOverride = musicPlatformStrategiesProvider.overrideWithValue([
    RecordingPlatformStrategy(platform: SourceCode.kw),
  ]);
  final container = AppContainer(
    config: const AppConfig(environment: 'test'),
    logger: AppLogger(write: (_) {}),
  );

  testWidgets('cold start opens discovery without a cloud endpoint', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [catalogOverride],
        child: NoraMusicApp(createContainer: () => container),
      ),
    );

    expect(find.byKey(const ValueKey('route-discover')), findsOneWidget);
    expect(find.text('启动失败'), findsNothing);
    expect(find.text('暂无播放'), findsOneWidget);
    expect(find.text('点击任意歌曲开始播放'), findsOneWidget);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(DiscoverPage)),
    );
    expect(scope.read(appContainerProvider), same(container));
  });

  testWidgets('discover theme button toggles light and dark mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [catalogOverride],
        child: NoraMusicApp(createContainer: () => container),
      ),
    );
    final discoverContext = tester.element(
      find.byKey(const ValueKey('route-discover')),
    );
    expect(Theme.of(discoverContext).brightness, Brightness.dark);
    expect(
      NoraThemeExtension.of(discoverContext).accent,
      NoraColors.accentDark,
    );

    await tester.tap(find.byTooltip('切换到浅色模式'));
    await tester.pumpAndSettle();

    final lightContext = tester.element(
      find.byKey(const ValueKey('route-discover')),
    );
    expect(Theme.of(lightContext).brightness, Brightness.light);
    expect(NoraThemeExtension.of(lightContext).accent, NoraColors.accentLight);

    await tester.tap(find.byTooltip('切换到深色模式'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byKey(const ValueKey('route-discover'))))
          .brightness,
      Brightness.dark,
    );
  });

  testWidgets('startup failure shows an error page and can retry', (
    tester,
  ) async {
    var attempts = 0;
    final errors = <Object>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [catalogOverride],
        child: NoraMusicApp(
          createContainer: () {
            if (++attempts == 1) throw StateError('private details');
            return container;
          },
          onStartupError: (error, _) => errors.add(error),
        ),
      ),
    );

    expect(find.text('启动失败'), findsOneWidget);
    expect(find.text('private details'), findsNothing);
    expect(errors, hasLength(1));

    await tester.tap(find.widgetWithText(FilledButton, '重试'));
    await tester.pump();

    expect(attempts, 2);
    expect(find.byKey(const ValueKey('route-discover')), findsOneWidget);
    expect(find.text('启动失败'), findsNothing);
  });

  testWidgets('widget failures show a fallback without leaking details', (
    tester,
  ) async {
    final previousFlutterHandler = FlutterError.onError;
    final previousPlatformHandler = PlatformDispatcher.instance.onError;
    final previousErrorBuilder = ErrorWidget.builder;
    addTearDown(() {
      FlutterError.onError = previousFlutterHandler;
      PlatformDispatcher.instance.onError = previousPlatformHandler;
      ErrorWidget.builder = previousErrorBuilder;
    });

    final entries = <String>[];
    AppErrorReporting.install(AppLogger(write: entries.add));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => throw StateError('private details'),
        ),
      ),
    );

    expect(find.text('页面暂时无法显示'), findsOneWidget);
    expect(find.text('private details'), findsNothing);
    expect(entries, contains('NoraMusic flutter failed (StateError)'));
  });
}
