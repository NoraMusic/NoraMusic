import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';
import 'package:dart_smb2/dart_smb2.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/nas_backup/application/nas_backup_background.dart';
import 'package:path/path.dart' as p;

enum NasBackupStatus {
  unconfigured,
  idle,
  testing,
  waiting,
  running,
  completed,
  failed,
}

enum NasConnectionStatus {
  unknown,
  checking,
  connected,
  permissionDenied,
  disconnected,
}

/// 周期性任务只能表达“最早多久后再次运行”，实际时间仍由系统调度。
/// 这些选项覆盖常见 NAS/文件同步客户端的使用场景，同时避免让用户选择
/// 一个 Android WorkManager 无法可靠保证的精确时刻。
enum NasBackupInterval {
  hourly(Duration(hours: 1), '每 1 小时'),
  everySixHours(Duration(hours: 6), '每 6 小时'),
  everyTwelveHours(Duration(hours: 12), '每 12 小时'),
  daily(Duration(days: 1), '每天'),
  weekly(Duration(days: 7), '每周');

  const NasBackupInterval(this.duration, this.label);

  final Duration duration;
  final String label;

  static NasBackupInterval fromJson(Object? value) {
    if (value is String) {
      for (final interval in values) {
        if (interval.name == value || interval.label == value) return interval;
      }
    }
    return everySixHours;
  }
}

final class NasBackupConfig {
  const NasBackupConfig({
    this.host = '',
    this.port = 445,
    this.share = '',
    this.remoteShare = '',
    this.remoteRoot = 'NoraMusic',
    this.username = '',
    this.domain = '',
    this.autoBackup = false,
    this.requireCharging = true,
    this.requireUnmetered = true,
    this.backupInterval = NasBackupInterval.everySixHours,
    this.dailyBackupHour = 2,
    this.dailyBackupMinute = 0,
  });

  final String host;
  final int port;

  /// A user-facing title for this NAS connection.
  final String share;

  /// The actual SMB share selected from the server.
  final String remoteShare;
  final String remoteRoot;
  final String username;
  final String domain;
  final bool autoBackup;
  final bool requireCharging;
  final bool requireUnmetered;
  final NasBackupInterval backupInterval;
  final int dailyBackupHour;
  final int dailyBackupMinute;

  String get effectiveShare =>
      remoteShare.trim().isNotEmpty ? remoteShare.trim() : share.trim();

  bool get configured => host.trim().isNotEmpty && effectiveShare.isNotEmpty;

  NasBackupConfig copyWith({
    String? host,
    int? port,
    String? share,
    String? remoteShare,
    String? remoteRoot,
    String? username,
    String? domain,
    bool? autoBackup,
    bool? requireCharging,
    bool? requireUnmetered,
    NasBackupInterval? backupInterval,
    int? dailyBackupHour,
    int? dailyBackupMinute,
  }) => NasBackupConfig(
    host: host ?? this.host,
    port: port ?? this.port,
    share: share ?? this.share,
    remoteShare: remoteShare ?? this.remoteShare,
    remoteRoot: remoteRoot ?? this.remoteRoot,
    username: username ?? this.username,
    domain: domain ?? this.domain,
    autoBackup: autoBackup ?? this.autoBackup,
    requireCharging: requireCharging ?? this.requireCharging,
    requireUnmetered: requireUnmetered ?? this.requireUnmetered,
    backupInterval: backupInterval ?? this.backupInterval,
    dailyBackupHour: dailyBackupHour ?? this.dailyBackupHour,
    dailyBackupMinute: dailyBackupMinute ?? this.dailyBackupMinute,
  );

  Map<String, dynamic> toJson() => {
    'host': host,
    'port': port,
    'share': share,
    'remoteShare': remoteShare,
    'remoteRoot': remoteRoot,
    'username': username,
    'domain': domain,
    'autoBackup': autoBackup,
    'requireCharging': requireCharging,
    'requireUnmetered': requireUnmetered,
    'backupInterval': backupInterval.name,
    'dailyBackupHour': dailyBackupHour,
    'dailyBackupMinute': dailyBackupMinute,
  };

