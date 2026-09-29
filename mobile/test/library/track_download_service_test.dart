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
import '../support/source_switch_test_support.dart';

class _Adapter implements HttpClientAdapter {
  List<int> bytes = [73, 68, 51, ...List.filled(100, 0)];
  int? declaredSize;
  final paths = <String>[];
  Set<String> brokenPaths = {};
  Future<ResponseBody> Function(RequestOptions, Future<void>?)? respond;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? request,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.uri.path);
    if (respond != null) return respond!(options, cancelFuture);
    if (brokenPaths.contains(options.uri.path)) {
      return ResponseBody.fromString(
        '<html>Unavailable</html>',
        200,
        headers: {
          'content-type': ['text/html'],
        },
      );
    }
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        'content-length': ['${declaredSize ?? bytes.length}'],
      },
    );
  }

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
      expect(path.path.endsWith('.mp3'), isTrue);
      expect(path.path, contains('kw - 受控测试歌曲 - 320k.mp3'));
      expect(await File(path.path).readAsBytes(), adapter.bytes);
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

  test('manual download quality cannot exceed the saved maximum', () async {
    AudioQuality? requested;
    service.dispose();
    service = FileTrackDownloadService(
      loadTrack: (track, _) async => track,
      resolveUrl: (_, {preferred}) async {
        requested = preferred;
        return url();
      },
      directory: () async => directory,
      maximumQuality: () => AudioQuality.standard,
      http: Dio()..httpClientAdapter = adapter,
    );
    await service.download(
      fakeTrack(),
      call,
      quality: AudioQuality.lossless,
      onProgress: (_, _) {},
    );
    expect(requested, AudioQuality.standard);
  });

  test(
    'Qishui download switches after invalid audio, saves actual resource',
    () async {
      final fixture = SourceSwitchFixture();
      addTearDown(fixture.dispose);
      service.dispose();
      adapter.brokenPaths = {'/kw.mp3'};
      service = FileTrackDownloadService(
        loadTrack: (track, _) async => track,
        resolveUrl: (_, {preferred}) async =>
            throw StateError('Already resolved'),
        directory: () async => directory,
        coordinator: fixture.coordinator,
        allowSwitch: () => false,
        http: Dio()..httpClientAdapter = adapter,
      );
      final result = await service.download(
        matchingTrack('qs'),
        call,
        onProgress: (_, _) {},
      );
      expect(result.resourceTrack.key.sourceCode.value, 'kg');
      expect(result.quality, '320k');
      expect(adapter.paths, ['/kw.mp3', '/kg.mp3']);
      expect(await File(result.path).readAsBytes(), adapter.bytes);
      expect(await directory.list().length, 1);
    },
  );
  test('bad high-quality media falls back within the same platform', () async {
    final fixture = SourceSwitchFixture();
    addTearDown(fixture.dispose);
    fixture.runtime
      ..setQualities({'320k', '128k'})
      ..qualityInUrl = true;
    adapter.brokenPaths = {'/kw-320k.mp3'};
    service.dispose();
    service = FileTrackDownloadService(
      loadTrack: (track, _) async => track,
      resolveUrl: (track, {preferred}) =>
          fixture.resolver.reResolve(track, preferred: preferred),
      directory: () async => directory,
      coordinator: fixture.coordinator,
      allowSwitch: () => false,
      maximumQuality: () => AudioQuality.high,
      http: Dio()..httpClientAdapter = adapter,
    );
    final result = await service.download(
      matchingTrack('kw'),
      call,
      onProgress: (_, _) {},
    );
    expect(result.quality, '128k');
    expect(adapter.paths, ['/kw-320k.mp3', '/kw-128k.mp3']);
  });

  test(
    'partial audio is discarded before downloading a different platform',
    () async {
      final fixture = SourceSwitchFixture();
      addTearDown(fixture.dispose);
      service.dispose();
      adapter.respond = (options, _) async {
        Stream<Uint8List> data() async* {
          if (options.uri.path == '/kw.mp3') {
            yield Uint8List.fromList([73, 68, 51, 1, 1, 1]);
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            );
          }
          expect(await directory.list().length, 0);
          yield Uint8List.fromList(adapter.bytes);
        }

        return ResponseBody(
          data(),
          200,
          headers: {
            'content-length': ['${adapter.bytes.length}'],
          },
        );
      };
      service = FileTrackDownloadService(
        loadTrack: (track, _) async => track,
        resolveUrl: (_, {preferred}) async =>
            throw StateError('Already resolved'),
        directory: () async => directory,
        coordinator: fixture.coordinator,
        http: Dio()..httpClientAdapter = adapter,
      );
      final result = await service.download(
        matchingTrack('qs'),
        call,
        onProgress: (_, _) {},
      );
      expect(result.resourceTrack.key.sourceCode.value, 'kg');
      expect(await File(result.path).readAsBytes(), adapter.bytes);
      expect(await directory.list().length, 1);
    },
  );

  test(
    'cancelling streamed download cleans temporary bytes without switching',
    () async {
      final fixture = SourceSwitchFixture();
      addTearDown(fixture.dispose);
      service.dispose();
      final stream = StreamController<Uint8List>();
      adapter.respond = (_, cancelled) async {
        unawaited(cancelled!.then((_) => stream.close()));
        scheduleMicrotask(() => stream.add(Uint8List.fromList(adapter.bytes)));
        return ResponseBody(
          stream.stream,
          200,
          headers: {
            'content-length': ['${adapter.bytes.length * 2}'],
          },
        );
      };
      service = FileTrackDownloadService(
        loadTrack: (track, _) async => track,
        resolveUrl: (_, {preferred}) async =>
            throw StateError('Already resolved'),
        directory: () async => directory,
        coordinator: fixture.coordinator,
        http: Dio()..httpClientAdapter = adapter,
      );
      await expectLater(
        service.download(
          matchingTrack('qs'),
          call,
          onProgress: (_, _) => call.cancel(),
        ),
        throwsException,
      );
      for (var i = 0; i < 100 && await directory.list().length != 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(await directory.list().length, 0);
      expect(fixture.catalog.searches, ['kw']);
    },
  );

  test(
    'filesystem failure does not trigger another platform download',
    () async {
      final fixture = SourceSwitchFixture();
      addTearDown(fixture.dispose);
      service.dispose();
      service = FileTrackDownloadService(
        loadTrack: (track, _) async => track,
        resolveUrl: (_, {preferred}) async =>
            throw StateError('Already resolved'),
        directory: () async => throw const FileSystemException('Disk full'),
        coordinator: fixture.coordinator,
        allowSwitch: () => true,
        http: Dio()..httpClientAdapter = adapter,
      );
      await expectLater(
        service.download(matchingTrack('qs'), call, onProgress: (_, _) {}),
        throwsA(isA<FileSystemException>()),
      );
      expect(fixture.catalog.searches, ['kw']);
      expect(await directory.list().length, 0);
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
      expect(first.path, isNot(second.path));
      expect(first.path, endsWith('受控测试歌曲 - 测试作者.mp3'));
      expect(second.path, endsWith('受控测试歌曲 - 测试作者 (1).mp3'));
      expect(await File(first.path).readAsBytes(), adapter.bytes);
      expect(await File(second.path).readAsBytes(), adapter.bytes);
    },
  );

  test('concurrent equal names keep both complete assets', () async {
    final otherCall = ServiceCall();
    addTearDown(otherCall.finish);
    final paths = await Future.wait([
      service.download(fakeTrack(), call, onProgress: (_, _) {}),
      service.download(fakeTrack(), otherCall, onProgress: (_, _) {}),
    ]);
    expect(paths.map((result) => result.path).toSet().length, 2);
    for (final path in paths) {
      expect(await File(path.path).readAsBytes(), adapter.bytes);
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
    expect(path.path, endsWith('.m4a'));
    expect(await File(path.path).readAsBytes(), adapter.bytes);
  });
}
