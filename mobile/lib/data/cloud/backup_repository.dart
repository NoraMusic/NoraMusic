import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/routing/share_deep_link.dart';
import 'package:noramusic/domain/models/shared_track_snapshot.dart';

String canonicalJson(Object? value) {
  Object? ordered(Object? v) {
    if (v is Map) {
      final keys = v.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: ordered(v[key])};
    }
    if (v is List) return v.map(ordered).toList();
    return v;
  }

  return jsonEncode(ordered(value));
}

class BackupDocument {
  BackupDocument(this.playlists, this.generatedAt);
  final List<Map<String, dynamic>> playlists;
  final String generatedAt;
  static const maxBytes = 16 * 1024 * 1024;
  Uint8List encode() {
    final body = <String, dynamic>{
      'schemaVersion': 1,
      'generatedAt': generatedAt,
      'encrypted': false,
      'playlists': playlists,
    };
    body['checksum'] =
        'sha256:${sha256.convert(utf8.encode(canonicalJson(body)))}';
    return Uint8List.fromList(utf8.encode(canonicalJson(body)));
  }

  static BackupDocument decode(List<int> bytes) {
    try {
      if (bytes.length > maxBytes) throw const FormatException();
      final body = object(jsonDecode(utf8.decode(bytes)));
      if (body.keys.toSet().difference({
            'schemaVersion',
            'generatedAt',
            'encrypted',
            'playlists',
            'checksum',
          }).isNotEmpty ||
          body['schemaVersion'] != 1 ||
          body['encrypted'] != false ||
          DateTime.tryParse(body['generatedAt'] as String) == null) {
        throw const FormatException();
      }
      final checksum = body.remove('checksum');
      if (checksum !=
          'sha256:${sha256.convert(utf8.encode(canonicalJson(body)))}') {
        throw const FormatException();
      }
      final playlists = (body['playlists'] as List).map(object).toList();
      final ids = <String>{};
      for (final p in playlists) {
        CloudRepository.validatePlaylist(p);
        if (p['id'] is! String || !ids.add(p['id'] as String)) {
          throw const FormatException();
        }
      }
      return BackupDocument(playlists, body['generatedAt'] as String);
    } catch (_) {
      throw const ServiceFailure('INVALID_BACKUP');
    }
  }
}

class BackupRepository {
  BackupRepository(this.cloud);
  final CloudRepository cloud;
  Future<BackupDocument> exportLocal() async => BackupDocument(
    await cloud.store.list('local-playlists'),
    DateTime.now().toUtc().toIso8601String(),
  );

  Future<void> saveFile(BackupDocument document, ServiceCall call) async {
    call.check();
    await FilePicker.platform.saveFile(
      dialogTitle: '导出本地备份',
      fileName: 'noramusic-backup.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: document.encode(),
    );
    call.check();
  }

