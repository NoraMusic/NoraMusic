import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/local_request_scheduler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('selects the higher resolution of the same cover on each CDN', () {
    for (final (original, preferred) in [
      (
        'https://img1.kuwo.cn/star/userpl2015/39/22/123_456_500.jpg',
        'https://img1.kuwo.cn/star/userpl2015/39/22/123_456_.jpg',
      ),
      (
        'https://img1.kuwo.cn/star/albumcover/120/cover.jpg',
        'https://img1.kuwo.cn/star/albumcover/0/cover.jpg',
      ),
      (
        'https://imgessl.kugou.com/soft/collection/{size}/20261112/cover.jpg',
        'https://imgessl.kugou.com/soft/collection/0/20261112/cover.jpg',
      ),
      (
        'https://imge.kugou.com/mcommon/400/20241219/cover.png',
        'https://imge.kugou.com/mcommon/0/20241219/cover.png',
      ),
      (
        'https://qpic.y.qq.com/music_cover/abc/300?n=1',
        'https://qpic.y.qq.com/music_cover/abc/1000?n=1',
      ),
      (
        'https://y.gtimg.cn/music/photo_new/T002R300x300M000abc.jpg',
        'https://y.gtimg.cn/music/photo_new/T002R800x800M000abc.jpg',
      ),
      (
        'https://p1.music.126.net/hash/id.jpg?param=140y140',
        'https://p1.music.126.net/hash/id.jpg',
      ),
      (
        'https://p1.music.126.net/hash/id.jpg?param=300y300&v=2&v=3',
        'https://p1.music.126.net/hash/id.jpg?v=2&v=3',
      ),
      (
        'https://d.musicapp.migu.cn/data/oss/service66/cover_s.webp',
        'https://d.musicapp.migu.cn/data/oss/service66/cover_m.webp',
      ),
    ]) {
      final uri = CatalogCoverParser.parse(original)!;
      expect(
        CatalogCoverParser.highResolutionUri(uri),
        Uri.parse(preferred),
        reason: original,
      );
    }
  });

  test('preserves originals, fixed posters and unrecognized CDNs', () {
    for (final url in [
      'http://img2.kwcdn.kuwo.cn/star/upload/8/8/1543919795640_.png',
      'https://imgessl.kugou.com/soft/collection/0/20261112/cover.jpg',
      'https://qpic.y.qq.com/music_cover/abc/1000?n=1',
      'https://y.gtimg.cn/music/photo_new/T003R300x300M000abc.jpg',
      'https://p1.music.126.net/hash/id.jpg',
      'https://d.musicapp.migu.cn/data/oss/column/00/1w/yi/cover.webp',
      'https://qpic.y.qq.com.example.com/music_cover/abc/300?n=1',
    ]) {
      expect(CatalogCoverParser.highResolutionUri(Uri.parse(url)), isNull);
    }
  });

  final original = Uri.parse('https://qpic.y.qq.com/music_cover/test/300');
  final preferred = Uri.parse('https://qpic.y.qq.com/music_cover/test/1000');

  CatalogNetworkImage provider(_CoverCache cache, {int? maxDecodeDimension}) =>
      CatalogNetworkImage(
        uri: original,
        highResolutionUri: preferred,
        maxDecodeDimension: maxDecodeDimension,
        platform: 'tx',
        scheduler: LocalRequestScheduler(),
        cache: cache,
      );

  test('decodes the preferred cover without loading the original', () async {
    final cache = _CoverCache({
      original: await _png(4),
      preferred: await _png(8),
    });
    final frame = await _readImage(provider(cache));
    addTearDown(frame.dispose);
    expect(frame.image.width, 8);
    expect(cache.requests, [preferred]);
  });

  test(
    'reuses a thumbnail when the full cover exceeds the image cache',
    () async {
      final cache = _CoverCache({preferred: await _png(32, 16)});
      final thumbnail = provider(cache, maxDecodeDimension: 8);
      final fullCover = provider(cache);
      final imageCache = PaintingBinding.instance.imageCache;
      final originalBudget = imageCache.maximumSizeBytes;
      imageCache.maximumSizeBytes = 512;
      addTearDown(() async {
        await thumbnail.evict();
        await fullCover.evict();
        imageCache.maximumSizeBytes = originalBudget;
      });

      const configuration = ImageConfiguration.empty;
      for (var visit = 0; visit < 2; visit++) {
        final frame = await _firstFrame(
          thumbnail.resolve(configuration).completer!,
        );
        addTearDown(frame.dispose);
        expect((frame.image.width, frame.image.height), (8, 4));
      }
      expect(cache.requests, [preferred]);

      final frame = await _firstFrame(
        fullCover.resolve(configuration).completer!,
      );
      addTearDown(frame.dispose);
      expect((frame.image.width, frame.image.height), (32, 16));
      expect(
        (await fullCover.obtainCacheStatus(configuration: configuration))
            ?.keepAlive,
        isFalse,
      );
    },
  );

  test('falls back when the high resolution URL is unavailable', () async {
    final cache = _CoverCache({original: await _png(4)});
    final frame = await _readImage(provider(cache, maxDecodeDimension: 8));
    addTearDown(frame.dispose);
    expect(frame.image.width, 4);
    expect(cache.requests, [preferred, original]);
  });

  test(
    'falls back and invalidates only the corrupted high resolution cover',
    () async {
      final cache = _CoverCache({
        original: await _png(4),
        preferred: base64Encode(utf8.encode('not an image')),
      });
      final frame = await _readImage(provider(cache));
      addTearDown(frame.dispose);
      expect(frame.image.width, 4);
      expect(cache.requests, [preferred, original]);
      expect(cache.invalidated, [preferred.toString()]);
    },
  );

  test('cancellation does not start a fallback request', () async {
    final cache = _CoverCache({}, cancelRequest: true);
    await expectLater(
      _readImage(provider(cache)),
      throwsA(predicate((error) => error.toString().contains('Cancelled'))),
    );
    expect(cache.requests, [preferred]);
  });
}

