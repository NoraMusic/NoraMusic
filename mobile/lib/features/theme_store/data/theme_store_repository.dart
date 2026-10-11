import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/core/services/download_progress.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/features/theme_store/domain/theme_store_item.dart';
import 'package:noramusic/theme/theme_package.dart';
import 'package:path_provider/path_provider.dart';

/// 主题商店数据仓库接口：拉取在线主题列表，并把主题包下载到本地临时文件。
abstract class ThemeStoreRepository {
  /// 获取当前连接的后端可用的主题列表；后端不支持或未配置时抛出 ServiceFailure。
  Future<List<ThemeStoreItem>> fetchThemes();
  /// 下载指定主题包并返回本地临时文件的 `file://` 地址；下载失败或校验不通过时抛异常。
  Future<String> downloadTheme(String themeId, {DownloadProgressCallback? onProgress});
}

/// 基于云同步后端（CloudRepository）的主题商店实现。
///
/// 所有远端响应都先做能力协商与逐字段校验，并通过 generation 机制检测后端连接切换，
/// 防止把 A 服务器上的主题包列表或文件误用到 B 服务器。
class BackendThemeStoreRepository implements ThemeStoreRepository {
  /// 以云仓库作为唯一网络通道构造实现。
  BackendThemeStoreRepository(this.cloud);
  final CloudRepository cloud;
  /// 最近一次 fetchThemes 成功的条目缓存，供 downloadTheme 按 id 反查远程元数据。
  final _items = <String, ThemeStoreItem>{};
  /// 成功拉取列表时的后端连接代次；下载全程校验它以避免使用过期的主题列表。
  int? _generation;

