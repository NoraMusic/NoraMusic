import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/app/app_config.dart';
import 'package:noramusic/app/app_container.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';

void main() {
  test('cloud endpoint is optional and services come from AppContainer', () {
    final config = AppConfig.fromEnvironment();
    expect(config.cloudBaseUrl, isNull);

    final app = AppContainer(
      config: config,
      logger: AppLogger(write: (_) {}),
    );
    final scope = ProviderContainer(
      overrides: [appContainerProvider.overrideWithValue(app)],
    );
    addTearDown(scope.dispose);
    expect(scope.read(appContainerProvider), same(app));
  });

  test('logger never prints exception messages', () {
    final entries = <String>[];
    final logger = AppLogger(write: entries.add);
    logger.record('startup', StateError('secret-value'));

    expect(entries, hasLength(1));
    expect(entries.single, contains('startup'));
    expect(entries.single, isNot(contains('secret-value')));
  });
}