  factory NasBackupConfig.fromJson(Map<String, dynamic> json) =>
      NasBackupConfig(
        host: json['host'] as String? ?? '',
        port: (json['port'] as num?)?.toInt() ?? 445,
        share: json['share'] as String? ?? '',
        remoteShare: json['remoteShare'] as String? ?? '',
        remoteRoot: json['remoteRoot'] as String? ?? 'NoraMusic',
        username: json['username'] as String? ?? '',
        domain: json['domain'] as String? ?? '',
        autoBackup: json['autoBackup'] as bool? ?? false,
        requireCharging: json['requireCharging'] as bool? ?? true,
        requireUnmetered: json['requireUnmetered'] as bool? ?? true,
        backupInterval: NasBackupInterval.fromJson(json['backupInterval']),
        dailyBackupHour: _readTimePart(json['dailyBackupHour'], 2, 23),
        dailyBackupMinute: _readTimePart(json['dailyBackupMinute'], 0, 59),
      );
}

int _readTimePart(Object? value, int fallback, int max) {
  final parsed = value is num ? value.toInt() : fallback;
  return parsed.clamp(0, max).toInt();
}

Duration dailyBackupInitialDelay(
  DateTime now, {
  required int hour,
  required int minute,
}) {
  final today = DateTime(now.year, now.month, now.day, hour, minute);
  final next = today.isAfter(now)
      ? today
      : DateTime(now.year, now.month, now.day + 1, hour, minute);
  return next.difference(now);
}

final class NasBackupState {
  const NasBackupState({
    this.config = const NasBackupConfig(),
    this.status = NasBackupStatus.unconfigured,
    this.filesTotal = 0,
    this.filesDone = 0,
    this.bytesTotal = 0,
    this.bytesDone = 0,
    this.filesSkipped = 0,
    this.filesVersioned = 0,
    this.currentFile,
    this.lastSuccessAt,
    this.lastError,
    this.connectionStatus = NasConnectionStatus.unknown,
    this.lastConnectionCheckAt,
    this.connectionError,
  });

  final NasBackupConfig config;
  final NasBackupStatus status;
  final int filesTotal;
  final int filesDone;
  final int bytesTotal;
  final int bytesDone;
  final int filesSkipped;
  final int filesVersioned;
  final String? currentFile;
  final DateTime? lastSuccessAt;
  final String? lastError;
  final NasConnectionStatus connectionStatus;
  final DateTime? lastConnectionCheckAt;
  final String? connectionError;

  double? get progress => bytesTotal <= 0 ? null : bytesDone / bytesTotal;

  NasBackupState copyWith({
    NasBackupConfig? config,
    NasBackupStatus? status,
    int? filesTotal,
    int? filesDone,
    int? bytesTotal,
    int? bytesDone,
    int? filesSkipped,
    int? filesVersioned,
    String? currentFile,
    DateTime? lastSuccessAt,
    String? lastError,
    NasConnectionStatus? connectionStatus,
    DateTime? lastConnectionCheckAt,
    String? connectionError,
    bool clearCurrentFile = false,
    bool clearError = false,
    bool clearConnectionError = false,
  }) => NasBackupState(
    config: config ?? this.config,
    status: status ?? this.status,
    filesTotal: filesTotal ?? this.filesTotal,
    filesDone: filesDone ?? this.filesDone,
    bytesTotal: bytesTotal ?? this.bytesTotal,
    bytesDone: bytesDone ?? this.bytesDone,
    filesSkipped: filesSkipped ?? this.filesSkipped,
    filesVersioned: filesVersioned ?? this.filesVersioned,
    currentFile: clearCurrentFile ? null : (currentFile ?? this.currentFile),
    lastSuccessAt: lastSuccessAt ?? this.lastSuccessAt,
    lastError: clearError ? null : (lastError ?? this.lastError),
    connectionStatus: connectionStatus ?? this.connectionStatus,
    lastConnectionCheckAt: lastConnectionCheckAt ?? this.lastConnectionCheckAt,
    connectionError: clearConnectionError
        ? null
        : (connectionError ?? this.connectionError),
  );
}

abstract interface class NasStorageClient {
  Future<void> testConnection({String? remoteRoot});
  Future<bool> exists(String remotePath);
  Future<void> delete(String remotePath);
  Future<List<int>?> readBytes(String remotePath);
  Future<void> ensureDirectory(String path);
  Future<void> upload(
    String remotePath,
    Stream<List<int>> source, {
    required int length,
    required void Function(int sent) onProgress,
  });
  Future<void> writeBytes(String remotePath, List<int> bytes);
  Future<void> rename(String from, String to);
  Future<void> disconnect();
}