  /// 拉取主题列表：
  /// 1. 先经 capabilities 确认后端是 NoraMusic v1、主题服务已启用且支持 schema v2；
  /// 2. 逐条强校验 id/version/sha256/sizeBytes 的格式与取值范围，任何一条不合法即整批拒绝，
  ///    避免残缺数据进入后续下载与安装链路；
  /// 3. 本地 id 由 base、实例标识、服务端主题 ID、版本和摘要派生（stableId），
  ///    保证同一主题在不同后端下不会互相串号；
  /// 4. 结束时复查 generation，确认结果未跨越后端连接切换。
  @override
  Future<List<ThemeStoreItem>> fetchThemes() async {
    final call = ServiceCall();
    try {
      await call.wait(cloud.ready);
      if (cloud.base == null) {
        throw const ServiceFailure('CLOUD_NOT_CONFIGURED');
      }
      final generation = cloud.generation;
      final caps = object(
        await cloud.request(
          'GET',
          ['capabilities'],
          call,
          authenticated: false,
        ),
      );
      if (caps['service'] != 'noramusic' ||
          caps['apiVersion'] != 'v1' ||
          caps['serverInstanceId'] is! String) {
        throw const ServiceFailure('THEMES_UNSUPPORTED');
      }
      final policy = object(caps['themes']);
      if (policy['enabled'] != true) {
        throw const ServiceFailure('THEMES_DISABLED');
      }
      if (!(policy['schemaVersions'] is List &&
          (policy['schemaVersions'] as List).contains(2))) {
        throw const ServiceFailure('THEMES_UNSUPPORTED');
      }
      final data = object(
        await cloud.request(
          'GET',
          ['themes'],
          call,
          authenticated: policy['access'] != 'anonymous',
        ),
      );
      if (data['items'] is! List) {
        throw const ServiceFailure('INVALID_RESPONSE');
      }
      final items = <ThemeStoreItem>[];
      for (final raw in data['items'] as List) {
        final row = object(raw);
        final serverThemeId = row['id'];
        final version = row['version'];
        final hash = row['sha256'];
        final size = row['sizeBytes'];
        if (serverThemeId is! String ||
            !RegExp(r'^thm_[a-f0-9]+$').hasMatch(serverThemeId) ||
            version is! String ||
            !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) ||
            hash is! String ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
            size is! int ||
            size < 1 ||
            size > 128 * 1024 * 1024) {
          throw const ServiceFailure('INVALID_RESPONSE');
        }
        final localId =
            'remote_${stableId('${cloud.base}|${caps['serverInstanceId']}|$serverThemeId|$version|$hash')}';
        final metadata = <String, dynamic>{
          'base': cloud.base.toString(),
          'instanceId': caps['serverInstanceId'],
          'serverThemeId': serverThemeId,
          'version': version,
          'sha256': hash,
          'sizeBytes': size,
          'offlinePolicy': policy['offlinePolicy'],
          'access': policy['access'],
          'downloadUrl': row['downloadUrl'],
          'generation': generation,
        };
        items.add(
          ThemeStoreItem.fromJson({
            ...row,
            'id': localId,
            'remoteMetadata': metadata,
          }),
        );
      }
      cloud.checkGeneration(generation);
      _generation = generation;
      _items
        ..clear()
        ..addEntries(items.map((x) => MapEntry(x.id, x)));
      return items;
    } finally {
      call.finish();
    }
  }

  /// 下载并校验主题包，成功后返回本地临时文件的 `file://` 地址。
  ///
  /// 优先直连元数据中的 HTTPS downloadUrl，失败时回退到后端 API 下载路径，
  /// 两条路径都限制最大字节数并通过进度回调上报下载进展。
  /// 落盘前校验字节数与 sha256 摘要，并用 ThemePackageLoader 做包结构静态校验；
  /// 下载前后多次 checkGeneration，确保后端连接未被切换。
  /// 任何失败都会删除已写入的临时文件并抛出异常，避免残留不完整的主题包。
  @override
  Future<String> downloadTheme(String themeId, {DownloadProgressCallback? onProgress}) async {
    final item = _items[themeId];
    if (item == null || _generation == null) {
      throw const ServiceFailure('THEME_LIST_CHANGED');
    }
    final meta = item.remoteMetadata!;
    final call = ServiceCall(timeout: const Duration(seconds: 120));
    final tracker = DownloadProgressTracker(meta['sizeBytes'] as int, onProgress);
    tracker.restart();
    File? file;
    try {
      cloud.checkGeneration(_generation!);
      final direct = meta['downloadUrl'] is String &&
              (meta['downloadUrl'] as String).startsWith('https://')
          ? Uri.tryParse(meta['downloadUrl'] as String)
          : null;
      dynamic raw;
      if (direct != null) {
        try {
          raw = await cloud.request(
            'GET',
            const [],
            call,
            authenticated: false,
            responseType: ResponseType.bytes,
            maxBytes: meta['sizeBytes'] as int,
            rawTarget: direct,
            followRedirects: true,
            onReceiveProgress: (received, _) => tracker.update(received),
          );
        } catch (_) {
          tracker.restart();
          raw = await cloud.request(
            'GET',
            [
              'themes',
              meta['serverThemeId'] as String,
              'versions',
              item.version,
              'download',
            ],
            call,
            authenticated: meta['access'] != 'anonymous',
            responseType: ResponseType.bytes,
            maxBytes: meta['sizeBytes'] as int,
            followRedirects: true,
            onReceiveProgress: (received, _) => tracker.update(received),
          );
        }
      } else {
        raw = await cloud.request(
          'GET',
          [
            'themes',
            meta['serverThemeId'] as String,
            'versions',
            item.version,
            'download',
          ],
          call,
          authenticated: meta['access'] != 'anonymous',
          responseType: ResponseType.bytes,
          maxBytes: meta['sizeBytes'] as int,
          followRedirects: true,
          onReceiveProgress: (received, _) => tracker.update(received),
        );
      }
      final bytes = List<int>.from(raw as List);
      tracker.setPhase(DownloadPhase.verifying);
      if (bytes.length != meta['sizeBytes'] ||
          sha256.convert(bytes).toString() != meta['sha256']) {
        throw const ServiceFailure('THEME_CHECKSUM_MISMATCH');
      }
      ThemePackageLoader.validateStaticArchive(bytes);
      cloud.checkGeneration(_generation!);
      final temp = await getTemporaryDirectory();
      file = File('${temp.path}/${item.id}.noratheme');
      await file.writeAsBytes(bytes, flush: true);
      cloud.checkGeneration(_generation!);
      return 'file://${file.path}';
    } catch (_) {
      if (file != null && await file.exists()) await file.delete();
      rethrow;
    } finally {
      tracker.dispose();
      call.finish();
    }
  }
}

/// 全局主题商店仓库 provider：始终基于当前云连接构造后端实现。
final themeStoreRepositoryProvider = Provider<ThemeStoreRepository>((ref) {
  return BackendThemeStoreRepository(ref.watch(cloudRepositoryProvider));
});
