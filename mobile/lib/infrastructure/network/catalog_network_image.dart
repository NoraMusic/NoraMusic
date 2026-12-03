import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';

/// 面向目录封面的图片加载器，凭据与账号、脚本客户端隔离。
class CatalogNetworkImage extends ImageProvider<CatalogNetworkImage> {
  const CatalogNetworkImage({
    required this.uri,
    required this.platform,
    required this.scheduler,
    required this.cache,
    this.highResolutionUri,
    this.maxDecodeDimension,
  }) : assert(maxDecodeDimension == null || maxDecodeDimension > 0);

  final Uri uri;
  final Uri? highResolutionUri;
  final String platform;
  final PlatformRequestScheduler scheduler;
  final PlatformCacheRepository cache;

  /// 解码后的最长边上限（像素）。磁盘缓存仍可供更大尺寸的封面复用。
  final int? maxDecodeDimension;

  /// 浏览器 UA；同时作为缓存的 vary 指纹参与命中判断。
  static const userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36';

  @override
  Future<CatalogNetworkImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  /// 挂接最后一个监听者的移除回调：无人观看时立即取消在途下载。
  @override
  ImageStreamCompleter loadImage(
    CatalogNetworkImage key,
    ImageDecoderCallback decode,
  ) {
    final cancel = CancellationSignal();
    final completer = MultiFrameImageStreamCompleter(
      codec: _load(decode, cancel),
      scale: 1,
    );
    completer.addOnLastListenerRemovedCallback(cancel.cancel);
    return completer;
  }

  Future<ui.Codec> _load(
    ImageDecoderCallback decode,
    CancellationSignal cancel,
  ) async {
    final startedAt = DateTime.now().toUtc();
    final preferred = highResolutionUri;
    if (preferred != null && preferred != uri) {
      try {
        return await _loadUri(
          preferred,
          decode,
          cancel,
          deadline: startedAt.add(const Duration(seconds: 8)),
        );
      } catch (error) {
        if (cancel.isCancelled ||
            (error is CatalogException && error.error.code == 'Cancelled')) {
          rethrow;
        }
      }
    }
    return _loadUri(
      uri,
      decode,
      cancel,
      deadline: startedAt.add(const Duration(seconds: 30)),
    );
  }

  /// 共享缓存按实际地址存储每个版本。高清图失败只失效对应缓存项。
  Future<ui.Codec> _loadUri(
    Uri imageUri,
    ImageDecoderCallback decode,
    CancellationSignal cancel, {
    required DateTime deadline,
  }) async {
    final scope = RequestScope(
      requestId: 'catalog-image-$platform',
      generation: 0,
      deadline: deadline,
      cancellation: cancel,
    );
    final lifetime = RequestLifetime(scope);
    final identity = CacheIdentity(
      platform: platform,
      adapterVersion: '1',
      resourceType: 'coverImage',
      parameters: {'url': imageUri.toString()},
      varyFingerprint: userAgent,
    );
    final attempts = HttpAttemptBudget();
    String? storedKey;
    try {
      final result = await cache.get(
        identity,
        scope: scope,
        validate: (body) {
          if (base64Decode(body).isEmpty) {
            throw const FormatException('Empty image');
          }
        },
        load: (conditional, shared) async {
          final client = CatalogHttpClient(
            scheduler: scheduler,
            allowedHosts: {imageUri.host},
          );
          try {
            return await client.get(
              imageUri,
              platform: platform,
              scope: shared,
              attempts: attempts,
              headers: {'user-agent': userAgent, ...conditional},
              priority: RequestPriority.metadata,
              decodeBody: base64Encode,
            );
          } finally {
            client.close();
          }
        },
      );
      lifetime.check();
      storedKey = result.entry!.key;
      final buffer = await ui.ImmutableBuffer.fromUint8List(
        base64Decode(result.entry!.body),
      );
      final maxDimension = maxDecodeDimension;
      final codec = await decode(
        buffer,
        getTargetSize: maxDimension == null
            ? null
            : (width, height) {
                final longestSide = math.max(width, height);
                if (longestSide <= maxDimension) {
                  return const ui.TargetImageSize();
                }
                final scale = maxDimension / longestSide;
                return ui.TargetImageSize(
                  width: math.max(1, (width * scale).round()),
                  height: math.max(1, (height * scale).round()),
                );
              },
      );
      try {
        lifetime.check();
      } catch (_) {
        codec.dispose();
        rethrow;
      }
      return codec;
    } catch (_) {
      if (storedKey != null && !cancel.isCancelled) {
        await cache.invalidate(storedKey);
      }
      // 保留失败 completer，避免列表因每次状态刷新都重新请求同一张失效
      // 封面而在占位图与错误图之间闪烁；下次进程或显式刷新会重新尝试。
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is CatalogNetworkImage &&
      other.uri == uri &&
      other.highResolutionUri == highResolutionUri &&
      other.maxDecodeDimension == maxDecodeDimension &&
      other.platform == platform;

  @override
  int get hashCode =>
      Object.hash(uri, highResolutionUri, maxDecodeDimension, platform);
}
