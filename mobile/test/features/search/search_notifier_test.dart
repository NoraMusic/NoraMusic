import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/search/presentation/search_notifier.dart';
import 'package:noramusic/features/search/presentation/search_page.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

void main() {
  late LibraryPersistence persistence;

  setUp(() {
    persistence = LibraryPersistence();
  });

  tearDown(() {
    persistence.dispose();
  });

  test('loads, validates, and persists local search history', () async {
    await persistence.write('search-history', {
      'version': 1,
      'queries': [' 周杰伦 ', '', 42, '晴天', '周杰伦', '起风了'],
    });
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    addTearDown(container.dispose);

    expect(container.read(searchHistoryProvider), ['周杰伦', '晴天', '起风了']);

    container.read(searchHistoryProvider.notifier).add('晴天');
    expect(container.read(searchHistoryProvider), ['晴天', '周杰伦', '起风了']);
    await persistence.flush();
    expect(persistence.read('search-history'), {
      'version': 1,
      'queries': ['晴天', '周杰伦', '起风了'],
    });

    container.read(searchHistoryProvider.notifier).remove('周杰伦');
    container.read(searchHistoryProvider.notifier).clear();
    await persistence.flush();
    expect(container.read(searchHistoryProvider), isEmpty);
    expect(persistence.read('search-history')?['queries'], isEmpty);
  });

  test('history keeps only the newest ten entries', () async {
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(searchHistoryProvider.notifier);

    for (var i = 0; i < 11; i++) {
      notifier.add('song-$i');
    }

    expect(container.read(searchHistoryProvider), [
      'song-10',
      'song-9',
      'song-8',
      'song-7',
      'song-6',
      'song-5',
      'song-4',
      'song-3',
      'song-2',
      'song-1',
    ]);
  });

  test('ignores unsupported history document versions', () async {
    await persistence.write('search-history', {
      'version': 2,
      'queries': ['should-not-load'],
    });
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    addTearDown(container.dispose);

    expect(container.read(searchHistoryProvider), isEmpty);
  });

  test('search suggestions include the submit action and prefix matches', () {
    final suggestions = searchSuggestions('周', ['周深', '周杰伦', '晴天']);

    expect(suggestions.first.query, '周');
    expect(suggestions.first.kind, SearchSuggestionKind.submit);
    expect(suggestions.map((suggestion) => suggestion.query).toList(), [
      '周',
      '周杰伦',
      '周深',
    ]);
    expect(
      suggestions.where((suggestion) => suggestion.query == '晴天'),
      isEmpty,
    );
  });

  test('search suggestions are deduplicated and capped', () {
    final suggestions = searchSuggestions(
      'a',
      List<String>.generate(12, (index) => 'artist-$index'),
    );

    expect(suggestions, hasLength(8));
    expect(
      suggestions.map((suggestion) => suggestion.query).toSet(),
      hasLength(8),
    );
  });

  testWidgets('search page switches from default to suggestion state', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const SearchPage(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('热门搜索'), findsOneWidget);
    expect(find.text('搜索历史'), findsOneWidget);
    expect(find.byKey(const ValueKey('hot-search-周杰伦')), findsOneWidget);

    await tester.enterText(find.byType(TextField), '周');
    await tester.pump();

    expect(find.text('搜索「周」'), findsOneWidget);
    expect(find.byKey(const ValueKey('search-suggestion-周杰伦')), findsOneWidget);
    expect(find.text('单曲'), findsNothing);
  });
}
