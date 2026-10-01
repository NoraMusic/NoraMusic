import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

void main() {
  test('together notification preferences persist and restore', () async {
    final persistence = LibraryPersistence();
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    addTearDown(() {
      container.dispose();
      persistence.dispose();
    });

    final notifier = container.read(settingsProvider.notifier);
    expect(container.read(settingsProvider).togetherChatNotifications, isFalse);
    expect(
      container.read(settingsProvider).togetherApprovalNotifications,
      isTrue,
    );

    await notifier.setTogetherChatNotifications(true);
    await notifier.setTogetherApprovalNotifications(false);
    expect(container.read(settingsProvider).togetherChatNotifications, isTrue);
    expect(
      container.read(settingsProvider).togetherApprovalNotifications,
      isFalse,
    );
    expect(persistence.read('notification-settings'), {
      'togetherChat': true,
      'togetherApproval': false,
    });
  });
}
