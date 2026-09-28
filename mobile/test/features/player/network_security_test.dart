import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

void main() {
  test('all builds permit HTTP media without weakening certificate trust', () {
    final config = XmlDocument.parse(
      File('android/app/src/main/res/xml/catalog_network_security.xml')
          .readAsStringSync(),
    );
    expect(
      config
          .findAllElements('base-config')
          .single
          .getAttribute('cleartextTrafficPermitted'),
      'true',
    );
    expect(config.findAllElements('trust-anchors'), isEmpty);
    final manifest = XmlDocument.parse(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
    );
    expect(
      manifest
          .findAllElements('application')
          .single
          .getAttribute(
            'networkSecurityConfig',
            namespace: 'http://schemas.android.com/apk/res/android',
          ),
      '@xml/catalog_network_security',
    );
  });
}
