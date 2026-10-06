import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dart_smb2/dart_smb2.dart';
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

final class NasBackupConfig {
  const NasBackupConfig({
    this.host = '',
    this.port = 445,
    this.share = '',
    this.remoteRoot = 'NoraMusic',
    this.username = '',
    this.domain = '',
    this.autoBackup = false,
    this.requireCharging = true,
    this.requireUnmetered = true,
  });

  final String host;
  final int port;
  final String share;
  final String remoteRoot;
  final String username;
  final String domain;
  final bool autoBackup;
  final bool requireCharging;
  final bool requireUnmetered;

  bool get configured => host.trim().isNotEmpty && share.trim().isNotEmpty;

  NasBackupConfig copyWith({
    String? host,
    int? port,
    String? share,
    String? remoteRoot,
    String? username,
    String? domain,
    bool? autoBackup,
    bool? requireCharging,
    bool? requireUnmetered,
  }) => NasBackupConfig(
    host: host ?? this.host,
    port: port ?? this.port,
    share: share ?? this.share,
    remoteRoot: remoteRoot ?? this.remoteRoot,
    username: username ?? this.username,
    domain: domain ?? this.domain,
    autoBackup: autoBackup ?? this.autoBackup,
    requireCharging: requireCharging ?? this.requireCharging,
    requireUnmetered: requireUnmetered ?? this.requireUnmetered,
  );

  Map<String, dynamic> toJson() => {
    'host': host,
    'port': port,
    'share': share,
    'remoteRoot': remoteRoot,
    'username': username,
    'domain': domain,
    'autoBackup': autoBackup,
    'requireCharging': requireCharging,
    'requireUnmetered': requireUnmetered,
  };

  factory NasBackupConfig.fromJson(Map<String, dynamic> json) =>
      NasBackupConfig(
        host: json['host'] as String? ?? '',
        port: (json['port'] as num?)?.toInt() ?? 445,
        share: json['share'] as String? ?? '',
        remoteRoot: json['remoteRoot'] as String? ?? 'NoraMusic',
        username: json['username'] as String? ?? '',
        domain: json['domain'] as String? ?? '',
        autoBackup: json['autoBackup'] as bool? ?? false,
        requireCharging: json['requireCharging'] as bool? ?? true,
        requireUnmetered: json['requireUnmetered'] as bool? ?? true,
      );
}

final class NasBackupState {
  const NasBackupState({
    this.config = const NasBackupConfig(),
    this.status = NasBackupStatus.unconfigured,
    this.filesTotal = 0,
    this.filesDone = 0,
    this.bytesTotal = 0,
    this.bytesDone = 0,
    this.currentFile,
    this.lastSuccessAt,
    this.lastError,
  });

  final NasBackupConfig config;
  final NasBackupStatus status;
  final int filesTotal;
  final int filesDone;
  final int bytesTotal;
  final int bytesDone;
  final String? currentFile;
  final DateTime? lastSuccessAt;
  final String? lastError;

  double? get progress => bytesTotal <= 0 ? null : bytesDone / bytesTotal;

  NasBackupState copyWith({
    NasBackupConfig? config,
    NasBackupStatus? status,
    int? filesTotal,
    int? filesDone,
    int? bytesTotal,
    int? bytesDone,
    String? currentFile,
    DateTime? lastSuccessAt,
    String? lastError,
    bool clearCurrentFile = false,
    bool clearError = false,
  }) => NasBackupState(
    config: config ?? this.config,
    status: status ?? this.status,
    filesTotal: filesTotal ?? this.filesTotal,
    filesDone: filesDone ?? this.filesDone,
    bytesTotal: bytesTotal ?? this.bytesTotal,
    bytesDone: bytesDone ?? this.bytesDone,
    currentFile: clearCurrentFile ? null : (currentFile ?? this.currentFile),
    lastSuccessAt: lastSuccessAt ?? this.lastSuccessAt,
    lastError: clearError ? null : (lastError ?? this.lastError),
  );
}

abstract interface class NasStorageClient {
  Future<void> testConnection();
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
    share: config.share.trim(),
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
  Future<void> testConnection() async {
    final value = await pool;
    await value.listDirectory('');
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
        config.share.trim().isEmpty ||
        splitRemotePath(config.remoteRoot).isEmpty) {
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
    await client.testConnection();
    final remoteManifest = await _readManifest();
    final scanned = await _scan(root, check);
    final files = scanned.where((file) {
      final item = remoteManifest[file.relativePath(root)];
      return !manifestEntryMatches(
        item,
        sizeBytes: file.size,
        modifiedAt: file.modified,
        sha256: file.sha256,
      );
    }).toList();
    final bytes = files.fold<int>(0, (sum, file) => sum + file.size);
    onProgress(NasBackupProgress(files.length, 0, bytes, 0, null));
    final configRoot = splitRemotePath(remoteRoot).join('/');
    final base = joinRemotePath(configRoot, 'files');
    await client.ensureDirectory(base);
    var doneFiles = 0;
    var doneBytes = 0;
    for (final file in files) {
      check();
      final relative = file.relativePath(root);
      final remote = joinRemotePath(base, relative.replaceAll('\\', '/'));
      await client.ensureDirectory(parentRemotePath(remote));
      final temp = '$remote.part';
      onProgress(
        NasBackupProgress(files.length, doneFiles, bytes, doneBytes, relative),
      );
      await client.upload(
        temp,
        file.openRead(),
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
    final tempManifest = '$manifestPath.part';
    await client.writeBytes(tempManifest, utf8.encode(jsonEncode(manifest)));
    await client.rename(tempManifest, manifestPath);
    return NasBackupResult(files.length, bytes);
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
      }.contains(extension))
        continue;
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
  const NasBackupResult(this.files, this.bytes);
  final int files;
  final int bytes;
}

bool manifestEntryMatches(
  Map<String, dynamic>? entry, {
  required int sizeBytes,
  required DateTime modifiedAt,
  required String sha256,
}) =>
    entry?['sizeBytes'] == sizeBytes &&
    entry?['modifiedAt'] == modifiedAt.toUtc().toIso8601String() &&
    entry?['sha256'] == sha256;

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

  Future<void> testDraft(NasBackupConfig config, String password) async {
    NasBackupRepository.validateConfig(config);
    state = state.copyWith(status: NasBackupStatus.testing, clearError: true);
    final client = SmbNasStorageClient(config, password);
    try {
      await client.testConnection();
      state = state.copyWith(status: NasBackupStatus.completed);
    } catch (error) {
      final text = nasFailureText(error);
      await repository.saveFailure(text);
      state = state.copyWith(status: NasBackupStatus.failed, lastError: text);
      rethrow;
    } finally {
      await client.disconnect();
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
      await repository.saveSuccess(DateTime.now());
      state = state.copyWith(
        status: NasBackupStatus.completed,
        filesTotal: result.files,
        filesDone: result.files,
        bytesTotal: result.bytes,
        bytesDone: result.bytes,
        lastSuccessAt: DateTime.now().toUtc(),
        clearCurrentFile: true,
      );
    } catch (error) {
      final text = nasFailureText(error);
      await repository.saveFailure(text);
      state = state.copyWith(status: NasBackupStatus.failed, lastError: text);
      rethrow;
    } finally {
      call.finish();
      _call = null;
      await client?.disconnect();
    }
  }

  void cancel() => _call?.cancel();
}
