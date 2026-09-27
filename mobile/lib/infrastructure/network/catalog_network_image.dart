import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';

/// A public image client, isolated from account and script credentials.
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

  static const userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36';

  @override
  Future<CatalogNetworkImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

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
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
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
