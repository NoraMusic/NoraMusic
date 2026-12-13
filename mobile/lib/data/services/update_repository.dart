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
///
/// 编译期注入 `NORA_SHIPHUB_URL` 时走 ShipHub 分发（v2 签名），
/// 否则沿用已配置的自建云服务器 `/updates` 通道（v1 签名）。
class UpdateRepository {
  /// 绑定云仓库；[publicKey] 为验签用 Ed25519 公钥（base64，编译期注入）。
  UpdateRepository(
    this.cloud, {
    this.publicKey = const String.fromEnvironment('NORA_UPDATE_PUBLIC_KEY'),
    this.shipHubUrl = const String.fromEnvironment('NORA_SHIPHUB_URL'),
    this.shipHubAppId = const String.fromEnvironment(
      'NORA_SHIPHUB_APP_ID',
      defaultValue: 'noramusic',
    ),
  });
  final CloudRepository cloud;
  final String publicKey;
  /// ShipHub 服务根地址（仅接受 https）；为空时不启用 ShipHub。
  final String shipHubUrl;
  /// ShipHub `apps.yaml` 中的应用 ID。
  final String shipHubAppId;
  static const native = MethodChannel('noramusic/system');
  /// 支持按 ABI 分发更新的架构白名单。
  static const supportedAbis = {'armeabi-v7a', 'arm64-v8a'};
  /// Android ABI → ShipHub arch。
  static const shipHubArchByAbi = {'arm64-v8a': 'arm64', 'armeabi-v7a': 'armv7'};
  static const _abiByShipHubArch = {
    'arm64': 'arm64-v8a',
    'armv7': 'armeabi-v7a',
    'universal': 'universal',
  };

  /// 已配置且合法的 ShipHub 根地址；非 https、无主机或带凭据一律视为未配置。
  Uri? get shipHubBase {
    final raw = shipHubUrl.trim();
    if (raw.isEmpty || shipHubAppId.trim().isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri;
  }

  /// 是否通过 ShipHub 检查与下载更新。
  bool get usesShipHub => shipHubBase != null;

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
  /// v2（ShipHub）不含最低版本，并以域标记开头，与 v1 签名互不可重放。
  static String signatureMessage(Map<String, dynamic> release) =>
      release['signatureFormat'] == 'v2'
      ? 'nora-update-v2\nandroid\n${release['version']}\n'
            '${release['sha256']}\n${release['sizeBytes']}'
      : 'android\n${release['version']}\n${release['minSupportedVersion']}\n'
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
    final result = usesShipHub
        ? await _queryShipHub(call, version, abi)
        : object(
            await cloud.request(
              'GET',
              ['updates'],
              call,
              authenticated: false,
              query: {
                'platform': 'android',
                'currentVersion': version,
                'abi': abi,
              },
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

  /// 向 ShipHub 查询最新稳定版，并转换为与自建通道一致的发布元数据。
  Future<Map<String, dynamic>> _queryShipHub(
    ServiceCall call,
    String version,
    String abi,
  ) async {
    final base = shipHubBase;
    final arch = shipHubArchByAbi[abi];
    if (base == null) throw const ServiceFailure('INVALID_SERVER_URL');
    if (arch == null) throw const ServiceFailure('UNSUPPORTED_ABI');
    final target = base.replace(
      pathSegments: [
        ...base.pathSegments.where((segment) => segment.isNotEmpty),
        'api',
        'v1',
        'apps',
        shipHubAppId.trim(),
        'updates',
        'latest',
      ],
      queryParameters: {
        'platform': 'android',
        'arch': arch,
        'channel': 'stable',
        'current_version': version,
      },
    );
    final data = await cloud.request(
      'GET',
      const [],
      call,
      authenticated: false,
      rawTarget: target,
    );
    return fromShipHub(object(data));
  }

  /// 把 ShipHub `updates/latest` 的 `data` 映射为本地统一的发布元数据。
  /// 没有匹配安装包时返回 `available: false`。
  static Map<String, dynamic> fromShipHub(Map<String, dynamic> data) {
    final asset = data['asset'];
    final latest = data['latest_version'];
    if (asset is! Map<String, dynamic> || latest is! String || latest.isEmpty) {
      return {'available': false, 'source': 'shiphub'};
    }
    final arch = asset['arch'];
    return {
      'source': 'shiphub',
      'signatureFormat': 'v2',
      'available': true,
      'upToDate': data['has_update'] != true,
      'forceUpdate': data['force_update'] == true,
      'version': latest,
      'minSupportedVersion': data['min_supported_version'] ?? '',
      'releaseNotes': data['changelog'] ?? '',
      'abi': _abiByShipHubArch[arch] ?? arch,
      'assetId': asset['sha256'],
      'fileName': asset['file_name'],
      'sha256': asset['sha256'],
      'sizeBytes': asset['size_bytes'],
      'signature': asset['signature'] ?? '',
      'downloadUrl': asset['download_url'],
      'expiresAt': asset['expires_at'],
    };
  }

  /// ShipHub 下载链接短时有效：续传前重新查询拿新链接，
  /// 并要求版本、摘要与大小不变，否则已下载的部分不可续用。
  Future<Uri> _refreshShipHubLink(
    Map<String, dynamic> release,
    ServiceCall call,
  ) async {
    final info = await appInfo(call);
    final version = info['version'];
    final abi = info['abi'];
    if (version is! String || abi is! String) {
      throw const ServiceFailure('INVALID_RESPONSE');
    }
    final fresh = await _queryShipHub(call, version, abi);
    if (fresh['available'] == false ||
        fresh['version'] != release['version'] ||
        fresh['sha256'] != release['sha256'] ||
        fresh['sizeBytes'] != release['sizeBytes']) {
      throw const ServiceFailure('INVALID_RESPONSE');
    }
    return _httpsUri(fresh['downloadUrl']) ??
        (throw const ServiceFailure('UNTRUSTED_ORIGIN'));
  }

  static Uri? _httpsUri(Object? value) =>
      value is String && value.startsWith('https://') ? Uri.tryParse(value) : null;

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
    final shipHub = release['source'] == 'shiphub';
    var directUrl = _httpsUri(remoteUrl);
    if (shipHub && directUrl == null) {
      throw const ServiceFailure('UNTRUSTED_ORIGIN');
    }
    // ShipHub 链接过期会返回 403/410（映射为 INVALID_RESPONSE），同样重取链接重试。
    final retryable = {
      'TIMEOUT',
      'NETWORK_UNAVAILABLE',
      'STREAM_INTERRUPTED',
      if (shipHub) ...{'INVALID_RESPONSE', 'RATE_LIMITED'},
    };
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
        if (!shipHub && directUrl != null) {
          // 自建通道：直链失败退回云服务器中转。
          directUrl = null;
          offset = await partial.length();
          tracker.restart(receivedBytes: offset);
          continue;
        }
        offset = await partial.length();
        if (call.timedOut ||
            attempts >= 2 ||
            !retryable.contains(error.code)) {
          rethrow;
        }
        attempts++;
        await call.wait(Future<void>.delayed(const Duration(seconds: 2)));
        if (shipHub) directUrl = await _refreshShipHubLink(release, call);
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