final class SmbNasStorageClient implements NasStorageClient {
  SmbNasStorageClient(this.config, this.password);

  final NasBackupConfig config;
  final String password;
  Smb2Pool? _pool;

  Future<Smb2Pool> get pool async => _pool ??= await Smb2Pool.connect(
    host: _smbEndpoint(config.host.trim(), config.port),
    share: config.effectiveShare,
    user: config.username.trim(),
    password: password,
    domain: config.domain.trim(),
    workers: 1,
    timeoutSeconds: 30,
    seal: true,
    signing: true,
    version: Smb2Version.any3,
  );

  @override
  Future<void> testConnection({String? remoteRoot}) async {
    final value = await pool;
    await value.listDirectory('');
    if (remoteRoot == null) return;

    final target = splitRemotePath(remoteRoot).join('/');
    await ensureDirectory(target);
    final probe = joinRemotePath(
      target,
      '.noramusic-write-test-${DateTime.now().microsecondsSinceEpoch}',
    );
    var wrote = false;
    try {
      await value.writeFile(probe, Uint8List.fromList(const [78, 77]));
      wrote = true;
    } finally {
      if (wrote) {
        try {
          await value.deleteFile(probe);
        } catch (_) {
          // If the write succeeded but deletion is denied, the caller still
          // gets a clear permission error.
          rethrow;
        }
      }
    }
  }

  @override
  Future<bool> exists(String remotePath) async =>
      (await pool).exists(remotePath);

  @override
  Future<void> delete(String remotePath) async {
    final value = await pool;
    if (await value.exists(remotePath)) await value.deleteFile(remotePath);
  }

  @override
  Future<List<int>?> readBytes(String remotePath) async {
    final value = await pool;
    if (!await value.exists(remotePath)) return null;
    return value.readFile(remotePath);
  }

  @override
  Future<void> ensureDirectory(String path) async {
    final value = await pool;
    var current = '';
    for (final segment in splitRemotePath(path)) {
      current = current.isEmpty ? segment : '$current/$segment';
      try {
        await value.mkdir(current);
      } catch (_) {
        // mkdir is intentionally idempotent; stat below distinguishes an
        // existing directory from a path that cannot be used.
        final stat = await value.stat(current);
        if (!stat.isDirectory) rethrow;
      }
    }
  }

  @override
  Future<void> upload(
    String remotePath,
    Stream<List<int>> source, {
    required int length,
    required void Function(int sent) onProgress,
  }) async {
    var sent = 0;
    final value = await pool;
    await value.streamWrite(
      remotePath,
      source.map((chunk) {
        sent += chunk.length;
        onProgress(sent);
        return Uint8List.fromList(chunk);
      }),
    );
    if (sent != length) {
      throw const ServiceFailure('UPLOAD_INCOMPLETE');
    }
  }

  @override
  Future<void> writeBytes(String remotePath, List<int> bytes) async {
    await (await pool).writeFile(remotePath, Uint8List.fromList(bytes));
  }

  @override
  Future<void> rename(String from, String to) =>
      pool.then((value) => value.rename(from, to));

  @override
  Future<void> disconnect() async {
    final value = _pool;
    _pool = null;
    await value?.disconnect();
  }

  Future<List<String>> listDirectories(String path) async {
    final entries = await (await pool).listDirectory(path);
    return entries
        .where((entry) => entry.isDirectory)
        .map((entry) => entry.name)
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }
}

String _smbEndpoint(String host, int port) {
  if (port == 445) return host;
  if (host.contains(':') && !host.startsWith('[')) return '[$host]:$port';
  return '$host:$port';
}

final class NasBackupRepository {
  NasBackupRepository(this.persistence, this.secrets);

  final LibraryPersistence persistence;
  final SecretStore secrets;
  static const configKey = 'nas-backup-config';
  static const runtimeKey = 'nas-backup-runtime';
  static const secretKey = 'nas-backup-password';

  NasBackupConfig readConfig() {
    final value = persistence.read(configKey);
    if (value == null) return const NasBackupConfig();
    try {
      return NasBackupConfig.fromJson(value);
    } catch (_) {
      return const NasBackupConfig();
    }
  }

  Future<void> saveConfig(NasBackupConfig config, String password) async {
    validateConfig(config);
    await persistence.writeConfirmed(configKey, config.toJson());
    await secrets.write(secretKey, password);
  }

