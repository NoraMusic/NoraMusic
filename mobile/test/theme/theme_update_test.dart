import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/theme_about_pages.dart';
import 'package:noramusic/features/theme_store/application/theme_store_controller.dart';
import 'package:noramusic/features/theme_store/domain/theme_store_item.dart';
import 'package:noramusic/features/theme_store/domain/theme_update.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/app_theme.dart';

class FixedStore extends ThemeStoreController {
  FixedStore(this.initial);
  final ThemeStoreState initial;

  @override
  ThemeStoreState build() => initial;

  @override
  Future<void> checkAndUpdateInstalledThemes() async {}
}

ThemeStoreItem item({
  String version = '2.0.0',
  String serverThemeId = 'thm_abc',
  String base = 'https://music.example/',
  String instanceId = 'instance-a',
}) => ThemeStoreItem(
  id: 'remote-latest',
  name: 'Latest',
  description: '',
  author: 'Test',
  version: version,
  previewColors: const [],
  downloadUrl: 'api/v1/themes/thm_abc/versions/$version/download',
  remoteMetadata: {
    'base': base,
    'instanceId': instanceId,
    'serverThemeId': serverThemeId,
    'version': version,
    'sha256': 'a' * 64,
  },
);

Map<String, dynamic> installed({
  String version = '1.2.3',
  String serverThemeId = 'thm_abc',
  String base = 'https://music.example/',
  String instanceId = 'instance-a',
}) => {
  'base': base,
  'instanceId': instanceId,
  'serverThemeId': serverThemeId,
  'version': version,
  'sha256': 'b' * 64,
};

void main() {
  test('semantic versions compare numeric components', () {
    expect(isNewerThemeVersion('1.10.0', '1.9.9'), isTrue);
    expect(isNewerThemeVersion('2.0.0', '2.0.0'), isFalse);
    expect(isNewerThemeVersion('1.0.9', '1.1.0'), isFalse);
    expect(isNewerThemeVersion('v2.0.0', '1.0.0'), isFalse);
  });

  test('only the same server theme can be upgraded', () {
    expect(isThemeUpgrade(installed(), item()), isTrue);
    expect(
      isThemeUpgrade(installed(base: 'https://other.example/'), item()),
      isFalse,
    );
    expect(
      isThemeUpgrade(installed(instanceId: 'instance-b'), item()),
      isFalse,
    );
    expect(
      isThemeUpgrade(installed(serverThemeId: 'thm_other'), item()),
      isFalse,
    );
    expect(isThemeUpgrade(null, item()), isFalse);
  });

  testWidgets('installed theme shows upgrade instead of delete', (
    tester,
  ) async {
    final persistence = LibraryPersistence();
    final remoteTokens = noraLightTokens.copyWith(
      id: 'remote-old',
      name: 'Remote old',
    );
    await persistence.write('app-theme-installed', {
      'items': [
        {
          'id': 'remote-old',
          'source': 'remote',
          'bundle': remoteTokens.toJson(),
          'remoteMetadata': installed(),
        },
      ],
    });
    final latest = item();
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        themeStoreControllerProvider.overrideWith(
          () => FixedStore(
            ThemeStoreState(
              themes: [latest],
              availableUpdates: {'remote-old': latest},
            ),
          ),
        ),
      ],
    );
    addTearDown(() {
      container.dispose();
      persistence.dispose();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const ThemeSettingsPage(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('升级'), findsOneWidget);
    expect(find.byTooltip('卸载'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
