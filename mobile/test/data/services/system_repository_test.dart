import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/services/system_repository.dart';

void main() {
  test(
    'permission status maps system flags and treats missing flags as off',
    () {
      final status = SystemPermissionStatus.fromMap({
        'notifications': true,
        'mediaNotification': true,
        'microphone': true,
        'overlay': false,
        'background': true,
      });

      expect(status.notifications, isTrue);
      expect(status.mediaNotification, isTrue);
      expect(status.microphone, isTrue);
      expect(status.overlay, isFalse);
      expect(status.background, isTrue);
      expect(status.storage, isFalse);
    },
  );
}
