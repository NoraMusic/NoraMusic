import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/discover/presentation/playlist_categories.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

final class _FakeCategoriesRepository implements MusicCatalogRepository {
  @override
  Future<List<PlaylistCategory>> playlistCategories(
    SourceCode source, {
    required RequestScope scope,
  }) async {
    return const [
      PlaylistCategory(id: 'classic_zone', name: '经典老歌专区', group: '专区', hot: true),
      PlaylistCategory(id: 'dj_zone', name: 'DJ专区', group: '专区'),
      PlaylistCategory(id: 'acg_zone', name: '动漫专区', group: '专区'),
      PlaylistCategory(id: 'ost_zone', name: '影视专区', group: '专区'),
      PlaylistCategory(id: 'short_video', name: '短视频', group: '主题', hot: true),
      PlaylistCategory(id: 'love_song', name: '情歌', group: '主题', hot: true),
      PlaylistCategory(id: 'bgm', name: 'BGM', group: '主题'),
      PlaylistCategory(id: 'nostalgia', name: '怀旧', group: '主题'),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used');
}

Widget _wrap({
  required bool dark,
  required String selected,
  required ValueChanged<String> onSelected,
  double textScale = 1.0,
}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  return ProviderScope(
    overrides: [
      musicCatalogRepositoryProvider.overrideWithValue(
        _FakeCategoriesRepository(),
      ),
    ],
    child: MaterialApp(
      theme: ThemeData(
        brightness: tokens.brightness,
        extensions: [tokens],
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: SafeArea(
          child: PlaylistCategories(
            source: 'kw',
            selected: selected,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            onSelected: onSelected,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('opens category sheet, filters by group, selects and resets', (
    tester,
  ) async {
    String? picked;
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(
        dark: true,
        selected: 'love_song',
        onSelected: (value) => picked = value,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('全部分类'));
    await tester.pumpAndSettle();

    expect(find.text('歌单分类'), findsOneWidget);
    expect(find.text('当前：情歌'), findsOneWidget);
    expect(find.text('全部推荐歌单'), findsOneWidget);

    await tester.tap(find.text('主题').first);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('cat-专区-classic_zone')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('cat-主题-short_video')),
      findsOneWidget,
    );

    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cat-专区-classic_zone')));
    await tester.pumpAndSettle();
    expect(picked, 'classic_zone');

    await tester.tap(find.byTooltip('全部分类'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-default-recommend')));
    await tester.pumpAndSettle();
    expect(picked, '');
  });

  for (final dark in [false, true]) {
    for (final size in [const Size(375, 812), const Size(768, 1024)]) {
      testWidgets(
        'renders sheet without overflow dark=$dark size=$size with enlarged text',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            _wrap(
              dark: dark,
              selected: 'classic_zone',
              textScale: 1.35,
              onSelected: (_) {},
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byTooltip('全部分类'));
          await tester.pumpAndSettle();

          expect(find.text('歌单分类'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
