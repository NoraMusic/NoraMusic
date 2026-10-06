import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';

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
}
