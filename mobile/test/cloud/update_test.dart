import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' as signing;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/data/services/update_repository.dart';

import 'test_support.dart';

void main() {
  test('update trust covers version, minimum version, size and hash', () async {
    final key = await signing.Ed25519().newKeyPair();
    final public = await key.extractPublicKey();
    final cloud = CloudRepository(
      CloudStore(NativeDatabase.memory()),
      MemorySecrets(),
    );
    await cloud.ready;
    addTearDown(cloud.dispose);
    final repository = UpdateRepository(
      cloud,
      publicKey: base64Encode(public.bytes),
    );
    final manifest = <String, dynamic>{
      'version': '1.2.3',
      'minSupportedVersion': '1.0.0',
      'sha256': sha256.convert([1, 2, 3]).toString(),
      'sizeBytes': 3,
    };
    final signature = await signing.Ed25519().sign(
      utf8.encode(UpdateRepository.signatureMessage(manifest)),
      keyPair: key,
    );
    manifest['signature'] = base64Encode(signature.bytes);
    await repository.verify(manifest);
    for (final entry in {
      'version': '1.2.4',
      'minSupportedVersion': '0.1.0',
      'sha256': sha256.convert([3, 2, 1]).toString(),
      'sizeBytes': 4,
    }.entries) {
      await expectLater(
        repository.verify({...manifest, entry.key: entry.value}),
        throwsA(isA<ServiceFailure>()),
      );
    }
    await expectLater(
      UpdateRepository(cloud).verify(manifest),
      throwsA(isA<ServiceFailure>()),
    );
  });
}