  Future<String> password() async => await secrets.read(secretKey) ?? '';

  DateTime? lastSuccess() {
    final raw = persistence.read(runtimeKey)?['lastSuccessAt'];
    return raw is String ? DateTime.tryParse(raw)?.toUtc() : null;
  }

  String? lastError() => persistence.read(runtimeKey)?['lastError'] as String?;

  Future<void> saveSuccess(DateTime value) => persistence.write(runtimeKey, {
    'lastSuccessAt': value.toUtc().toIso8601String(),
    'lastError': null,
  });

  Future<void> saveFailure(String error) => persistence.write(runtimeKey, {
    'lastSuccessAt': lastSuccess()?.toUtc().toIso8601String(),
    'lastError': error,
  });

  static void validateConfig(NasBackupConfig config) {
    if (config.host.contains(RegExp(r'[\s\\/]')) ||
        config.host.trim().isEmpty ||
        config.port < 1 ||
        config.port > 65535 ||
        config.effectiveShare.isEmpty) {
      throw const ServiceFailure('INVALID_NAS_CONFIG');
    }
  }
}

String nasFailureText(Object error) {
  if (error case final Smb2Exception smb) {
    return failureText(
      ServiceFailure(switch (smb.type) {
        Smb2ErrorType.auth => 'AUTH_INVALID',
        Smb2ErrorType.accessDenied => 'ACCESS_DENIED',
        Smb2ErrorType.diskFull => 'DISK_FULL',
        Smb2ErrorType.timeout => 'TIMEOUT',
        Smb2ErrorType.connection => 'NETWORK_UNAVAILABLE',
        _ => 'LOCAL_OPERATION_FAILED',
      }),
    );
  }
  return failureText(error);
}

final class NasBackupRunner {
  NasBackupRunner({
    required this.directories,
    required this.client,
    required this.remoteRoot,
  });

  final LocalAudioDirectories directories;
  final NasStorageClient client;
  final String remoteRoot;

  Future<NasBackupResult> run({
    required void Function(NasBackupProgress progress) onProgress,
    required void Function() check,
  }) async {
    final root = await directories.downloads();
    await client.testConnection(remoteRoot: remoteRoot);
    final remoteManifest = await _readManifest();
    final scanned = await _scan(root, check);
    final files = <_LocalBackupFile>[];
    var skippedExisting = 0;
    var versionedExisting = 0;
    final replaceRemote = <String>{};
    final configRoot = splitRemotePath(remoteRoot).join('/');
    // The selected directory is the backup root. Do not add another nested
    // directory below the path the user chose.
    final base = configRoot;
    for (final file in scanned) {
      check();
      final relative = file.relativePath(root);
      final remote = joinRemotePath(base, relative);
      final item = remoteManifest[relative];
      final remoteExists = await client.exists(remote);
      final action = planRemoteFileAction(
        remoteExists: remoteExists,
        manifestEntry: item,
        sizeBytes: file.size,
        modifiedAt: file.modified,
        sha256: file.sha256,
      );
      if (action == NasRemoteFileAction.skip) {
        skippedExisting++;
        continue;
      }
      if (action == NasRemoteFileAction.version) {
        // The destination has a different version. Keep it before uploading
        // the local source version instead of silently overwriting it.
        replaceRemote.add(remote);
        versionedExisting++;
      }
      files.add(file);
    }
    final bytes = files.fold<int>(0, (sum, file) => sum + file.size);
    onProgress(NasBackupProgress(files.length, 0, bytes, 0, null));
    await client.ensureDirectory(base);
    var doneFiles = 0;
    var doneBytes = 0;
    for (final file in files) {
      check();
      final relative = file.relativePath(root);
      final remote = joinRemotePath(base, relative.replaceAll('\\', '/'));
      await client.ensureDirectory(parentRemotePath(remote));
      if (replaceRemote.contains(remote)) {
        await _preserveRemoteFile(remote);
      }
      final temp = '$remote.part-${DateTime.now().microsecondsSinceEpoch}';
      onProgress(
        NasBackupProgress(files.length, doneFiles, bytes, doneBytes, relative),
      );
      try {
        await client.upload(
          temp,
          file.file.openRead(),
          length: file.size,
          onProgress: (sent) => onProgress(
            NasBackupProgress(
              files.length,
              doneFiles,
              bytes,
              doneBytes + sent,
              relative,
            ),
          ),
        );
        check();
        final afterUpload = await file.file.stat();
        if (afterUpload.size != file.size ||
            afterUpload.modified != file.modified) {
          throw const ServiceFailure('LOCAL_FILE_CHANGED');
        }
        await client.rename(temp, remote);
      } catch (_) {
        try {
          await client.delete(temp);
        } catch (_) {
          // Cleanup is best effort; the next task uses a unique temp path.
        }
        rethrow;
      }
      doneFiles++;
      doneBytes += file.size;
      onProgress(
        NasBackupProgress(files.length, doneFiles, bytes, doneBytes, relative),
      );
    }
    final manifestFiles = <String, dynamic>{...remoteManifest};
    for (final file in scanned) {
      manifestFiles[file.relativePath(root)] = {
        'relativePath': file.relativePath(root),
        'sizeBytes': file.size,
        'modifiedAt': file.modified.toUtc().toIso8601String(),
        'sha256': file.sha256,
        'uploadedAt': DateTime.now().toUtc().toIso8601String(),
      };
    }
    final manifest = <String, dynamic>{
      'schemaVersion': 1,
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'files': manifestFiles.values.toList(),
    };
    final manifestPath = joinRemotePath(configRoot, '.noramusic-manifest.json');
    // writeBytes truncates/replaces the manifest in place. Renaming over an
    // existing SMB file is not supported by every NAS implementation and can
    // make an otherwise completed backup report LOCAL_OPERATION_FAILED.
    await client.writeBytes(manifestPath, utf8.encode(jsonEncode(manifest)));
    return NasBackupResult(
      files.length,
      bytes,
      skippedExisting,
      versionedExisting,
    );
  }

