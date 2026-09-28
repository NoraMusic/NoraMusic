import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' as signing;
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';

class UpdateRepository {
  UpdateRepository(
    this.cloud, {
    this.publicKey = const String.fromEnvironment('NORA_UPDATE_PUBLIC_KEY'),
  });
  final CloudRepository cloud;
  final String publicKey;
  static const native = MethodChannel('noramusic/system');
  static const supportedAbis = {'armeabi-v7a', 'arm64-v8a'};

  Future<Map<String, dynamic>> appInfo(ServiceCall call) async {
    final result = await call.wait(
      native.invokeMapMethod<String, dynamic>('appInfo'),
    );
    return result ?? <String, dynamic>{};
  }

  static String signatureMessage(Map<String, dynamic> release) =>
      'android\n${release['version']}\n${release['minSupportedVersion']}\n'
      '${release['sha256']}\n${release['sizeBytes']}';

  Future<void> verify(Map<String, dynamic> release) async {
    try {
      final abi = release['abi'];
      final key = base64Decode(publicKey);
      final signature = base64Decode(release['signature'] as String);
      if ((abi != 'armeabi-v7a' && abi != 'arm64-v8a' && abi != 'universal') ||
          key.length != 32 ||
          signature.length != 64 ||
          release['sizeBytes'] is! int ||
          (release['sizeBytes'] as int) <= 0 ||
          (release['sizeBytes'] as int) > 256 * 1024 * 1024 ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(release['sha256'] as String)) {
        throw const FormatException();
      }
      final valid = await signing.Ed25519().verify(
        utf8.encode(signatureMessage(release)),
        signature: signing.Signature(
          signature,
          publicKey: signing.SimplePublicKey(
            key,
            type: signing.KeyPairType.ed25519,
          ),
        ),
      );
      if (!valid) throw const FormatException();
    } catch (_) {
      throw const ServiceFailure('UNTRUSTED_UPDATE');
    }
  }

  Future<Map<String, dynamic>> check(ServiceCall call) async {
    final info = await appInfo(call);
    final version = info['version'];
    final abi = info['abi'];
    if (version is! String) {
      throw const ServiceFailure('INVALID_RESPONSE');
    }
    if (abi is! String || !supportedAbis.contains(abi)) {
      throw const ServiceFailure('UNSUPPORTED_ABI');
    }
    final result = object(
      await cloud.request(
        'GET',
        ['updates'],
        call,
        authenticated: false,
        query: {'platform': 'android', 'currentVersion': version, 'abi': abi},
      ),
    );
    if (result['available'] == false) return result;
    if (result['abi'] is! String ||
        !{...supportedAbis, 'universal'}.contains(result['abi'])) {
      throw const ServiceFailure('INVALID_RESPONSE');
    }
    await verify(result);
    call.check();
    return result;
  }

  Future<String> download(
    Map<String, dynamic> release,
    ServiceCall call,
  ) async {
    await verify(release);
    final data = (await cloud.request(
      'GET',
      ['updates', 'assets', release['assetId'] as String],
      call,
      authenticated: false,
      responseType: ResponseType.bytes,
      maxBytes: release['sizeBytes'] as int,
    ) as List).cast<int>();
    if (data.length != release['sizeBytes'] ||
        sha256.convert(data).toString() != release['sha256']) {
      throw const ServiceFailure('UNTRUSTED_UPDATE');
    }
    call.check();
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/noramusic-update.apk');
    await file.writeAsBytes(data, flush: true);
    if (call.cancelled) {
      await file.delete();
      call.check();
    }
    return file.path;
  }

  Future<void> install(String path, ServiceCall call) async {
    call.check();
    // Native code additionally verifies the package name and signing certificate.
    await native.invokeMethod<void>('installUpdate', {'path': path});
    call.check();
  }

  Future<Map<String, dynamic>> diagnostics(ServiceCall call) async {
    final info = await appInfo(call);
    await call.wait(cloud.ready);
    final database = await cloud.store.customSelect('PRAGMA quick_check').get();
    return {
      'appVersion': info['version'],
      'abi': info['abi'],
      'androidSdk': info['sdk'],
      'databaseVersion': cloud.store.schemaVersion,
      'databaseHealthy':
          database.isNotEmpty && database.first.data.values.first == 'ok',
      'cloudConfigured': cloud.base != null,
      'signedIn': cloud.loggedIn,
      'microphonePermission': info['microphonePermission'],
    };
  }
}