Future<String> _png(int width, [int? height]) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF112233), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(width, height ?? width);
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return base64Encode(data!.buffer.asUint8List());
  } finally {
    image.dispose();
  }
}

Future<ImageInfo> _readImage(CatalogNetworkImage provider) =>
    _firstFrame(provider.loadImage(provider, ui.instantiateImageCodecWithSize));

Future<ImageInfo> _firstFrame(ImageStreamCompleter stream) async {
  final result = Completer<ImageInfo>();
  final listener = ImageStreamListener(
    (image, _) => result.complete(image),
    onError: result.completeError,
  );
  stream.addListener(listener);
  try {
    return await result.future;
  } finally {
    stream.removeListener(listener);
  }
}

final class _CoverCache implements PlatformCacheRepository {
  _CoverCache(this.images, {this.cancelRequest = false});

  final Map<Uri, String> images;
  final bool cancelRequest;
  final requests = <Uri>[];
  final invalidated = <String>[];

  @override
  Future<CacheSnapshot> get(
    CacheIdentity identity, {
    required RequestScope scope,
    required CacheLoader load,
    required void Function(String body) validate,
    bool forceRefresh = false,
  }) async {
    final url = identity.parameters['url'] as String;
    final uri = Uri.parse(url);
    requests.add(uri);
    if (cancelRequest) throw requestFailure('Cancelled');
    final body = images[uri];
    if (body == null) throw requestFailure('CatalogUnavailable');
    validate(body);

    final now = DateTime.utc(2026);
    return CacheSnapshot(
      phase: CachePhase.fresh,
      entry: CacheEntry(
        key: url,
        platform: identity.platform,
        adapterVersion: identity.adapterVersion,
        resourceType: identity.resourceType,
        varyFingerprint: identity.varyFingerprint,
        body: body,
        headers: const {},
        fetchedAt: now,
        lastValidatedAt: now,
        expiresAt: now,
      ),
    );
  }

  @override
  Future<void> invalidate(String key) async => invalidated.add(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