  Future<void> _preserveRemoteFile(String remote) async {
    final stamp = _backupStamp(DateTime.now().toUtc());
    final extension = p.extension(remote);
    final withoutExtension = extension.isEmpty
        ? remote
        : remote.substring(0, remote.length - extension.length);
    var candidate = '$withoutExtension.backup-$stamp$extension';
    var attempt = 1;
    while (await client.exists(candidate)) {
      candidate = '$withoutExtension.backup-$stamp-$attempt$extension';
      attempt++;
    }
    await client.rename(remote, candidate);
  }

  Future<Map<String, dynamic>> _readManifest() async {
    final path = joinRemotePath(remoteRoot, '.noramusic-manifest.json');
    final bytes = await client.readBytes(path);
    if (bytes == null || bytes.isEmpty) return {};
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      final entries = decoded is Map ? decoded['files'] : null;
      if (entries is! List) return {};
      return {
        for (final item in entries)
          if (item is Map && item['relativePath'] is String)
            item['relativePath'] as String: Map<String, dynamic>.from(item),
      };
    } catch (_) {
      return {};
    }
  }

  Future<List<_LocalBackupFile>> _scan(
    Directory root,
    void Function() check,
  ) async {
    final result = <_LocalBackupFile>[];
    if (!await root.exists()) return result;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      check();
      if (entity is! File) continue;
      final extension = p.extension(entity.path).toLowerCase();
      if (!{
        '.mp3',
        '.flac',
        '.ogg',
        '.wav',
        '.m4a',
        '.aac',
        '.lrc',
      }.contains(extension)) {
        continue;
      }
      final name = p.basename(entity.path);
      if (name.contains('.part') || name.contains('.tag-')) continue;
      final stat = await entity.stat();
      if (stat.type != FileSystemEntityType.file || stat.size == 0) continue;
      final candidate = _LocalBackupFile(entity, stat.size, stat.modified, '');
      final digest = await _sha256(candidate, check);
      final after = await entity.stat();
      if (after.size != stat.size || after.modified != stat.modified) continue;
      result.add(_LocalBackupFile(entity, stat.size, stat.modified, digest));
    }
    return result..sort((a, b) => a.path.compareTo(b.path));
  }

  Future<String> _sha256(_LocalBackupFile file, void Function() check) async {
    final sink = AccumulatorSink<Digest>();
    final input = sha256.startChunkedConversion(sink);
    await for (final chunk in file.file.openRead()) {
      check();
      input.add(chunk);
    }
    input.close();
    return sink.events.single.toString();
  }
}

final class _LocalBackupFile {
  _LocalBackupFile(this.file, this.size, this.modified, this.sha256);
  final File file;
  final int size;
  final DateTime modified;
  final String sha256;
  String get path => file.path;
  String relativePath(Directory root) =>
      p.relative(path, from: root.path).replaceAll('\\', '/');
}

