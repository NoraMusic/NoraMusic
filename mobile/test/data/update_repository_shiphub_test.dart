import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/services/update_repository.dart';

class _FakeCloud extends Fake implements CloudRepository {}

void main() {
  const sha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

  Map<String, dynamic> shipHubData({String? signature}) => {
    'app_id': 'noramusic',
    'has_update': true,
    'force_update': false,
    'min_supported_version': '0.1.0',
    'latest_version': '1.2.3',
    'tag_name': 'v1.2.3',
    'channel': 'stable',
    'changelog': 'notes',
    'asset': {
      'file_name': 'nora-music-1.2.3-armeabi-v7a.apk',
      'platform': 'android',
      'arch': 'armv7',
      'size_bytes': 1024,
      'sha256': sha,
      'storage': 'local',
      'download_url': 'https://hub.example.com/api/v1/dl/token',
      'expires_at': '2026-12-13T09:00:00Z',
      if (signature != null) 'signature': signature,
    },
  };

  test('maps ShipHub latest response to release metadata', () {
    final release = UpdateRepository.fromShipHub(shipHubData(signature: 'sig'));
    expect(release['source'], 'shiphub');
    expect(release['signatureFormat'], 'v2');
    expect(release['available'], isTrue);
    expect(release['upToDate'], isFalse);
    expect(release['abi'], 'armeabi-v7a');
    expect(release['version'], '1.2.3');
    expect(release['sizeBytes'], 1024);
    expect(release['downloadUrl'], 'https://hub.example.com/api/v1/dl/token');
    expect(release['signature'], 'sig');
  });

  test('reports no release when ShipHub has no matching asset', () {
    final release = UpdateRepository.fromShipHub({
      'app_id': 'noramusic',
      'has_update': false,
      'channel': 'stable',
    });
    expect(release['available'], isFalse);
  });

  test('v2 signature message excludes the minimum version', () {
    final message = UpdateRepository.signatureMessage(
      UpdateRepository.fromShipHub(shipHubData()),
    );
    expect(message, 'nora-update-v2\nandroid\n1.2.3\n$sha\n1024');
  });

  test('verifies v2 signatures and rejects tampering', () async {
    final algorithm = Ed25519();
    final pair = await algorithm.newKeyPair();
    final publicKey = await pair.extractPublicKey();
    final message = 'nora-update-v2\nandroid\n1.2.3\n$sha\n1024';
    final signature = await algorithm.sign(utf8.encode(message), keyPair: pair);
    final repository = UpdateRepository(
      _FakeCloud(),
      publicKey: base64Encode(publicKey.bytes),
      shipHubUrl: 'https://hub.example.com',
    );
    expect(repository.usesShipHub, isTrue);

    final release = UpdateRepository.fromShipHub(
      shipHubData(signature: base64Encode(signature.bytes)),
    );
    await repository.verify(release);

    await expectLater(
      repository.verify({...release, 'sizeBytes': 2048}),
      throwsA(isA<ServiceFailure>()),
    );
    // v2 signatures must not validate as legacy v1 releases.
    await expectLater(
      repository.verify({...release, 'signatureFormat': null}),
      throwsA(isA<ServiceFailure>()),
    );
  });

  test('ignores non-https ShipHub addresses', () {
    expect(
      UpdateRepository(_FakeCloud(), shipHubUrl: 'http://hub.example.com').usesShipHub,
      isFalse,
    );
    expect(UpdateRepository(_FakeCloud(), shipHubUrl: '').usesShipHub, isFalse);
  });
}
