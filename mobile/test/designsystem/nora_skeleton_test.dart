import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/theme/builtin/nora_aurora_theme.dart';
import 'package:noramusic/theme/builtin/nora_cinematic_theme.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

void main() {
  testWidgets('uses theme surfaces and renders at phone and tablet widths', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final customTokens = noraDarkTokens.copyWith(
      id: 'custom',
      colors: noraDarkTokens.colors.copyWith(
        surfaceSunken: noraAuroraTokens.colors.surfaceSunken,
        surfaceVariant: noraCinematicTokens.colors.surfaceVariant,
      ),
      shape: noraDarkTokens.shape.copyWith(sm: noraDarkTokens.shape.lg),
    );
    final scenarios = [
      (noraLightTokens, const Size(320, 720), 2.0),
      (noraDarkTokens, const Size(375, 812), 1.0),
      (noraAuroraTokens, const Size(812, 375), 2.0),
      (noraCinematicTokens, const Size(900, 1024), 2.0),
      (customTokens, const Size(375, 812), 1.35),
    ];
    final fills = <Color>{};
    const sampleKey = ValueKey('sample');
    for (final (tokens, size, textScale) in scenarios) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        _app(
          tokens: tokens,
          textScale: textScale,
          body: const SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NoraSkeletonBox(key: sampleKey),
                ChipRowSkeleton(),
                PlaylistGridSkeleton(),
                ChartCardSkeleton(),
                TrackListSkeleton(ranked: true),
                DetailHeaderSkeleton(layout: DetailSkeletonLayout.playlist),
                DetailHeaderSkeleton(layout: DetailSkeletonLayout.album),
                DetailHeaderSkeleton(layout: DetailSkeletonLayout.artist),
                SettingsListSkeleton(),
                CardListSkeleton(actionCount: 2),
                LoadingState(),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byKey(sampleKey),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      fills.add(decoration.color!);
      expect(decoration.borderRadius, tokens.shape.rSm);
      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, size.width >= 700 ? 4 : 2);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull, reason: '${tokens.id} at $size');
    }
    expect(fills, hasLength(scenarios.length));
  });

  testWidgets('shares one ticker and stops when motion is disabled or hidden', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    const regions = Column(
      children: [
        NoraSkeletonGroup(
          child: Column(
            children: [
              NoraSkeletonBox(width: 80),
              Text('装饰内容'),
              NoraSkeletonLine(widthFactors: [0.5]),
            ],
          ),
        ),
        NoraSkeletonGroup(label: '加载歌曲', child: NoraSkeletonBox(width: 80)),
      ],
    );
    await tester.pumpWidget(_app(body: regions));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ShaderMask), findsNWidgets(2));
    expect(tester.binding.transientCallbackCount, 1);
    expect(find.bySemanticsLabel('加载中'), findsOneWidget);
    expect(find.bySemanticsLabel('装饰内容'), findsNothing);
    semantics.dispose();

    await tester.pumpWidget(_app(body: regions, disableAnimations: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ShaderMask), findsNothing);
    expect(find.byType(NoraSkeletonBox), findsWidgets);
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(_app(body: regions));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.transientCallbackCount, 1);

    await tester.pumpWidget(
      _app(body: const TickerMode(enabled: false, child: regions)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ShaderMask), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('fades in data after loading and honours reduced motion', (
    tester,
  ) async {
    Widget page({required bool loading, bool disableAnimations = false}) =>
        _app(
          disableAnimations: disableAnimations,
          body: NoraSkeletonTransition(
            loading: loading,
            skeleton: const TrackListSkeleton(rowCount: 1),
            child: const Text('歌曲列表'),
          ),
        );
    final fade = find.descendant(
      of: find.byType(NoraSkeletonTransition),
      matching: find.byType(FadeTransition),
    );
    await tester.pumpWidget(page(loading: false));
    expect(fade, findsNothing);
    await tester.pumpWidget(page(loading: true));
    expect(find.byType(TrackListSkeleton), findsOneWidget);
    await tester.pumpWidget(page(loading: false));
    expect(tester.widget<FadeTransition>(fade).opacity.value, 0);
    expect(find.byType(TrackListSkeleton), findsNothing);
    await tester.pump(MotionDurations.contentFade ~/ 2);
    expect(
      tester.widget<FadeTransition>(fade).opacity.value,
      inExclusiveRange(0, 1),
    );
    await tester.pump(MotionDurations.contentFade ~/ 2);
    expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
    await tester.pump(const Duration(milliseconds: 1));
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(page(loading: true, disableAnimations: true));
    await tester.pumpWidget(page(loading: false, disableAnimations: true));
    expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('cover uses shimmer only while waiting for an image', (
    tester,
  ) async {
    final image = _PendingImage();
    Widget cover({
      ImageProvider? provider,
      ImageProvider? fallback,
      bool shimmer = true,
    }) => _app(
      body: CoverImage(
        semanticLabel: '歌曲封面',
        size: 64,
        image: provider,
        fallbackImage: fallback,
        shimmerWhileLoading: shimmer,
      ),
    );
    await tester.pumpWidget(cover());
    expect(find.byIcon(Icons.music_note), findsOneWidget);
    expect(find.byType(NoraSkeletonBox), findsNothing);
    await tester.pumpWidget(cover(provider: image, shimmer: false));
    expect(find.byIcon(Icons.music_note), findsOneWidget);
    await tester.pumpWidget(cover(provider: image));
    expect(find.byType(NoraSkeletonBox), findsOneWidget);
    expect(find.byIcon(Icons.music_note), findsNothing);

    image.frame.completeError(StateError('image unavailable'));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(NoraSkeletonBox), findsNothing);
    expect(find.byIcon(Icons.music_note), findsOneWidget);

    final primary = _PendingImage();
    final alternate = _PendingImage();
    await tester.pumpWidget(cover(provider: primary, fallback: alternate));
    expect(find.byType(NoraSkeletonBox), findsOneWidget);
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
        .drawColor(noraLightTokens.colors.surface, ui.BlendMode.src);
    final picture = recorder.endRecording();
    alternate.frame.complete(ImageInfo(image: picture.toImageSync(1, 1)));
    picture.dispose();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(NoraSkeletonBox), findsNothing);
    expect(find.byType(RawImage), findsOneWidget);

    primary.frame.completeError(StateError('primary unavailable'));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(RawImage), findsOneWidget);
    expect(find.byIcon(Icons.music_note), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _app({
  NoraThemeTokens? tokens,
  double textScale = 1,
  bool disableAnimations = false,
  required Widget body,
}) {
  final theme = tokens ?? noraLightTokens;
  return MaterialApp(
    theme: ThemeData(brightness: theme.brightness, extensions: [theme]),
    themeAnimationDuration: Duration.zero,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: disableAnimations,
      ),
      child: NoraShimmerScope(child: child!),
    ),
    home: Scaffold(body: body),
  );
}

class _PendingImage extends ImageProvider<_PendingImage> {
  final frame = Completer<ImageInfo>();

  @override
  Future<_PendingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _PendingImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(key.frame.future);
}
