import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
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
  });

  final Uri uri;
  final String platform;
  final PlatformRequestScheduler scheduler;
  final PlatformCacheRepository cache;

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

  /// 走共享缓存拉取 base64 图片体并解码为 Codec；被取消时先释放 Codec
  /// 再抛出。失败且并非取消时失效本次写入的缓存条目，同时保留图片加载器的
  /// 失败结果，避免列表重建时重复请求同一张失效封面。
  Future<ui.Codec> _load(
    ImageDecoderCallback decode,
    CancellationSignal cancel,
  ) async {
    final scope = RequestScope(
      requestId: 'catalog-image-$platform',
      generation: 0,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 30)),
      cancellation: cancel,
    );
    final lifetime = RequestLifetime(scope);
    final identity = CacheIdentity(
      platform: platform,
      adapterVersion: '1',
      resourceType: 'coverImage',
      parameters: {'url': uri.toString()},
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
            allowedHosts: {uri.host},
          );
          try {
            return await client.get(
              uri,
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
      final codec = await decode(buffer);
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
      other.platform == platform;

  @override
  int get hashCode => Object.hash(uri, platform);
}
