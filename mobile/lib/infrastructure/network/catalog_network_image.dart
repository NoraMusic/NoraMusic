import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

/// A public image client, isolated from account and script credentials.
class CatalogNetworkImage extends ImageProvider<CatalogNetworkImage> {
  const CatalogNetworkImage({
    required this.uri,
    required this.platform,
    required this.scheduler,
  });

  final Uri uri;
  final String platform;
  final PlatformRequestScheduler scheduler;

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
    final ticket = await scheduler.acquire(
      platform: platform,
      uri: uri,
      scope: scope,
      priority: RequestPriority.metadata,
    );
    // Set the default itself: NetworkImage.headers.add appends to Dart's UA.
    final client = HttpClient()..userAgent = userAgent;
    try {
      final request = await lifetime.wait(client.getUrl(uri));
      request.followRedirects = false;
      final response = await lifetime.wait(request.close());
      if (response.statusCode != HttpStatus.ok) {
        throw NetworkImageLoadException(
          statusCode: response.statusCode,
          uri: uri,
        );
      }
      final bytes = BytesBuilder(copy: false);
      await lifetime.wait(() async {
        await for (final chunk in response) {
          lifetime.check();
          if (bytes.length + chunk.length > 8 * 1024 * 1024) {
            throw const FormatException('Catalog image is too large');
          }
          bytes.add(chunk);
        }
      }());
      lifetime.check();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes.takeBytes());
      return decode(buffer);
    } catch (_) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    } finally {
      client.close(force: true);
      await ticket.release();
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
