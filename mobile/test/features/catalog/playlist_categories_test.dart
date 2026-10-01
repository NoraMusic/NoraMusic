import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/discover/presentation/playlist_categories.dart';

class Repository implements MusicCatalogRepository {
  late Future<List<PlaylistCategory>> Function(String, RequestScope) load;
  @override
  Future<List<PlaylistCategory>> playlistCategories(
    SourceCode source, {
    required RequestScope scope,
  }) => load(source.value, scope);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'source switch cancels old categories and discards their late response',
    (tester) async {
      final old = Completer<List<PlaylistCategory>>();
      late RequestScope first;
      final repository = Repository()
        ..load = (source, scope) {
          if (source == 'kw') {
            first = scope;
            return old.future;
          }
          return Future.value([
            const PlaylistCategory(id: 'second-id', name: 'Second only'),
          ]);
        };
      final container = ProviderContainer(
        overrides: [
          musicCatalogRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      String? selection;
      Widget page(String source) => UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: Scaffold(
            body: PlaylistCategories(
              key: ValueKey(source),
              source: source,
              selected: '',
              onSelected: (value) => selection = value,
            ),
          ),
        ),
      );
      await tester.pumpWidget(page('kw'));
      await tester.pump();
      expect(find.text('流行'), findsNothing);
      await tester.pumpWidget(page('tx'));
      await tester.pumpAndSettle();
      expect(first.cancellation.isCancelled, isTrue);
      old.complete([const PlaylistCategory(id: 'old-id', name: 'Old only')]);
      await tester.pumpAndSettle();
      expect(find.text('Old only'), findsNothing);
      await tester.tap(find.text('Second only'));
      expect(selection, 'second-id');
    },
  );

  testWidgets('category error can retry and all-groups picker returns raw ID', (
    tester,
  ) async {
    var attempts = 0;
    final repository = Repository()
      ..load = (_, _) async {
        if (++attempts == 1) throw StateError('network');
        return [
          const PlaylistCategory(
            id: '100-43',
            name: 'Provider label',
            group: 'Scenes',
          ),
        ];
      };
    String? selection;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          musicCatalogRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: Scaffold(
            body: PlaylistCategories(
              source: 'kw',
              selected: '',
              onSelected: (value) => selection = value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('推荐'), findsOneWidget);
    await tester.tap(find.text('分类加载失败，重试'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('全部分类'));
    await tester.pumpAndSettle();
    expect(find.text('Scenes'), findsOneWidget);
    await tester.tap(find.text('Provider label').last);
    await tester.pumpAndSettle();
    expect(selection, '100-43');
    expect(attempts, 2);
    expect(tester.takeException(), isNull);
  });
}
