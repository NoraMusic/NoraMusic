import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/settings/presentation/permission_onboarding.dart';

void main() {
  test('old clients without a completion marker see the guide', () {
    expect(shouldShowPermissionOnboarding(completedVersion: null), isTrue);
  });

  test('completed guide does not repeat for the same version', () {
    expect(
      shouldShowPermissionOnboarding(
        completedVersion: permissionOnboardingVersion,
      ),
      isFalse,
    );
  });
}
