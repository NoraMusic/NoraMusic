import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' as signing;
import 'package:convert/convert.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/core/services/download_progress.dart';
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

  /// Gives slow self-hosted servers enough time to transfer a signed APK.
  /// The estimate assumes only 1 Mbps of effective throughput, plus a setup
  /// allowance, and is capped so a stalled request still eventually fails.
  static Duration downloadTimeoutFor(Object? rawSize) {
    final size = rawSize is int && rawSize > 0 ? rawSize : 64 * 1024 * 1024;
    final transferSeconds = (size / 125000).ceil();
    final seconds = (transferSeconds + 120).clamp(5 * 60, 30 * 60).toInt();
    return Duration(seconds: seconds);
  }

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
    ServiceCall call, {
    DownloadProgressCallback? onProgress,
  }) async {
    await verify(release);
    final tracker = DownloadProgressTracker(release['sizeBytes'] as int, onProgress);
    tracker.restart();
    try {
      return await _download(release, call, tracker);
    } finally {
      tracker.dispose();
    }
  }

  Future<String> _download(
    Map<String, dynamic> release,
    ServiceCall call,
    DownloadProgressTracker tracker,
  ) async {
    final dir = await getTemporaryDirectory();
    final size = release['sizeBytes'] as int;
    final assetId = release['assetId'] as String;
    final remoteUrl = release['downloadUrl'];
    final partial = File('${dir.path}/noramusic-update.apk.part');
    final file = File('${dir.path}/noramusic-update.apk');
    var offset = await partial.exists() ? await partial.length() : 0;
    if (offset > size) {
      await partial.delete();
      offset = 0;
    }
    var attempts = 0;
    var directUrl = remoteUrl is String && remoteUrl.startsWith('https://')
        ? Uri.tryParse(remoteUrl)
        : null;
    tracker.restart(receivedBytes: offset);
    while (offset < size) {
      call.check();
      try {
        final file = await partial.open(mode: FileMode.append);
        var received = offset;
        try {
          await cloud.request(
            'GET',
            ['updates', 'assets', assetId],
            call,
            authenticated: false,
            headers: {if (offset > 0) 'Range': 'bytes=$offset-'},
            onChunk: (chunk) async {
              await file.writeFrom(chunk);
              received += chunk.length;
              tracker.update(received);
            },
            responseType: ResponseType.bytes,
            maxBytes: size - offset,
            receiveTimeout: const Duration(minutes: 2),
            rawTarget: directUrl,
            followRedirects: true,
          );
        } finally {
          await file.close();
        }
        final nextOffset = await partial.length();
        if (nextOffset <= offset || nextOffset > size) {
          throw const ServiceFailure('STREAM_INTERRUPTED');
        }
        offset = nextOffset;
        attempts = 0;
      } on ServiceFailure catch (error) {
        if (directUrl != null) {
          directUrl = null;
          offset = await partial.length();
          tracker.restart(receivedBytes: offset);
          continue;
        }
        offset = await partial.length();
        if (call.timedOut ||
            attempts >= 2 ||
            !{
              'TIMEOUT',
              'NETWORK_UNAVAILABLE',
              'STREAM_INTERRUPTED',
            }.contains(error.code)) {
          rethrow;
        }
        attempts++;
        await call.wait(Future<void>.delayed(const Duration(seconds: 2)));
        tracker.restart(receivedBytes: offset);
      }
    }
    call.check();
    tracker.update(size);
    tracker.setPhase(DownloadPhase.verifying);
    final digest = await _sha256File(partial);
    if (await partial.length() != size || digest != release['sha256']) {
      await partial.delete();
      throw const ServiceFailure('UNTRUSTED_UPDATE');
    }
    if (await file.exists()) await file.delete();
    await partial.rename(file.path);
    if (call.cancelled) {
      await file.delete();
      call.check();
    }
    return file.path;
  }

  Future<String> _sha256File(File file) async {
    final sink = AccumulatorSink<Digest>();
    final input = sha256.startChunkedConversion(sink);
    await for (final chunk in file.openRead()) {
      input.add(chunk);
    }
    input.close();
    return sink.events.single.toString();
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
    // A full PRAGMA quick_check can wait behind a long-running write and make
    // the settings page look frozen. Diagnostics must stay best effort, so use
    // a small probe with its own deadline and report an unhealthy/unknown state
    // instead of blocking the UI indefinitely.
    var databaseHealthy = false;
    try {
      final database = await cloud.store
          .customSelect('SELECT 1 AS health_probe')
          .get()
          .timeout(const Duration(seconds: 3));
      databaseHealthy =
          database.isNotEmpty && database.first.data['health_probe'] == 1;
    } catch (_) {
      databaseHealthy = false;
    }
    return {
      'appVersion': info['version'],
      'abi': info['abi'],
      'androidSdk': info['sdk'],
      'databaseVersion': cloud.store.schemaVersion,
      'databaseHealthy': databaseHealthy,
      'cloudConfigured': cloud.base != null,
      'signedIn': cloud.loggedIn,
    };
  }
}
