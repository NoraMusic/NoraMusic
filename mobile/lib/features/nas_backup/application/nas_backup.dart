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

/// NAS 备份任务的运行状态，覆盖从未配置到执行结果的完整生命周期。
enum NasBackupStatus {
  unconfigured,
  idle,
  testing,
  waiting,
  running,
  completed,
  failed,
}

/// NAS 连接检查结果；permissionDenied 表示会话可用但目标目录缺少写权限。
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

  /// 绑定 WorkManager 可接受的最小执行周期与界面展示文案。
  const NasBackupInterval(this.duration, this.label);

  final Duration duration;
  final String label;

  /// 反序列化周期选项；未知或损坏的取值回退为每 6 小时。
  static NasBackupInterval fromJson(Object? value) {
    if (value is String) {
      for (final interval in values) {
        if (interval.name == value || interval.label == value) return interval;
      }
    }
    return everySixHours;
  }
}

/// NAS 备份的连接与调度配置；整体以 JSON 持久化，密码单独存放于安全存储。
final class NasBackupConfig {
  /// 构造备份配置；host 为空即视为未配置。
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

  /// 用户为这条 NAS 连接自起的显示标题。
  final String share;

  /// 实际从服务器选定的 SMB 共享名，备份以此为写入根。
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

  /// 实际连接的共享名：优先取目录选择器选定的远端共享，未选择时回退到标题字段（兼容旧配置）。
  String get effectiveShare =>
      remoteShare.trim().isNotEmpty ? remoteShare.trim() : share.trim();

  /// 主机与共享齐备才算配置完成，页面操作与后台调度都以此为前提。
  bool get configured => host.trim().isNotEmpty && effectiveShare.isNotEmpty;

  /// 返回替换了指定字段的副本，未传字段保持原值。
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

  /// 序列化为可写入本地设置存储的 JSON；不包含密码。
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

  /// 从 JSON 恢复配置；缺失字段取默认值，保证旧版本数据仍可读取。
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

/// 读取每天备份时间的时/分字段；非法取值回退默认并夹取到合法范围。
int _readTimePart(Object? value, int fallback, int max) {
  final parsed = value is num ? value.toInt() : fallback;
  return parsed.clamp(0, max).toInt();
}

/// 计算“每天”周期首次备份的延迟：设定时间已过则顺延到次日同一时刻。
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

/// NAS 备份页面的不可变状态快照：配置、备份进度、上次结果与连接检查信息。
final class NasBackupState {
  /// 构造初始状态；默认未配置、无进度、连接状态未知。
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

  /// 按字节计算的总体进度；扫描尚未完成（总字节为 0）时返回 null，界面据此显示“正在扫描”。
  double? get progress => bytesTotal <= 0 ? null : bytesDone / bytesTotal;

  /// 派生新状态；clear* 标志用于显式把可空字段置空，规避 ?? 语义无法传 null 的问题。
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

/// NAS 存储传输抽象：备份流程只依赖这些能力，便于日后接入 SMB 之外的协议实现。
abstract interface class NasStorageClient {
  /// 建立会话并验证可访问；传入 remoteRoot 时额外验证目录可创建且可写。
  Future<void> testConnection({String? remoteRoot});
  /// 判断远端路径是否存在。
  Future<bool> exists(String remotePath);
  /// 删除远端文件。
  Future<void> delete(String remotePath);
  /// 读取远端文件字节；路径不存在时返回 null。
  Future<List<int>?> readBytes(String remotePath);
  /// 逐级创建远端目录，目录已存在视为成功。
  Future<void> ensureDirectory(String path);
  /// 以流方式上传内容；length 为预期总字节，onProgress 回调累计已发送字节。
  Future<void> upload(
    String remotePath,
    Stream<List<int>> source, {
    required int length,
    required void Function(int sent) onProgress,
  });
  /// 一次性写入小文件（如清单），整体替换目标内容。
  Future<void> writeBytes(String remotePath, List<int> bytes);
  /// 远端重命名，用于把 .part 临时文件原子提交为最终路径。
  Future<void> rename(String from, String to);
  /// 断开并释放连接资源。
  Future<void> disconnect();
}

/// 基于 dart_smb2 连接池的 SMB 客户端实现。
final class SmbNasStorageClient implements NasStorageClient {
  /// 密码不写入配置 JSON，由调用方从安全存储读出后传入。
  SmbNasStorageClient(this.config, this.password);

  final NasBackupConfig config;
  final String password;
  Smb2Pool? _pool;

  /// 懒建 SMB 连接池；启用签名与加密封印以兼容要求安全会话的 NAS，单 worker 避免乱序写入。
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

