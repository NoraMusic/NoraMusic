import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:path_provider/path_provider.dart';

typedef DownloadTrackLoader = Future<Track> Function(Track, RequestScope);
typedef DownloadUrlResolver = Future<String> Function(Track);

abstract interface class TrackDownloadService {
  Future<String> download(
    Track track,
    ServiceCall call, {
    required void Function(int received, int total) onProgress,
  });
}

final trackDownloadServiceProvider = Provider<TrackDownloadService>((ref) {
  final service = FileTrackDownloadService(
    loadTrack: (track, scope) => ref
        .read(musicCatalogRepositoryProvider)
        .trackDetails(track.key, scope: scope),
    resolveUrl: (track) async =>
        (await ref.read(trackResolverProvider).reResolve(track)).url,
    directory: () async {
      final root = await getApplicationDocumentsDirectory();
      return Directory('${root.path}/NoraMusic/downloads');
    },
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Explicit user downloads use their own transport and private asset directory.
/// URLs and platform credentials are never persisted with the completed asset.
class FileTrackDownloadService implements TrackDownloadService {
  FileTrackDownloadService({
    required this.loadTrack,
    required this.resolveUrl,
    required this.directory,
    Dio? http,
  }) : http =
           http ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 30),
               followRedirects: false,
               validateStatus: (status) => status != null && status < 400,
             ),
           );

  final DownloadTrackLoader loadTrack;
  final DownloadUrlResolver resolveUrl;
  final Future<Directory> Function() directory;
  final Dio http;
  static const maxBytes = 512 * 1024 * 1024;

  void dispose() => http.close(force: true);

  @override
  Future<String> download(
    Track track,
    ServiceCall call, {
    required void Function(int received, int total) onProgress,
  }) async {
    final cancellation = CancellationSignal();
    unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
    File? temporary;
    try {
      var playable = track;
      if (track.providerPayload == null) {
        playable = await call.wait(
          loadTrack(
            track,
            RequestScope(
              requestId: 'download-${track.key}',
              generation: 0,
              deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
              cancellation: cancellation,
            ),
          ).timeout(const Duration(seconds: 12)),
        );
      }
      final url = await call.wait(
        resolveUrl(playable).timeout(const Duration(seconds: 20)),
      );
      call.check();
      var uri = Uri.parse(url);
      Response<ResponseBody>? response;
      for (var redirects = 0; redirects <= 5; redirects++) {
        validatePublicCatalogUri(uri, 'download');
        response = await http.getUri<ResponseBody>(
          uri,
          cancelToken: call.token,
          options: Options(
            responseType: ResponseType.stream,
            headers: {'Accept-Encoding': 'identity'},
            followRedirects: false,
          ),
        );
        call.check();
        if (response.statusCode == 200) break;
        await response.data!.stream.listen(null).cancel();
        final location = response.headers.value('location');
        if (response.statusCode! < 300 || location == null || redirects == 5) {
          throw const FormatException('Invalid download response');
        }
        uri = uri.resolve(location);
      }
      final body = response!.data!;
      final total =
          int.tryParse(response.headers.value('content-length') ?? '') ?? -1;
      final type = response.headers.value('content-type') ?? '';
      if (total > maxBytes || type.contains('text/') || type.contains('json')) {
        await body.stream.listen(null).cancel();
        throw const FormatException('Response is not an audio asset');
      }
      final dir = await directory();
      call.check();
      await dir.create(recursive: true);
      final key = sha256.convert(utf8.encode(track.key.toString())).toString();
      temporary = File(
        '${dir.path}/$key-${DateTime.now().microsecondsSinceEpoch}.part',
      );
      final sink = temporary.openWrite();
      var received = 0;
      try {
        await sink.addStream(
          body.stream.map((chunk) {
            call.check();
            received += chunk.length;
            if (received > maxBytes) {
              throw const FormatException('Audio asset too large');
            }
            onProgress(received, total);
            return chunk;
          }),
        );
        await sink.flush();
      } finally {
        await sink.close();
      }
      call.check();
      if (received == 0 || (total >= 0 && received != total)) {
        throw const FormatException('Incomplete audio asset');
      }
      final handle = await temporary.open();
      late List<int> header;
      try {
        header = await handle.read(16);
      } finally {
        await handle.close();
      }
      final extension = audioExtension(header);
      // Validate before publishing; error pages and partial files stay invisible.
      final digest = await call.wait(sha256.bind(temporary.openRead()).first);
      call.check();
      final target = '${dir.path}/$key-$digest.$extension';
      await temporary.rename(target);
      return target;
    } finally {
      cancellation.cancel();
      if (temporary != null && await temporary.exists()) {
        await temporary.delete();
      }
    }
  }
}

String audioExtension(List<int> bytes) {
  bool starts(String value, [int offset = 0]) =>
      bytes.length >= offset + value.length &&
      value.codeUnits.indexed.every(
        (entry) => bytes[offset + entry.$1] == entry.$2,
      );
  if (starts('fLaC')) return 'flac';
  if (starts('OggS')) return 'ogg';
  if (starts('RIFF') && starts('WAVE', 8)) return 'wav';
  if (starts('ftyp', 4)) return 'm4a';
  if (starts('ID3')) return 'mp3';
  if (bytes.length >= 4 && bytes[0] == 0xff && bytes[1] & 0xe0 == 0xe0) {
    return bytes[1] & 0x16 == 0x10 ? 'aac' : 'mp3';
  }
  throw const FormatException('Unsupported audio container');
}
