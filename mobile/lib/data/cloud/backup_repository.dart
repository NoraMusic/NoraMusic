import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';

/// 把 JSON 结构编码为键排序后的规范文本，保证同一内容始终得到
/// 相同字节，从而让备份校验和可复现。
String canonicalJson(Object? value) {
  // 递归重建 Map/List，Map 键按字典序排序。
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

/// 一份本地歌单备份文档（未加密，schema v1），含编解码与校验。
class BackupDocument {
  /// 以歌单列表与生成时间（ISO-8601）构造备份文档。
  BackupDocument(this.playlists, this.generatedAt);
  final List<Map<String, dynamic>> playlists;
  final String generatedAt;
  /// 备份文件大小上限，超出即视为非法。
  static const maxBytes = 16 * 1024 * 1024;
  /// 序列化为规范 JSON 字节流，并附加内容 sha256 校验和。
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

  /// 从字节流解析备份：限长、字段白名单、schema 版本、校验和与
  /// 歌单结构逐一验证，任一不符统一抛 INVALID_BACKUP。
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

/// 备份的导入导出与云端上传下载入口，基于云仓库与本地文档表。
class BackupRepository {
  /// 注入负责云通信的 [CloudRepository]。
  BackupRepository(this.cloud);
  final CloudRepository cloud;
  /// 把本地全部歌单快照打包成一份带时间戳的备份文档。
  Future<BackupDocument> exportLocal() async => BackupDocument(
    await cloud.store.list('local-playlists'),
    DateTime.now().toUtc().toIso8601String(),
  );

  /// 通过系统保存对话框把备份写为 JSON 文件。
  Future<bool> saveFile(BackupDocument document, ServiceCall call) async {
    call.check();
    final path = await FilePicker.platform.saveFile(
      dialogTitle: '导出本地备份',
      fileName: 'noramusic-backup.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: document.encode(),
    );
    call.check();
    return path != null;
  }

  /// 让用户挑选备份文件并流式读入；边读边检查取消与大小上限。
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

  /// 对比备份与本地歌单，统计将新增和将冲突（内容不同）的条目数。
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

  /// 在单个事务内写回本地歌单；replace=false 时跳过已存在的同名条目。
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

  /// 上传备份到云端；multipart 表单携带校验和与幂等操作 ID。
  Future<String> upload(BackupDocument document, ServiceCall call) async {
    final bytes = document.encode();
    BackupDocument.decode(bytes);
    call.check();
    final checksum = 'sha256:${sha256.convert(bytes)}';
    final p = cloud.requirePartition();
    // 用「分区:校验和」作收据键，重启、重试或双击导入都复用同一 operationId。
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

  /// 从云端下载指定备份，核对字节数与校验和后才解析。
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
