import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/features/player/presentation/audio_effects_page.dart';
import 'package:noramusic/features/player/presentation/player_companion_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';
import 'package:noramusic/infrastructure/audio/audio_route_gateway.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

const _bands = [-12, 12, 0, 1, 2, 3, 4, -1, -2, 10];

class _TestPlayer extends PlayerNotifier {
  @override
  PlayerState build() => const PlayerState();
}

class _TestEffects extends AudioEffectsController {
  _TestEffects({this.sessionId = 1, this.error});

  final int? sessionId;
  final String? error;
  var retries = 0;

  AudioEffectSettings? get temporary => state.temporarySettings;

  AudioEffectsState _snapshot([AudioEffectSettings? temporary]) =>
      AudioEffectsState(
        settings: AudioEffectSettings(bands: _bands),
        preferences: AudioEffectPreferences(),
        route: const AudioRouteSnapshot(
          kind: AudioOutputKind.builtinSpeaker,
          key: 'speaker',
          name: 'V2417A',
        ),
        sessionId: sessionId,
        capabilities: const AudioEffectCapabilities(
          equalizer: true,
          reverb: true,
          compressor: true,
        ),
        applyError: error,
        temporarySettings: temporary,
      );

  @override
  AudioEffectsState build() => _snapshot();

  @override
  void setTemporary(AudioEffectSettings settings) =>
      state = _snapshot(settings);

  @override
  void resetTemporary() => state = _snapshot();

  @override
  void retry() => retries++;
}

Future<void> _pumpPage(
  WidgetTester tester,
  _TestEffects controller, {
  Size size = const Size(393, 852),
  double textScale = 1,
  bool dark = false,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerProvider.overrideWith(_TestPlayer.new),
        audioEffectsProvider.overrideWith(() => controller),
      ],
      child: MaterialApp(
        theme: buildThemeData(dark ? noraDarkTokens : noraLightTokens),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const AudioEffectsPage(),
      ),
    ),
  );
  await tester.pump();
}

Finder _chip(String label) => find.widgetWithText(NoraGlassPillButton, label);