final class NasBackupProgress {
  const NasBackupProgress(
    this.filesTotal,
    this.filesDone,
    this.bytesTotal,
    this.bytesDone,
    this.currentFile,
  );
  final int filesTotal;
  final int filesDone;
  final int bytesTotal;
  final int bytesDone;
  final String? currentFile;
}

final class NasBackupResult {
  const NasBackupResult(
    this.files,
    this.bytes, [
    this.skippedExisting = 0,
    this.versionedExisting = 0,
  ]);
  final int files;
  final int bytes;
  final int skippedExisting;
  final int versionedExisting;
}

String _backupStamp(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}'
    '${value.month.toString().padLeft(2, '0')}'
    '${value.day.toString().padLeft(2, '0')}-'
    '${value.hour.toString().padLeft(2, '0')}'
    '${value.minute.toString().padLeft(2, '0')}'
    '${value.second.toString().padLeft(2, '0')}';

bool manifestEntryMatches(
  Map<String, dynamic>? entry, {
  required int sizeBytes,
  required DateTime modifiedAt,
  required String sha256,
}) =>
    entry?['sizeBytes'] == sizeBytes &&
    entry?['modifiedAt'] == modifiedAt.toUtc().toIso8601String() &&
    entry?['sha256'] == sha256;

enum NasRemoteFileAction { upload, skip, version }

NasRemoteFileAction planRemoteFileAction({
  required bool remoteExists,
  required Map<String, dynamic>? manifestEntry,
  required int sizeBytes,
  required DateTime modifiedAt,
  required String sha256,
}) {
  if (!remoteExists) return NasRemoteFileAction.upload;
  // A file without an index entry may have been created by an older client.
  // Keep it and avoid duplicating it during the first indexed run.
  if (manifestEntry == null) return NasRemoteFileAction.skip;
  return manifestEntryMatches(
        manifestEntry,
        sizeBytes: sizeBytes,
        modifiedAt: modifiedAt,
        sha256: sha256,
      )
      ? NasRemoteFileAction.skip
      : NasRemoteFileAction.version;
}

String joinRemotePath(String first, String second) =>
    [...splitRemotePath(first), ...splitRemotePath(second)].join('/');

String parentRemotePath(String path) {
  final parts = splitRemotePath(path);
  return parts.length <= 1 ? '' : parts.sublist(0, parts.length - 1).join('/');
}

List<String> splitRemotePath(String path) {
  final value = path.trim().replaceAll('\\', '/');
  if (value.isEmpty) return const [];
  final parts = value.split('/').where((part) => part.isNotEmpty).toList();
  if (parts.any(
    (part) =>
        part == '.' || part == '..' || part.contains(RegExp(r'[\x00-\x1f]')),
  )) {
    throw const ServiceFailure('INVALID_NAS_PATH');
  }
  return parts;
}

final nasBackupRepositoryProvider = Provider<NasBackupRepository>(
  (ref) => NasBackupRepository(
    ref.watch(libraryPersistenceProvider),
    const DeviceSecretStore(),
  ),
);

final nasBackupProvider = NotifierProvider<NasBackupController, NasBackupState>(
  NasBackupController.new,
);

class NasBackupController extends Notifier<NasBackupState> {
  ServiceCall? _call;

  NasBackupRepository get repository => ref.read(nasBackupRepositoryProvider);

  @override
  NasBackupState build() {
    final config = repository.readConfig();
    return NasBackupState(
      config: config,
      status: config.configured
          ? NasBackupStatus.idle
          : NasBackupStatus.unconfigured,
      lastSuccessAt: repository.lastSuccess(),
      lastError: repository.lastError(),
    );
  }

  Future<void> save(NasBackupConfig config, String password) async {
    await repository.saveConfig(config, password);
    await syncNasBackupSchedule(config);
    state = state.copyWith(
      config: config,
      status: NasBackupStatus.idle,
      clearError: true,
    );
  }

  Future<void> testConnection() async {
    await testDraft(state.config, await repository.password());
  }