  Future<BackupDocument?> pickFile(ServiceCall call) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: false,
      withReadStream: true,
    );
    call.check();
    if (result == null) return null;
    final file = result.files.single;
    if (file.size > BackupDocument.maxBytes || file.readStream == null) {
      throw const ServiceFailure('INVALID_BACKUP');
    }
    final bytes = <int>[];
    await for (final chunk in file.readStream!) {
      call.check();
      if (bytes.length + chunk.length > BackupDocument.maxBytes) {
        throw const ServiceFailure('INVALID_BACKUP');
      }
      bytes.addAll(chunk);
    }
    return BackupDocument.decode(bytes);
  }

  Future<Map<String, int>> preview(BackupDocument document) async {
    var added = 0;
    var changed = 0;
    for (final p in document.playlists) {
      final old = await cloud.store.get('local-playlists', p['id'] as String);
      if (old == null) {
        added++;
      } else if (canonicalJson(old) != canonicalJson(p)) {
        changed++;
      }
    }
    return {'added': added, 'conflicts': changed};
  }

  Future<void> restore(
    BackupDocument document,
    ServiceCall call, {
    required bool replace,
  }) => cloud.store.transaction(() async {
    for (final p in document.playlists) {
      call.check();
      final id = p['id'] as String;
      if (!replace && await cloud.store.get('local-playlists', id) != null) {
        continue;
      }
      await cloud.store.put('local-playlists', id, p);
    }
    call.check();
  });

  Future<String> upload(BackupDocument document, ServiceCall call) async {
    final bytes = document.encode();
    BackupDocument.decode(bytes);
    call.check();
    final checksum = 'sha256:${sha256.convert(bytes)}';
    final p = cloud.requirePartition();
    // Persist the receipt key across restart, retry and double click.
    final key = '$p:$checksum';
    final operation = await cloud.store.transaction(() async {
      final saved = await cloud.store.get('backup-uploads', key);
      final id = saved?['operationId'] as String? ?? const Uuid().v4();
      await cloud.store.put('backup-uploads', key, {'operationId': id});
      call.check();
      return id;
    });
    final data = object(
      await cloud.request(
        'POST',
        ['backup'],
        call,
        expectedPartition: p,
        body: FormData.fromMap({
          'schemaVersion': '1',
          'encrypted': 'false',
          'checksum': checksum,
          'operationId': operation,
          'file': MultipartFile.fromBytes(bytes, filename: 'backup.json'),
        }),
      ),
    );
    return data['backupId'] as String;
  }

  Future<BackupDocument> download(
    Map<String, dynamic> item,
    ServiceCall call,
  ) async {
    final bytes = (await cloud.request(
      'GET',
      ['backup', item['backupId'] as String],
      call,
      responseType: ResponseType.bytes,
      maxBytes: BackupDocument.maxBytes,
    ) as List).cast<int>();
    if (bytes.length != item['sizeBytes'] ||
        'sha256:${sha256.convert(bytes)}' != item['checksum']) {
      throw const ServiceFailure('INVALID_BACKUP');
    }
    return BackupDocument.decode(bytes);
  }

  Future<Map<String, dynamic>> sharePlaylist(
    Map<String, dynamic> p,
    ServiceCall call, {
    required String operationId,
    required DateTime expiresAt,
    bool requireLogin = false,
  }) async {
    CloudRepository.validatePlaylist(p);
    final partition = cloud.requirePartition();
    final body = {
      'type': 'playlist',
      'targetId': p['id'],
      'title': p['title'],
      'accessPolicy': requireLogin ? 'login_required' : 'public',
      'expiresAt': expiresAt.toUtc().toIso8601String(),
      'snapshot': {
        'title': p['title'],
        'tracks': [
          for (final e in p['entries'] as List)
            {'trackKey': e['trackKey'], 'snapshot': e['snapshot']},
        ],
      },
    };
    final receiptKey = '$partition:$operationId';
    await cloud.store.transaction(() async {
      final saved = await cloud.store.get('share-requests', receiptKey);
      if (saved != null) return saved;
      final value = {
        'operationId': operationId,
        'partition': partition,
        ...body,
      };
      await cloud.store.put('share-requests', receiptKey, value);
      return value;
    });
    return retryShare(operationId, call, expectedPartition: partition);
  }

  Future<List<Map<String, dynamic>>> shareRequests() async {
    final partition = cloud.requirePartition();
    return (await cloud.store.list('share-requests'))
        .where((value) => value['partition'] == partition)
        .toList();
  }

  Future<void> revokeShare(String shareId, ServiceCall call) async {
    final partition = cloud.requirePartition();
    final owned = (await shareRequests())
        .where((request) => request['result']?['shareId'] == shareId)
        .toList();
    if (owned.isEmpty) throw const ServiceFailure('INVALID_SHARE');
    await cloud.request(
      'DELETE',
      ['share', shareId],
      call,
      expectedPartition: partition,
    );
    for (final request in owned) {
      await cloud.store.remove(
        'share-requests',
        '$partition:${request['operationId']}',
      );
    }
  }

  Future<Map<String, dynamic>> retryShare(
    String operationId,
    ServiceCall call, {
    String? expectedPartition,
  }) async {
    final partition = expectedPartition ?? cloud.requirePartition();
    final receiptKey = '$partition:$operationId';
    final persisted = await cloud.store.get('share-requests', receiptKey);
    if (persisted == null) throw const ServiceFailure('INVALID_SHARE');
    final body = Map<String, dynamic>.from(persisted)
      ..remove('partition')
      ..remove('result');
    final result = object(
      await cloud.request(
        'POST',
        ['share'],
        call,
        expectedPartition: partition,
        body: body,
      ),
    );
    final parsed = ShareDeepLink.parse(
      Uri.parse(result['publicUrl'] as String),
      expectedServerBase: cloud.base,
    );
    if (parsed == null || parsed.shareId != result['shareId']) {
      throw const ServiceFailure('UNTRUSTED_ORIGIN');
    }
    call.check();
    await cloud.store.put('share-requests', receiptKey, {
      ...persisted,
      'partition': partition,
      'result': result,
    });
    return result;
  }

  Future<Map<String, dynamic>> readShare(String link, ServiceCall call) async {
    // Validate the raw input before deep-link parsing normalizes it.
    serviceBase(link, allowHttp: true);
    final parsed = ShareDeepLink.parse(Uri.parse(link));
    if (parsed == null) throw const ServiceFailure('INVALID_SHARE');
    final base = serviceBase(parsed.serverBase.toString(), allowHttp: true);
    final result = object(
      await cloud.request(
        'GET',
        ['share', parsed.shareId],
        call,
        target: base,
        authenticated: cloud.loggedIn && base == cloud.base,
      ),
    );
    final snapshot = object(result['snapshot']);
    if (result['type'] == 'track') {
      SharedTrackSnapshot.fromJson(snapshot);
    } else if ({'playlist', 'album'}.contains(result['type'])) {
      if (snapshot.keys.any(
            (key) => !{'title', 'coverUrl', 'tracks'}.contains(key),
          ) ||
          snapshot['title'] is! String ||
          snapshot['tracks'] is! List ||
          (snapshot['tracks'] as List).length > 500) {
        throw const ServiceFailure('INVALID_SHARE');
      }
      for (final raw in snapshot['tracks'] as List) {
        final entry = object(raw);
        if (entry.keys.any((key) => !{'trackKey', 'snapshot'}.contains(key)) ||
            SharedTrackSnapshot.fromJson(object(entry['snapshot'])).key
                    .toString() !=
                entry['trackKey']) {
          throw const ServiceFailure('INVALID_SHARE');
        }
      }
    } else {
      throw const ServiceFailure('INVALID_SHARE');
    }
    final public = ShareDeepLink.parse(
      Uri.parse(result['publicUrl'] as String),
      expectedServerBase: base,
    );
    if (public?.shareId != parsed.shareId) {
      throw const ServiceFailure('INVALID_SHARE');
    }
    return result;
  }
}