  /// 连接后列目录验证读权限，再写入并删除探针文件验证目标目录的写权限。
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
          // 写入成功但删除被拒时，仍向上抛出，让调用方得到明确的权限错误。
          rethrow;
        }
      }
    }
  }

  /// 查询远端路径是否存在。
  @override
  Future<bool> exists(String remotePath) async =>
      (await pool).exists(remotePath);

  /// 存在时才删除，避免部分 NAS 对不存在的路径报错。
  @override
  Future<void> delete(String remotePath) async {
    final value = await pool;
    if (await value.exists(remotePath)) await value.deleteFile(remotePath);
  }

  /// 读取远端文件内容；路径不存在时返回 null 而不是抛错。
  @override
  Future<List<int>?> readBytes(String remotePath) async {
    final value = await pool;
    if (!await value.exists(remotePath)) return null;
    return value.readFile(remotePath);
  }

  /// 逐级 mkdir；失败时用 stat 区分“目录已存在”与“路径不可用”两种情况。
  @override
  Future<void> ensureDirectory(String path) async {
    final value = await pool;
    var current = '';
    for (final segment in splitRemotePath(path)) {
      current = current.isEmpty ? segment : '$current/$segment';
      try {
        await value.mkdir(current);
      } catch (_) {
        // mkdir 有意做成幂等；下方的 stat 用来区分已存在的目录与不可用的路径。
        final stat = await value.stat(current);
        if (!stat.isDirectory) rethrow;
      }
    }
  }

  /// 流式上传并在每个分块后回调累计字节；结束时校验发送量与预期一致，防止截断。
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

  /// 小文件整体写入（如清单）；writeFile 直接替换目标内容。
  @override
  Future<void> writeBytes(String remotePath, List<int> bytes) async {
    await (await pool).writeFile(remotePath, Uint8List.fromList(bytes));
  }

  /// 重命名远端文件，用于把 .part 临时文件提交为最终路径。
  @override
  Future<void> rename(String from, String to) =>
      pool.then((value) => value.rename(from, to));

  /// 先置空连接池再断开，保证断开后再次访问会建立全新会话。
  @override
  Future<void> disconnect() async {
    final value = _pool;
    _pool = null;
    await value?.disconnect();
  }

  /// 列出指定路径下的子目录名，按名称不区分大小写排序，供目录浏览器使用。
  Future<List<String>> listDirectories(String path) async {
    final entries = await (await pool).listDirectory(path);
    return entries
        .where((entry) => entry.isDirectory)
        .map((entry) => entry.name)
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }
}

/// 拼接 host:port 端点；非默认端口时给 IPv6 地址补方括号，避免冒号歧义。
String _smbEndpoint(String host, int port) {
  if (port == 445) return host;
  if (host.contains(':') && !host.startsWith('[')) return '[$host]:$port';
  return '$host:$port';
}

/// NAS 备份配置的持久化仓库：配置与运行结果存本地设置，密码单独存设备安全存储。
final class NasBackupRepository {
  /// 依赖库持久化与密钥存储构造。
  NasBackupRepository(this.persistence, this.secrets);

  final LibraryPersistence persistence;
  final SecretStore secrets;
  /// 配置 JSON 在本地设置存储中的键。
  static const configKey = 'nas-backup-config';
  /// 运行结果（上次成功/失败）在本地设置存储中的键。
  static const runtimeKey = 'nas-backup-runtime';
  /// 密码在安全存储中的键；不随配置 JSON 落盘。
  static const secretKey = 'nas-backup-password';

  /// 读取配置；数据缺失或损坏时回退为默认未配置，而不是抛错。
  NasBackupConfig readConfig() {
    final value = persistence.read(configKey);
    if (value == null) return const NasBackupConfig();
    try {
      return NasBackupConfig.fromJson(value);
    } catch (_) {
      return const NasBackupConfig();
    }
  }

  /// 校验后先写配置再存密码；任一失败都向上抛出，不留下半完成状态。
  Future<void> saveConfig(NasBackupConfig config, String password) async {
    validateConfig(config);
    await persistence.writeConfirmed(configKey, config.toJson());
    await secrets.write(secretKey, password);
  }

  /// 读取已保存的 NAS 密码；从未保存过时返回空字符串。
  Future<String> password() async => await secrets.read(secretKey) ?? '';

  /// 上次备份成功的 UTC 时间；无记录时返回 null。
  DateTime? lastSuccess() {
    final raw = persistence.read(runtimeKey)?['lastSuccessAt'];
    return raw is String ? DateTime.tryParse(raw)?.toUtc() : null;
  }

