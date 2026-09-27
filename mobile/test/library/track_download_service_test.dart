import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';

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
      resolveUrl: (_) async => 'https://audio.example.org/file',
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
        onProgress: (value, _) => received.add(value),
      );
      expect(details, 1);
      expect(received.last, adapter.bytes.length);
      expect(path.endsWith('.mp3'), isTrue);
      expect(await File(path).readAsBytes(), adapter.bytes);
      expect(await directory.list().length, 1);
    },
  );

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
    final result = Completer<String>();
    final started = Completer<void>();
    service = FileTrackDownloadService(
      loadTrack: (track, _) async => track,
      resolveUrl: (_) {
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
    result.complete('https://audio.example.org/late');
    await assertion;
    expect(await directory.list().length, 0);
  });
}
