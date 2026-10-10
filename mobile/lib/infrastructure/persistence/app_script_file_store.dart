import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// [ScriptFileStore] 的应用私有目录实现。
///
/// 写入先落 `.tmp` 再重算 sha256 复核，一致后原子改名为正式文件，避免半截
/// 文件被当作有效脚本。文件名用导入哈希，天然唯一且与幂等判定一致。
/// 落库的是相对名 `sources/<sha256>.js`；:lx_runtime 同 UID，用
/// [absolutePath] 给出的绝对路径即可直接打开。
final class AppScriptFileStore implements ScriptFileStore {
  AppScriptFileStore({Directory? baseDir}) : _injectedBase = baseDir;

  static const _subdir = 'sources';

  final Directory? _injectedBase;
  Directory? _resolvedBase;

  /// 优先用注入的 baseDir（单测），否则解析应用支持目录并缓存结果，
  /// 避免每次文件操作都重复调用 path_provider。
  Future<Directory> _base() async {
    final injected = _injectedBase;
    if (injected != null) return injected;
    return _resolvedBase ??= await getApplicationSupportDirectory();
  }

  /// 写入脚本字节并返回私有目录下相对名；哈希复核失败即删除临时文件并拒绝。
  @override
  Future<String> write(Uint8List bytes, String expectedSha256) async {
    final base = await _base();
    final dir = Directory(p.join(base.path, _subdir));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final expected = expectedSha256.toLowerCase();
    final relative = '$_subdir/$expected.js';
    final target = File(p.join(dir.path, '$expected.js'));
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    final actual = sha256.convert(await tmp.readAsBytes()).toString();
    if (actual != expected) {
      await _deleteQuietly(tmp);
      throw const SourceException(
        AppError(
          code: ErrorCodes.sourceImportRejected,
          message: '脚本落盘后哈希复核不一致',
          kind: AppErrorKind.storage,
          retryable: true,
        ),
      );
    }
    await tmp.rename(target.path);
    return relative;
  }

  /// 按相对名删除脚本文件，失败静默忽略。
  @override
  Future<void> delete(String relativeName) async {
    final base = await _base();
    await _deleteQuietly(File(p.join(base.path, relativeName)));
  }

  /// 相对名转宿主私有目录绝对路径，供运行时桥接直接打开。
  @override
  Future<String> absolutePath(String relativeName) async {
    final base = await _base();
    return p.join(base.path, relativeName);
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // 清理孤儿文件失败不阻断主流程；下次导入会覆盖同名文件。
    }
  }
}