  /// 上次失败的错误文案；无记录时返回 null。
  String? lastError() => persistence.read(runtimeKey)?['lastError'] as String?;

  /// 记录成功时间并清空历史错误。
  Future<void> saveSuccess(DateTime value) => persistence.write(runtimeKey, {
    'lastSuccessAt': value.toUtc().toIso8601String(),
    'lastError': null,
  });

  /// 记录失败文案，同时保留此前的成功时间。
  Future<void> saveFailure(String error) => persistence.write(runtimeKey, {
    'lastSuccessAt': lastSuccess()?.toUtc().toIso8601String(),
    'lastError': error,
  });

  /// 主机不能含空白或路径分隔符、端口需在合法范围、共享名必填；这些输入会直接参与 SMB 端点拼接。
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

/// 把 SMB 异常翻译成统一的错误码文案（认证/权限/磁盘满/超时/断网），其它错误走通用映射。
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

/// 增量备份编排器：扫描本地下载目录，对照远端清单决定上传/跳过/保留旧版，
/// 每个文件先传 .part 临时路径再重命名提交，避免半成品被当作正式备份。
final class NasBackupRunner {
  /// directories 提供本地目录来源，client 负责远端传输，remoteRoot 为备份根。
  NasBackupRunner({
    required this.directories,
    required this.client,
    required this.remoteRoot,
  });

  final LocalAudioDirectories directories;
  final NasStorageClient client;
  final String remoteRoot;

  /// 执行一次备份。onProgress 汇报文件与字节进度；check 在每步之间调用，
  /// 用于取消检测；上传前复核本地文件未变化，保证备份内容与源一致。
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
    // 用户选定的目录就是备份根，不在其下再嵌套新的目录。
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
        // 远端是与本地不同的版本：先保留旧文件再上传本地版本，避免静默覆盖。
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
          // 清理尽力而为；下次任务会使用新的唯一临时路径。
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
    // 用 writeBytes 原地替换清单：部分 NAS 实现不支持 rename 覆盖已存在的
    // SMB 文件，若走重命名会让本已成功的备份误报 LOCAL_OPERATION_FAILED。
    await client.writeBytes(manifestPath, utf8.encode(jsonEncode(manifest)));
    return NasBackupResult(
      files.length,
      bytes,
      skippedExisting,
      versionedExisting,
    );
  }

  /// 上传前把远端旧版本重命名为 `*.backup-<时间戳>`；同名冲突时追加序号，保证不覆盖。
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

  /// 读取并解析远端清单为 relativePath -> 条目 的映射；缺失或损坏时按空清单处理，触发全量重传。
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

  /// 递归扫描下载目录中受支持的音频/歌词文件并计算 sha256；
  /// 跳过 .part/.tag- 临时文件，并在哈希后复核 stat，丢弃扫描期间被改动的文件，
  /// 避免把播放缓存写入过程中的半成品传上 NAS。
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

