import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/features/profile/application/user_avatar_presets.dart';
import 'package:noramusic/features/profile/application/user_avatar_provider.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_picker_sheet.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_widget.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

import '../player/playback_test_support.dart' show FakeCloud;

void main() {
  test('built-in avatar presets have unique IDs and deterministic defaults', () {
    expect(kBuiltInUserAvatars.length, greaterThanOrEqualTo(12));
    final ids = kBuiltInUserAvatars.map((p) => p.id).toSet();
    expect(ids.length, kBuiltInUserAvatars.length);

    final first = stableDefaultAvatarPreset('usr_demo_001');
    final second = stableDefaultAvatarPreset('usr_demo_001');
    expect(first.id, second.id);

    final next = randomUserAvatarPreset(
      excludeId: first.id,
      rng: math.Random(42),
    );
    expect(next.id, isNot(first.id));
  });

  testWidgets('avatar picker sheet renders and selects built-in presets in light and dark modes', (
    tester,
  ) async {
    Future<void> verifyTheme(ThemeData theme, {double textScale = 1.0}) async {
      final cloud = FakeCloud();
      addTearDown(cloud.dispose);

      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [cloudRepositoryProvider.overrideWithValue(cloud)],
          child: MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: Builder(
                  builder: (context) => GestureDetector(
                    onTap: () => showUserAvatarPickerSheet(context),
                    child: const UserAvatarWidget(size: 44),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open avatar picker sheet.
      await tester.tap(find.byType(UserAvatarWidget));
      await tester.pumpAndSettle();

      expect(find.text('更换头像'), findsOneWidget);
      expect(find.text('上传头像'), findsOneWidget);
      expect(find.text('随机一个'), findsOneWidget);
      expect(find.text('内置头像'), findsOneWidget);

      // Select a specific built-in preset.
      await tester.tap(find.text('晴空耳机'));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
      expect(container.read(userAvatarProvider).presetId, 'headphones_sky');
      expect(container.read(userAvatarProvider).isExplicitPreset, isTrue);

      // Tap randomize button and ensure it switches to another preset.
      await tester.tap(find.text('随机一个'));
      await tester.pumpAndSettle();
      expect(
        container.read(userAvatarProvider).presetId,
        isNot('headphones_sky'),
      );

      // Close sheet before next theme run.
      Navigator.of(tester.element(find.text('更换头像'))).pop();
      await tester.pumpAndSettle();
    }

    await verifyTheme(const NoraLightTheme().build());
    await verifyTheme(const NoraDarkTheme().build(), textScale: 1.3);
  });
}