void main() {
  for (final config in [
    (size: const Size(320, 640), textScale: 2.0, dark: false),
    (size: const Size(375, 812), textScale: 1.35, dark: true),
    (size: const Size(430, 932), textScale: 1.0, dark: false),
    (size: const Size(812, 375), textScale: 1.0, dark: false),
  ]) {
    testWidgets('audio effects align at $config', (tester) async {
      await _pumpPage(
        tester,
        _TestEffects(),
        size: config.size,
        textScale: config.textScale,
        dark: config.dark,
      );
      const left = 20.0;
      final right = config.size.width - left;

      Rect circle(String tooltip) => tester.getRect(
        find.descendant(
          of: find.byTooltip(tooltip),
          matching: find.byType(NoraLiquidGlassSurface),
        ),
      );

      final back = circle('返回');
      final reset = circle('重置临时音效');
      expect(back.size, const Size.square(40));
      expect(reset.size, back.size);
      expect(back.left, left);
      expect(reset.right, right);
      expect(reset.center.dy, back.center.dy);
      final title = find.text('当前歌曲音效');
      final titleStyle = tester.widget<Text>(title).style!;
      expect(titleStyle.fontSize, 18);
      expect(titleStyle.fontWeight, FontWeight.w600);
      expect(tester.getCenter(title).dx, closeTo(config.size.width / 2, 0.01));
      expect(tester.getCenter(title).dy, closeTo(back.center.dy, 0.01));
      expect(tester.getTopLeft(find.text('仅作用当前歌曲 · 切歌后恢复全局音效')).dx, left);
      expect(tester.getTopLeft(find.text('切换档案')).dx, left);

      double? previousBottom;
      for (final (labels, flexes) in [
        (['流行', '摇滚', '古典', '人声'], [1, 1, 1, 1]),
        (['平直', '手机外放·耐听'], [1, 3]),
        (['蓝牙耳机·耐听', '哈曼卡顿·耐听'], [1, 1]),
        (['速腾车机·驾驶'], [1]),
      ]) {
        final rects = [
          for (final label in labels) tester.getRect(_chip(label)),
        ];
        final flexUnit =
            (right - left - (rects.length - 1) * 10) /
            flexes.reduce((a, b) => a + b);
        expect(rects.first.left, left);
        expect(rects.last.right, closeTo(right, 0.01));
        if (previousBottom != null) {
          expect(rects.first.top - previousBottom, 10);
        }
        for (var i = 0; i < rects.length; i++) {
          expect(rects[i].height, 40);
          expect(rects[i].width, closeTo(flexUnit * flexes[i], 0.01));
          expect(rects[i].top, rects.first.top);
          if (i > 0) {
            expect(rects[i].left - rects[i - 1].right, closeTo(10, 0.01));
          }
        }
        previousBottom = rects.first.bottom;
      }

      final panels = find.byType(PlayerGlassPanel);
      final output = tester.getRect(panels.first);
      expect(output.left, left);
      expect(output.right, right);
      final outputText = tester.renderObject<RenderParagraph>(
        find.text('当前输出：V2417A'),
      );
      expect(outputText.didExceedMaxLines, isFalse);

      await tester.scrollUntilVisible(find.text('十段均衡器'), 140);
      final eq = find.ancestor(of: find.text('十段均衡器'), matching: panels);
      final eqRect = tester.getRect(eq);
      expect(eqRect.left, left);
      expect(eqRect.right, right);
      final tracks = find.descendant(of: eq, matching: find.byType(RotatedBox));
      expect(tracks, findsNWidgets(10));
      final firstTrack = tester.getRect(tracks.first);
      final firstValue = tester.getCenter(find.text('-12'));
      final firstFrequency = tester.getCenter(find.text('31'));
      final columnWidth = (eqRect.width - 40) / 10;
      for (var i = 0; i < _bands.length; i++) {
        final track = tester.getRect(tracks.at(i));
        final value = _bands[i];
        final gain = tester.getRect(
          find.text(value > 0 ? '+$value' : '$value'),
        );
        final frequency = tester.getRect(find.text(equalizerFrequencies[i]));
        expect(track.left, closeTo(left + 20 + columnWidth * i, 0.01));
        expect(track.width, closeTo(columnWidth, 0.01));
        expect(track.top, firstTrack.top);
        expect(track.bottom, firstTrack.bottom);
        expect(gain.center.dx, closeTo(track.center.dx, 0.01));
        expect(frequency.center.dx, closeTo(track.center.dx, 0.01));
        expect(gain.center.dy, closeTo(firstValue.dy, 0.01));
        expect(frequency.center.dy, closeTo(firstFrequency.dy, 0.01));
        expect(gain.width, lessThanOrEqualTo(columnWidth - 2));
        expect(frequency.width, lessThanOrEqualTo(columnWidth - 2));
      }

      await tester.scrollUntilVisible(find.text('低音增强'), 140);
      final effects = find.ancestor(of: find.text('低音增强'), matching: panels);
      expect(tester.getRect(effects).left, left);
      expect(tester.getRect(effects).right, right);
      expect(tester.getTopLeft(find.text('低音增强')).dx, left + 20);
      expect(tester.getTopLeft(find.text('动态压缩')).dx, left + 20);
      final switches = find.byType(Switch);
      expect(switches, findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        expect(tester.getRect(switches.at(i)).right, right - 20);
      }
      final dividers = find.descendant(
        of: effects,
        matching: find.byType(Divider),
      );
      expect(dividers, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        final rect = tester.getRect(dividers.at(i));
        expect(rect.left, left + 20);
        expect(rect.right, right - 20);
        expect(rect.height, 1);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('audio effects keep preset, drag, toggle and reset callbacks', (
    tester,
  ) async {
    final controller = _TestEffects();
    await _pumpPage(tester, controller);

    final pop = _chip('流行');
    final popBounds = tester.getRect(pop);
    await tester.tap(pop);
    await tester.pump();
    expect(controller.temporary!.bands, equalizerPresets['流行']);
    expect(tester.widget<NoraGlassPillButton>(pop).selected, isTrue);
    expect(tester.getRect(pop), popBounds);

    await tester.tap(_chip('手机外放·耐听'));
    await tester.pump();
    expect(
      controller.temporary!.bands,
      deviceEqualizerPresets[AudioProfileId.phoneSpeaker],
    );
    expect(controller.temporary!.preset, '自定义');

    await tester.tap(_chip('平直'));
    await tester.pump();
    expect(controller.temporary!.bands, List.filled(10, 0));
    final track = find.byType(RotatedBox).first;
    await tester.ensureVisible(track);
    await tester.pump();
    await tester.dragFrom(tester.getCenter(track), const Offset(0, -40));
    await tester.pump();
    expect(controller.temporary!.bands.first, greaterThan(0));
    expect(controller.temporary!.bands.skip(1), everyElement(0));

    await tester.scrollUntilVisible(find.text('低音增强'), 160);
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(controller.temporary!.bass, isTrue);
    await tester.tap(find.byTooltip('重置临时音效'));
    await tester.pump();
    expect(controller.temporary, isNull);
  });

  testWidgets(
    'audio effects keep controls disabled without a session and retry errors',
    (tester) async {
      const error = '应用音效失败，请检查输出设备连接状态后重试。';
      final controller = _TestEffects(sessionId: null, error: error);
      await _pumpPage(tester, controller, textScale: 2);

      expect(tester.widget<Text>(find.text(error)).maxLines, 1);
      await tester.tap(find.text('重试应用'));
      expect(controller.retries, 1);
      expect(tester.widget<NoraGlassPillButton>(_chip('流行')).onTap, isNull);
      await tester.scrollUntilVisible(find.text('十段均衡器'), 160);
      expect(
        tester
            .widgetList<Slider>(find.byType(Slider))
            .every((slider) => slider.onChanged == null),
        isTrue,
      );
      await tester.scrollUntilVisible(find.text('低音增强'), 160);
      expect(find.text('当前设备不可用'), findsNWidgets(3));
      expect(
        tester
            .widgetList<Switch>(find.byType(Switch))
            .every((toggle) => toggle.onChanged == null),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
