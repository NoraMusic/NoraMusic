import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/features/library/application/download_rules.dart';

import '../support/catalog_test_doubles.dart';

class _Adapter implements HttpClientAdapter {
  List<int> bytes = [73, 68, 51, ...List.filled(100, 0)];
  int? declaredSize;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? request,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(
    bytes,
    200,
    headers: {
      'content-length': ['${declaredSize ?? bytes.length}'],
    },
  );
  @override
  void close({bool force = false}) {}
}

void main() {
  ResolvedTrackUrl url() => ResolvedTrackUrl(
    key: fakeTrack().key,
    url: 'https://audio.example.org/file',
    quality: '320k',
    platform: fakeTrack().key.sourceCode,
    fromCache: false,
    runtimeGeneration: 0,
  );
  late Directory directory;
  late FileTrackDownloadService service;
  late _Adapter adapter;
  late ServiceCall call;
  var details = 0;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('nora-download-test-');
    adapter = _Adapter();
    details = 0;
    service = FileTrackDownloadService(
      loadTrack: (track, scope) async {
        details++;
        expect(scope.cancellation.isCancelled, isFalse);
        return track;
      },
      resolveUrl: (_, {preferred}) async => url(),
      directory: () async => directory,
      http: Dio()..httpClientAdapter = adapter,
    );
    call = ServiceCall();
  });
  tearDown(() async {
    call.cancel();
    service.dispose();
    await directory.delete(recursive: true);
  });

  test(
    'missing metadata is loaded and validated bytes become a real file',
    () async {
      final received = <int>[];
      final path = await service.download(
        fakeTrack(),
        call,
        rules: const DownloadRules(namePattern: '%u - %t - %q'),
        createdAt: DateTime(2026, 9, 27),
        onProgress: (value, _) => received.add(value),
      );
      expect(details, 1);
      expect(received.last, adapter.bytes.length);
      expect(path.endsWith('.mp3'), isTrue);
      expect(path, contains('kw - 受控测试歌曲 - 320k.mp3'));
      expect(await File(path).readAsBytes(), adapter.bytes);
      expect(await directory.list().length, 1);
    },
  );

  test('requested quality is forwarded to the url resolver', () async {
    AudioQuality? requested;
    service = FileTrackDownloadService(
      loadTrack: (track, _) async => track,
      resolveUrl: (_, {preferred}) async {
        requested = preferred;
        return url();
      },
      directory: () async => directory,
      http: Dio()..httpClientAdapter = adapter,
    );
    await service.download(
      fakeTrack(),
      call,
      quality: AudioQuality.lossless,
      onProgress: (_, _) {},
    );
    expect(requested, AudioQuality.lossless);
  });

  test('HTML and truncated files fail without leaving an asset', () async {
    adapter.bytes = '<html>not audio</html>'.codeUnits;
    await expectLater(
      service.download(fakeTrack(), call, onProgress: (_, _) {}),
      throwsFormatException,
    );
    expect(await directory.list().length, 0);
    adapter.bytes = [73, 68, 51, 0, 0, 0];
    adapter.declaredSize = 200;
    await expectLater(
      service.download(fakeTrack(), call, onProgress: (_, _) {}),
      throwsFormatException,
    );
    expect(await directory.list().length, 0);
  });

  test('cancel during resolution never writes the late result', () async {
    final result = Completer<ResolvedTrackUrl>();
    final started = Completer<void>();
    service = FileTrackDownloadService(
      loadTrack: (track, _) async => track,
      resolveUrl: (_, {preferred}) {
        started.complete();
        return result.future;
      },
      directory: () async => directory,
    );
    final operation = service.download(
      fakeTrack(),
      call,
      onProgress: (_, _) {},
    );
    final assertion = expectLater(operation, throwsA(isA<ServiceFailure>()));
    await started.future;
    call.cancel();
    result.complete(url());
    await assertion;
    expect(await directory.list().length, 0);
  });

  test(
    'existing filename is retained and collision receives a new name',
    () async {
      final first = await service.download(
        fakeTrack(),
        call,
        onProgress: (_, _) {},
      );
      final second = await service.download(
        fakeTrack(),
        call,
        onProgress: (_, _) {},
      );
      expect(first, isNot(second));
      expect(first, endsWith('受控测试歌曲 - 测试作者.mp3'));
      expect(second, endsWith('受控测试歌曲 - 测试作者 (1).mp3'));
      expect(await File(first).readAsBytes(), adapter.bytes);
      expect(await File(second).readAsBytes(), adapter.bytes);
    },
  );

  test('concurrent equal names keep both complete assets', () async {
    final otherCall = ServiceCall();
    addTearDown(otherCall.finish);
    final paths = await Future.wait([
      service.download(fakeTrack(), call, onProgress: (_, _) {}),
      service.download(fakeTrack(), otherCall, onProgress: (_, _) {}),
    ]);
    expect(paths.toSet().length, 2);
    for (final path in paths) {
      expect(await File(path).readAsBytes(), adapter.bytes);
    }
  });

  test('extension follows the detected audio, not the resolved URL', () async {
    adapter.bytes = [...'ftypM4A '.codeUnits, ...List.filled(32, 0)];
    // ISO BMFF places the ftyp box after its four-byte size.
    adapter.bytes = [0, 0, 0, 40, ...adapter.bytes];
    final path = await service.download(
      fakeTrack(),
      call,
      onProgress: (_, _) {},
    );
    expect(path, endsWith('.m4a'));
    expect(await File(path).readAsBytes(), adapter.bytes);
  });
}
