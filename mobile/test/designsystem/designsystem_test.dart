import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/ambient_blobs.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/playlist_card.dart';
import 'package:noramusic/designsystem/setting_row.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/view_states.dart';

Widget harness(Widget child, {ThemeMode mode = ThemeMode.light}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: NoraTheme.light,
  darkTheme: NoraTheme.dark,
  themeMode: mode,
  home: Scaffold(body: SafeArea(child: child)),
);

void main() {
  testWidgets('system brightness selects semantic light and dark tokens', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(const Text('theme'), mode: ThemeMode.system),
    );
    final context = tester.element(find.text('theme'));
    expect(Theme.of(context).brightness, Brightness.light);
    expect(NoraThemeExtension.of(context).accent, NoraColors.accentLight);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('theme'))).brightness,
      Brightness.dark,
    );
    expect(
      NoraThemeExtension.of(tester.element(find.text('theme'))).accent,
      NoraColors.accentDark,
    );
  });

  testWidgets('page backdrop and ambient opacity animate with theme', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(child: MaterialApp(
        theme: NoraTheme.light,
        darkTheme: NoraTheme.dark,
        themeMode: ThemeMode.light,
        home: const Scaffold(body: NoraPageBackdrop(child: SizedBox.expand())),
      )),
    );
    final backdrop = find.byType(NoraPageBackdrop);
    expect(find.byType(AmbientBlobs), findsOneWidget);
    final light = NoraThemeExtension.of(tester.element(backdrop));
    expect(light.backgroundGradient, NoraColors.bgGradientLight);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp(
        theme: NoraTheme.light,
        darkTheme: NoraTheme.dark,
        themeMode: ThemeMode.dark,
        home: const Scaffold(body: NoraPageBackdrop(child: SizedBox.expand())),
      )),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final middle = NoraThemeExtension.of(tester.element(backdrop));
    expect(
      middle.backgroundGradient.first,
      isNot(NoraColors.bgGradientLight.first),
    );
    expect(
      middle.backgroundGradient.first,
      isNot(NoraColors.bgGradientDark.first),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      NoraThemeExtension.of(tester.element(backdrop)).backgroundGradient,
      NoraColors.bgGradientDark,
    );
  });

  testWidgets('track actions are independent at 360dp and enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    var plays = 0;
    var more = 0;
    await tester.pumpWidget(
      harness(
        TrackRow(
          title: '一段非常非常长的歌曲标题用于窄屏与放大字体布局验证',
          artist: '一位名字非常长的艺术家',
          album: '一张很长名字的专辑',
          source: '平台',
          quality: '高品质',
          isPlaying: true,
          onTap: () => plays++,
          onMore: () => more++,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('一段非常非常长的歌曲标题用于窄屏与放大字体布局验证 更多操作'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_vert));
    expect(more, 1);
    expect(plays, 0);
    await tester.tap(find.byType(CoverImage));
    expect(plays, 1);
    expect(more, 1);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(CoverImage)), const Size(52, 52));
  });

  testWidgets('cover keeps its size and shows placeholder for invalid bytes', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        CoverImage(
          semanticLabel: '示例歌曲封面',
          size: 64,
          image: MemoryImage(Uint8List.fromList([1, 2, 3])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(CoverImage)), const Size(64, 64));
    expect(find.byIcon(Icons.music_note), findsOneWidget);
    expect(find.bySemanticsLabel('示例歌曲封面'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('playlist ownership and unavailable setting are explicit', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      harness(
        Column(
          children: [
            SizedBox(
              width: 180,
              child: PlaylistCard(
                title: '特别长的公开歌单标题',
                playCount: '24 首',
                gradient: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                source: '平台',
                onTap: () => taps++,
              ),
            ),
            SettingRow(
              title: '同步',
              unavailableReason: '尚未配置云服务',
              onTap: () => taps++,
            ),
          ],
        ),
      ),
    );
    expect(find.text('24 首'), findsOneWidget);
    expect(find.text('尚未配置云服务'), findsOneWidget);
    await tester.tap(find.text('同步'));
    expect(taps, 0);
    await tester.tap(find.text('特别长的公开歌单标题'));
    expect(taps, 1);
  });

  testWidgets('empty and error actions work; loading keeps its height', (
    tester,
  ) async {
    var retries = 0;
    var dismissed = 0;
    await tester.pumpWidget(
      harness(
        Column(
          children: [
            const SizedBox(
              height: 180,
              child: EmptyState(title: '没有收藏', description: '收藏歌曲后会显示在这里。'),
            ),
            SizedBox(
              height: 180,
              child: ErrorState(
                title: '加载失败',
                description: '请稍后重试。',
                actionLabel: '重试',
                onAction: () => retries++,
                secondaryActionLabel: '返回',
                onSecondaryAction: () => dismissed++,
              ),
            ),
            const LoadingState(label: '正在加载', height: 120),
          ],
        ),
      ),
    );
    expect(tester.getSize(find.byType(LoadingState)).height, 120);
    await tester.tap(find.text('重试'));
    expect(retries, 1);
    await tester.ensureVisible(find.text('返回'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('返回'));
    expect(dismissed, 1);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('component visual fixture $mode', (tester) async {
      tester.view.physicalSize = const Size(1080, 2100);
      tester.view.devicePixelRatio = 3;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        harness(
          ListView(
            children: [
              const SizedBox(height: 12),
              const TrackRow(
                title: 'Evening Walk',
                artist: 'Nora Sessions',
                album: 'Four Seasons',
                source: 'Local',
                isPlaying: true,
                onMore: null,
              ),
              const Center(
                child: SizedBox(
                  width: 180,
                  child: PlaylistCard(
                    title: 'The Afternoon Edit',
                    playCount: '12 首',
                    gradient: [Color(0xFF8B5CF6), Color(0xFFA78BFA)],
                    source: 'Local',
                  ),
                ),
              ),
              const SettingRow(
                title: 'Music source',
                description: 'Choose an available source',
                value: 'Not set',
              ),
              const SizedBox(
                height: 210,
                child: EmptyState(
                  title: 'No favorites yet',
                  description: 'Add songs you love to your library.',
                ),
              ),
            ],
          ),
          mode: mode,
        ),
      );
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/designsystem_${mode.name}.png'),
      );
    });
  }
}