  /// 分块计算文件 sha256；每块之间执行 check，让大文件哈希过程也能响应取消。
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

/// 扫描阶段确定的单个本地备份候选文件。
final class _LocalBackupFile {
  _LocalBackupFile(this.file, this.size, this.modified, this.sha256);
  final File file;
  final int size;
  final DateTime modified;
  final String sha256;
  String get path => file.path;
  /// 相对备份根的 POSIX 风格路径（统一用 / 分隔），同时作为清单索引键。
  String relativePath(Directory root) =>
      p.relative(path, from: root.path).replaceAll('\\', '/');
}

/// 备份进度快照：文件与字节的完成量，以及当前正在上传的文件相对路径。
final class NasBackupProgress {
  /// 由 run() 在扫描完成与上传各阶段构造。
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

/// 一次备份的汇总结果：实际上传数、字节数、跳过的远端已有文件数与被保留的旧版本数。
final class NasBackupResult {
  /// skippedExisting/versionedExisting 为 0 时保持默认，兼容旧调用。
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

/// 生成 backup-YYYYMMDD-HHmmss 风格时间戳片段，用于旧版本备份文件名。
String _backupStamp(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}'
    '${value.month.toString().padLeft(2, '0')}'
    '${value.day.toString().padLeft(2, '0')}-'
    '${value.hour.toString().padLeft(2, '0')}'
    '${value.minute.toString().padLeft(2, '0')}'
    '${value.second.toString().padLeft(2, '0')}';

/// 清单条目与本地文件的体积、修改时间、sha256 全部一致时才视为无需重传。
bool manifestEntryMatches(
  Map<String, dynamic>? entry, {
  required int sizeBytes,
  required DateTime modifiedAt,
  required String sha256,
}) =>
    entry?['sizeBytes'] == sizeBytes &&
    entry?['modifiedAt'] == modifiedAt.toUtc().toIso8601String() &&
    entry?['sha256'] == sha256;

/// 单个文件相对远端现状的处理决策：上传 / 跳过 / 保留远端旧版后重新上传。
enum NasRemoteFileAction { upload, skip, version }

/// 依据远端存在性与清单条目决定该文件的备份动作。
NasRemoteFileAction planRemoteFileAction({
  required bool remoteExists,
  required Map<String, dynamic>? manifestEntry,
  required int sizeBytes,
  required DateTime modifiedAt,
  required String sha256,
}) {
  if (!remoteExists) return NasRemoteFileAction.upload;
  // 无清单条目的远端文件可能出自旧版本客户端：保留并跳过，
  // 避免首次索引运行时把它重复上传一份。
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

/// 拼接两个远端路径并规范化多余的分隔符。
String joinRemotePath(String first, String second) =>
    [...splitRemotePath(first), ...splitRemotePath(second)].join('/');

/// 返回远端文件的父目录；文件位于共享根时返回空串。
String parentRemotePath(String path) {
  final parts = splitRemotePath(path);
  return parts.length <= 1 ? '' : parts.sublist(0, parts.length - 1).join('/');
}

/// 把远端路径规范化为分段列表；拒绝 .、.. 与控制字符，防止路径穿越到共享之外。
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

/// NAS 配置与运行结果持久化仓库 provider。
final nasBackupRepositoryProvider = Provider<NasBackupRepository>(
  (ref) => NasBackupRepository(
    ref.watch(libraryPersistenceProvider),
    const DeviceSecretStore(),
  ),
);

/// NAS 备份页面状态与全部操作的入口 provider。
final nasBackupProvider = NotifierProvider<NasBackupController, NasBackupState>(
  NasBackupController.new,
);

/// NAS 备份控制器：保存配置、测试连接、浏览共享/目录、执行与取消前台备份，
/// 并把进度实时映射回 NasBackupState 供页面渲染。
class NasBackupController extends Notifier<NasBackupState> {
  /// 当前前台备份的调用句柄，用于取消并防止超时误伤。
  ServiceCall? _call;

  /// 配置与密码的持久化仓库。
  NasBackupRepository get repository => ref.read(nasBackupRepositoryProvider);

  /// 启动时从磁盘恢复配置与上次备份结果，据此决定初始状态。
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

  /// 保存配置并立即重新同步 WorkManager 周期任务。
  Future<void> save(NasBackupConfig config, String password) async {
    await repository.saveConfig(config, password);
    await syncNasBackupSchedule(config);
    state = state.copyWith(
      config: config,
      status: NasBackupStatus.idle,
      clearError: true,
    );
  }

  /// 用已保存的配置与安全存储中的密码做一次连接检查。
  Future<void> testConnection() async {
    await testDraft(state.config, await repository.password());
  }

  /// 列出服务器上可见的磁盘共享（过滤隐藏共享），供目录选择器第一步使用。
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

  /// 浏览指定共享下的子目录；使用临时客户端，用完立即断开避免连接池泄漏。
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

  /// 浏览只依赖主机与端口，因此校验比完整配置宽松（不要求共享名）。
  void _validateServerDraft(NasBackupConfig config) {
    if (config.host.contains(RegExp(r'[\s\\/]')) ||
        config.host.trim().isEmpty ||
        config.port < 1 ||
        config.port > 65535) {
      throw const ServiceFailure('INVALID_NAS_CONFIG');
    }
  }

  /// 测试界面草稿配置（含未保存密码）并把结果写回连接状态；
  /// 权限拒绝与一般断连分开报告，便于页面提示"已连接但目录不可写"。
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
        // SMB 会话清理失败不应把已成功的连接检查改判为错误。
      }
    }
  }

  /// 前台手动备份：全程更新进度状态，成功后写回本地历史，失败时记录文案并上抛。
  /// 超时放宽到 12 小时，因为大曲库的首次全量上传本身可能远超常规请求时长。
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
        // NAS 操作已成功完成，本地历史写入失败不应把成功的远端备份改判为错误。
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
        // 断开连接尽力而为，备份结果此时已经确定。
      }
    }
  }

  /// 取消进行中的备份：通过 ServiceCall 让 runner 在下一次 check 时中断。
  void cancel() => _call?.cancel();
}
