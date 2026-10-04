import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' as signing;
import 'package:drift/native.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/data/services/update_repository.dart';

import 'test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('slow update downloads get a size-aware deadline', () {
    expect(
      UpdateRepository.downloadTimeoutFor(50 * 1024 * 1024),
      const Duration(minutes: 9),
    );
    expect(
      UpdateRepository.downloadTimeoutFor(256 * 1024 * 1024),
      const Duration(minutes: 30),
    );
  });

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
      'abi': 'arm64-v8a',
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

  test(
    'check sends the device ABI and verifies the selected release',
    () async {
      final key = await signing.Ed25519().newKeyPair();
      final public = await key.extractPublicKey();
      final manifest = <String, dynamic>{
        'upToDate': false,
        'version': '1.2.3',
        'abi': 'arm64-v8a',
        'minSupportedVersion': '1.0.0',
        'sha256': sha256.convert([1, 2, 3]).toString(),
        'sizeBytes': 3,
      };
      final signature = await signing.Ed25519().sign(
        utf8.encode(UpdateRepository.signatureMessage(manifest)),
        keyPair: key,
      );
      manifest['signature'] = base64Encode(signature.bytes);
      final adapter = FakeAdapter((request) async {
        expect(request.uri.queryParameters['platform'], 'android');
        expect(request.uri.queryParameters['currentVersion'], '1.0.0');
        expect(request.uri.queryParameters['abi'], 'arm64-v8a');
        return success(manifest);
      });
      final http = Dio(
        BaseOptions(validateStatus: (status) => status != null && status < 600),
      )..httpClientAdapter = adapter;
      final cloud = CloudRepository(
        CloudStore(NativeDatabase.memory()),
        MemorySecrets(),
        http: http,
      );
      await cloud.ready;
      await cloud.configure('https://example.invalid');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(UpdateRepository.native, (call) async {
        if (call.method == 'appInfo') {
          return {'version': '1.0.0', 'abi': 'arm64-v8a'};
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(UpdateRepository.native, null);
        cloud.dispose();
      });

      final call = ServiceCall();
      addTearDown(call.finish);
      final result = await UpdateRepository(
        cloud,
        publicKey: base64Encode(public.bytes),
      ).check(call);
      expect(result['abi'], 'arm64-v8a');
      expect(adapter.requests, hasLength(1));
    },
  );

  test('diagnostics uses a bounded lightweight database probe', () async {
    final cloud = CloudRepository(
      CloudStore(NativeDatabase.memory()),
      MemorySecrets(),
    );
    await cloud.ready;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(UpdateRepository.native, (call) async {
      if (call.method == 'appInfo') {
        return {
          'version': '1.0.0',
          'abi': 'arm64-v8a',
          'sdk': 35,
          'microphonePermission': true,
        };
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(UpdateRepository.native, null);
      cloud.dispose();
    });

    final call = ServiceCall(timeout: const Duration(seconds: 5));
    addTearDown(call.finish);
    final report = await UpdateRepository(cloud).diagnostics(call);
    expect(report['databaseHealthy'], isTrue);
    expect(report['databaseVersion'], 1);
  });
}
