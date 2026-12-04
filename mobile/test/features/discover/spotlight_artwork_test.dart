import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/features/discover/presentation/discover_spotlight_artwork.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

void main() {
  testWidgets('keeps a crisp square cover and soft ambient backdrop', (
    tester,
  ) async {
    final image = await _cover(tester, 96);
    await _showArtwork(tester, image, devicePixelRatio: 3, dark: false);

    final backdrop = find.descendant(
      of: find.byType(ImageFiltered),
      matching: find.byType(Image),
    );
    final cover = find.byType(CoverImage);
    final foreground = find.descendant(of: cover, matching: find.byType(Image));
    expect(tester.widget<Image>(backdrop).image, same(image));
    expect(tester.widget<Image>(backdrop).fit, BoxFit.cover);
    expect(tester.widget<Image>(foreground).image, same(image));
    expect(tester.getSize(cover), const Size(104, 104));
    expect(
      tester.widget<CoverImage>(cover).borderRadius,
      BorderRadius.circular(14),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('scales down cover cleanly on narrow cards or null image', (
    tester,
  ) async {
    await _showArtwork(
      tester,
      null,
      devicePixelRatio: 3,
      card: const Size(240, 128),
    );
    final cover = find.byType(CoverImage);
    final size = tester.getSize(cover);
    expect(size.width, lessThan(104));
    expect(size.height, size.width);
    expect(find.byType(ImageFiltered), findsNothing);
    expect(find.byIcon(Icons.music_note), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'opens the spotlight card and keeps play and swipe actions separate',
    (tester) async {
      final playlists = [
        _playlist('one', '从午后出发的漫长旅行，我最喜欢的夏日爵士歌单'),
        _playlist('two', 'Evening radio').copyWith(sourceCode: SourceCode('qs')),
      ];
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final (size, dark, textScale) in [
        (const Size(375, 812), false, 1.2),
        (const Size(320, 720), false, 2.0),
        (const Size(812, 375), true, 2.0),
      ]) {
        await tester.binding.setSurfaceSize(size);
        final tokens = dark ? noraDarkTokens : noraLightTokens;
        final played = <Playlist>[];
        final startingPlaylist = ValueNotifier<Playlist?>(null);
        addTearDown(startingPlaylist.dispose);
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, _) => Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.space.lg),
                  child: ValueListenableBuilder(
                    valueListenable: startingPlaylist,
                    builder: (context, starting, _) => DiscoverSpotlight(
                      state: CatalogFeedState(
                        playlists: playlists,
                        loading: false,
                      ),
                      source: 'kw',
                      retry: () {},
                      startingPlaylist: starting,
                      onPlay: (playlist) {
                        played.add(playlist);
                        startingPlaylist.value = playlist;
                      },
                    ),
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/playlist/:playlistId',
              builder: (context, state) => Scaffold(
                body: Text(state.pathParameters['playlistId']!),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp.router(
              routerConfig: router,
              theme: ThemeData(
                brightness: tokens.brightness,
                extensions: [tokens],
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                  disableAnimations: dark,
                ),
                child: child!,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final title = find.text(playlists.first.title);
        final card = find.ancestor(
          of: title,
          matching: find.byType(DiscoverSpotlightArtwork),
        );
        final badge = find.descendant(of: card, matching: find.text('精选歌单'));
        final cover = find.descendant(
          of: card,
          matching: find.byType(CoverImage),
        );
        final play = find.byTooltip('播放 ${playlists.first.title}');
        final indicator = find.bySemanticsLabel('精选歌单 1 / 2');
        final coverRect = tester.getRect(cover);

        for (final item in [badge, title, play]) {
          expect(
            tester.getRect(item).left,
            greaterThan(coverRect.right),
          );
        }
        expect(tester.widget<Text>(title).maxLines, 2);
        expect(
          tester.getRect(badge).bottom,
          lessThan(tester.getRect(title).top),
        );
        expect(
          tester.getRect(title).bottom,
          lessThan(tester.getRect(play).top),
        );
        expect(
          tester.getRect(card).bottom,
          lessThan(tester.getRect(indicator).top),
        );
        expect(tester.getCenter(indicator).dx, tester.getCenter(card).dx);

        for (final position in [
          tester.getCenter(title),
          coverRect.center,
        ]) {
          await tester.tapAt(position);
          await tester.pumpAndSettle();
          expect(find.text('kw:one'), findsOneWidget);
          router.pop();
          await tester.pumpAndSettle();
        }
        expect(played, isEmpty);

        await tester.tap(play);
        await tester.pump();
        expect(played, [playlists.first]);
        expect(router.canPop(), isFalse);

        await tester.tap(find.byTooltip('正在加载 ${playlists.first.title}'));
        await tester.pump();
        expect(played, [playlists.first]);
        expect(router.canPop(), isFalse);
        startingPlaylist.value = null;
        await tester.pumpAndSettle();

        final pages = find.byType(PageView);
        await tester.drag(pages, Offset(-tester.getSize(pages).width * 0.75, 0));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('精选歌单 2 / 2'), findsOneWidget);
        expect(router.canPop(), isFalse);
        await tester.tap(find.text(playlists.last.title));
        await tester.pumpAndSettle();
        expect(find.text('qs:two'), findsOneWidget);
        expect(played, [playlists.first]);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

Playlist _playlist(String id, String title) => Playlist(
  id: id,
  title: title,
  kind: PlaylistKind.publicRecommendation,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

Future<MemoryImage> _cover(WidgetTester tester, int pixels) async {
  final bytes = await tester.runAsync<Uint8List>(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xFF368B7A), BlendMode.src);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(pixels, pixels);
    picture.dispose();
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  });
  return MemoryImage(bytes!);
}

Future<void> _showArtwork(
  WidgetTester tester,
  MemoryImage? image, {
  required double devicePixelRatio,
  bool dark = false,
  Size card = const Size(370, 134),
}) async {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(devicePixelRatio: devicePixelRatio),
        child: child!,
      ),
      home: Center(
        child: SizedBox.fromSize(
          size: card,
          child: DiscoverSpotlightArtwork(
            image: image,
            padding: EdgeInsets.all(tokens.space.md + tokens.space.xxs),
            trailing: const SizedBox.shrink(),
          ),
        ),
      ),
    ),
  );
  if (image != null) {
    final context = tester.element(find.byType(DiscoverSpotlightArtwork));
    await tester.runAsync(() => precacheImage(image, context));
  }
  await tester.pumpAndSettle();
}
