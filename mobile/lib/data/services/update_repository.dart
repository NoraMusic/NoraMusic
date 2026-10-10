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

/// 远程更新链路：查版本、验签、断点续传下载 APK、复核摘要并调起安装。
class UpdateRepository {
  /// 绑定云仓库；[publicKey] 为验签用 Ed25519 公钥（base64，编译期注入）。
  UpdateRepository(
    this.cloud, {
    this.publicKey = const String.fromEnvironment('NORA_UPDATE_PUBLIC_KEY'),
  });
  final CloudRepository cloud;
  final String publicKey;
  static const native = MethodChannel('noramusic/system');
  /// 支持按 ABI 分发更新的架构白名单。
  static const supportedAbis = {'armeabi-v7a', 'arm64-v8a'};

  /// 给慢速自建服务器留足传输签名 APK 的时间：按 1 Mbps 有效吞吐估算，
  /// 加上建连余量，并设上下限，保证卡死的请求最终仍会超时失败。
  static Duration downloadTimeoutFor(Object? rawSize) {
    final size = rawSize is int && rawSize > 0 ? rawSize : 64 * 1024 * 1024;
    final transferSeconds = (size / 125000).ceil();
    final seconds = (transferSeconds + 120).clamp(5 * 60, 30 * 60).toInt();
    return Duration(seconds: seconds);
  }

  /// 从原生通道读取应用版本、ABI 等信息。
  Future<Map<String, dynamic>> appInfo(ServiceCall call) async {
    final result = await call.wait(
      native.invokeMapMethod<String, dynamic>('appInfo'),
    );
    return result ?? <String, dynamic>{};
  }

  /// 参与 Ed25519 签名的规范消息：固定字段顺序，防止签名内容歧义。
  static String signatureMessage(Map<String, dynamic> release) =>
      'android\n${release['version']}\n${release['minSupportedVersion']}\n'
      '${release['sha256']}\n${release['sizeBytes']}';

  /// 校验发布元数据：ABI、大小范围、sha256 格式与签名逐一验证，
  /// 任何不符统一抛 UNTRUSTED_UPDATE，避免部分校验被绕过。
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

  /// 查询是否有新版本；有更新时先验签再返回发布元数据。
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

  /// 下载入口：先复验签名，再用独立进度跟踪器执行流式下载。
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

  /// 断点续传核心：写 .part 临时文件并按 Range 续传；优先走直链、
  /// 失败退回云通道，仅对网络类错误有限重试；完成后复核字节数与
  /// sha256，通过才改名为正式 APK，取消时删除残留文件。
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

  /// 分块流式计算文件 sha256，避免把整个 APK 读进内存。
  Future<String> _sha256File(File file) async {
    final sink = AccumulatorSink<Digest>();
    final input = sha256.startChunkedConversion(sink);
    await for (final chunk in file.openRead()) {
      input.add(chunk);
    }
    input.close();
    return sink.events.single.toString();
  }

  /// 调起原生安装；Dart 侧只传路径。
  Future<void> install(String path, ServiceCall call) async {
    call.check();
    // 原生代码还会复核包名与签名证书，双重防篡改。
    await native.invokeMethod<void>('installUpdate', {'path': path});
    call.check();
  }

  /// 收集设置页诊断信息；数据库探测刻意轻量并带独立超时。
  Future<Map<String, dynamic>> diagnostics(ServiceCall call) async {
    final info = await appInfo(call);
    await call.wait(cloud.ready);
    // 完整 PRAGMA quick_check 可能长时间排在写事务后面，让设置页看起来卡死。
    // 诊断必须尽力而为：改用带 3 秒超时的小探测，失败就报告不健康状态，
    // 绝不无限阻塞 UI。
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
