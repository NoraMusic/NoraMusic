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

abstract class ThemeStoreRepository {
  Future<List<ThemeStoreItem>> fetchThemes();
  Future<String> downloadTheme(String themeId, {DownloadProgressCallback? onProgress});
}

class BackendThemeStoreRepository implements ThemeStoreRepository {
  BackendThemeStoreRepository(this.cloud);
  final CloudRepository cloud;
  final _items = <String, ThemeStoreItem>{};
  int? _generation;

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

final themeStoreRepositoryProvider = Provider<ThemeStoreRepository>((ref) {
  return BackendThemeStoreRepository(ref.watch(cloudRepositoryProvider));
});