  Future<List<String>> browseShares(
    NasBackupConfig config,
    String password,
  ) async {
    _validateServerDraft(config);
    final shares = await Smb2Pool.listSharesOn(
      host: _smbEndpoint(config.host.trim(), config.port),
      user: config.username.trim(),
      password: password,
      domain: config.domain.trim(),
    );
    return shares
        .where((share) => share.isDisk && !share.isHidden)
        .map((share) => share.name)
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Future<List<String>> browseDirectories(
    NasBackupConfig config,
    String password, {
    required String share,
    required String path,
  }) async {
    _validateServerDraft(config);
    if (share.trim().isEmpty) {
      throw const ServiceFailure('INVALID_NAS_CONFIG');
    }
    final client = SmbNasStorageClient(
      config.copyWith(remoteShare: share.trim()),
      password,
    );
    try {
      return await client.listDirectories(splitRemotePath(path).join('/'));
    } finally {
      await client.disconnect();
    }
  }

  void _validateServerDraft(NasBackupConfig config) {
    if (config.host.contains(RegExp(r'[\s\\/]')) ||
        config.host.trim().isEmpty ||
        config.port < 1 ||
        config.port > 65535) {
      throw const ServiceFailure('INVALID_NAS_CONFIG');
    }
  }

  Future<void> testDraft(NasBackupConfig config, String password) async {
    NasBackupRepository.validateConfig(config);
    state = state.copyWith(
      connectionStatus: NasConnectionStatus.checking,
      clearConnectionError: true,
    );
    final client = SmbNasStorageClient(config, password);
    try {
      await client.testConnection(remoteRoot: config.remoteRoot);
      state = state.copyWith(
        connectionStatus: NasConnectionStatus.connected,
        lastConnectionCheckAt: DateTime.now().toUtc(),
        clearConnectionError: true,
      );
    } catch (error) {
      final text = nasFailureText(error);
      state = state.copyWith(
        connectionStatus:
            error is Smb2Exception && error.type == Smb2ErrorType.accessDenied
            ? NasConnectionStatus.permissionDenied
            : NasConnectionStatus.disconnected,
        lastConnectionCheckAt: DateTime.now().toUtc(),
        connectionError: text,
      );
      rethrow;
    } finally {
      try {
        await client.disconnect();
      } catch (_) {
        // A successful connection check must not be turned into an error by
        // cleanup of the SMB session.
      }
    }
  }

  Future<void> backup() async {
    final config = state.config;
    NasBackupRepository.validateConfig(config);
    state = state.copyWith(status: NasBackupStatus.running, clearError: true);
    final call = ServiceCall(timeout: const Duration(hours: 12));
    _call = call;
    SmbNasStorageClient? client;
    try {
      final activeClient = SmbNasStorageClient(
        config,
        await repository.password(),
      );
      client = activeClient;
      final result =
          await NasBackupRunner(
            directories: ref.read(localAudioDirectoriesProvider),
            client: activeClient,
            remoteRoot: config.remoteRoot,
          ).run(
            check: call.check,
            onProgress: (progress) {
              call.check();
              state = state.copyWith(
                status: NasBackupStatus.running,
                filesTotal: progress.filesTotal,
                filesDone: progress.filesDone,
                bytesTotal: progress.bytesTotal,
                bytesDone: progress.bytesDone,
                currentFile: progress.currentFile,
              );
            },
          );
      try {
        await repository.saveSuccess(DateTime.now());
      } catch (error, stack) {
        // The NAS operation has completed. A failure to persist the local
        // history must not turn a successful remote backup into an error.
        debugPrint('NAS backup history write failed: $error\n$stack');
      }
      state = state.copyWith(
        status: NasBackupStatus.completed,
        filesTotal: result.files,
        filesDone: result.files,
        bytesTotal: result.bytes,
        bytesDone: result.bytes,
        filesSkipped: result.skippedExisting,
        filesVersioned: result.versionedExisting,
        lastSuccessAt: DateTime.now().toUtc(),
        clearCurrentFile: true,
      );
    } catch (error) {
      final text = nasFailureText(error);
      try {
        await repository.saveFailure(text);
      } catch (saveError, saveStack) {
        debugPrint(
          'NAS backup failure history write failed: $saveError\n$saveStack',
        );
      }
      state = state.copyWith(status: NasBackupStatus.failed, lastError: text);
      rethrow;
    } finally {
      call.finish();
      _call = null;
      try {
        await client?.disconnect();
      } catch (_) {
        // Disconnect is best-effort; the backup result is already settled.
      }
    }
  }

  void cancel() => _call?.cancel();
}
