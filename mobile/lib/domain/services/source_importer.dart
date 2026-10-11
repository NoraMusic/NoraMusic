import 'dart:math';
import 'dart:typed_data';

import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/source_record_store.dart';
import 'package:noramusic/domain/services/source_import_quota.dart';
import 'package:noramusic/domain/services/source_script_validator.dart';

/// 用户选中的脚本原始字节与文件名。字节已按上限流式读取完毕。
final class PickedScript {
  /// 以文件名与原始字节创建一次脚本选择结果。
  const PickedScript({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;
}

/// 文件选择抽象。实现负责流式读取并在超过上限时立即中止，
/// 不把 9 MB 一次性读进内存再判断。未选择返回 null。
abstract interface class ScriptFileSource {
  /// 让用户选择一个脚本文件；用户取消时返回 null。
  Future<PickedScript?> pick();
}

/// 在线脚本下载抽象：按 URI 拉取原始字节，全程受取消信号控制。
abstract interface class OnlineScriptSource {
  /// 下载 [uri] 指向的脚本；取消时依据 [cancellation] 中止。
  Future<PickedScript> fetch(
    Uri uri, {
    required CancellationSignal cancellation,
  });
}

/// 私有目录脚本文件存取抽象。实现写后必须重算 sha256 校验一致，
/// 文件名是宿主生成的相对名，不沿用作者路径。
abstract interface class ScriptFileStore {
  /// 写入并复核哈希，成功返回落库用的相对文件名。
  Future<String> write(Uint8List bytes, String expectedSha256);

  /// 删除已落盘的脚本文件（清理孤儿文件或取消替换时使用）。
  Future<void> delete(String relativeName);

  /// 供运行时加载用的绝对路径（同 UID 的 :lx_runtime 可直接打开）。
  Future<String> absolutePath(String relativeName);
}

/// 导入编排的对外状态。
enum SourceImportStatus {
  /// 新记录已提交落库。
  imported,
  /// 同哈希幂等命中已有记录。
  existingSameHash,
  /// 同名不同哈希，等待用户确认替换。
  needsConfirmation,
  /// 校验、额度或落盘失败被拒绝。
  rejected,
}

/// 一次导入的结果。`needsConfirmation` 表示同名不同哈希，替换需用户确认；
/// 此时新文件已落盘但尚未提交为新记录，旧记录与旧文件保留。
final class SourceImportResult {
  const SourceImportResult._({
    required this.status,
    this.record,
    this.error,
    this.conflict,
    this.pendingFileName,
    this.draft,
  });

  final SourceImportStatus status;
  final SourceRecord? record;
  final AppError? error;

  /// 同名冲突的旧记录（needsConfirmation 时非空）。
  final SourceRecord? conflict;

  /// 待确认替换时已落盘的新文件相对名；用户取消时由调用方删除。
  final String? pendingFileName;

  /// 待确认替换时的草稿，供 [SourceImporter.confirmReplacement] 复用。
  final SourceImportDraft? draft;

  /// 是否导入成功（含同哈希幂等命中已有记录）。
  bool get isSuccess =>
      status == SourceImportStatus.imported ||
      status == SourceImportStatus.existingSameHash;
}

/// 导入编排：选择 -> 校验 -> 额度/幂等判定 -> 落盘复核 -> 持久化。
///
/// 纯逻辑，依赖抽象的文件源、文件存储、校验器、额度与记录仓库，
/// 因此可用假实现完整单测，不依赖平台选择器。任何一步失败都必须
/// 清理已写入的孤儿文件，绝不留下“落盘成功但记录缺失”的脏状态。
final class SourceImporter {
  /// 创建导入编排器；校验器与额度判定无状态可复用，随机源默认取安全随机。
  SourceImporter({
    required this.fileSource,
    required this.fileStore,
    required this.recordStore,
    this.validator = const SourceScriptValidator(),
    this.quota = const SourceImportQuota(),
    Random? random,
  }) : _random = random ?? Random.secure();

  final ScriptFileSource fileSource;
  final ScriptFileStore fileStore;
  final SourceRecordStore recordStore;
  final SourceScriptValidator validator;
  final SourceImportQuota quota;
  final Random _random;

  /// 执行一次“选择并导入”。用户取消选择返回 null。
  Future<SourceImportResult?> pickAndImport() async {
    final PickedScript? picked;
    try {
      picked = await fileSource.pick();
    } on SourceException catch (e) {
      return SourceImportResult._(
        status: SourceImportStatus.rejected,
        error: e.error,
      );
    }
    if (picked == null) return null;
    return import(picked);
  }

  /// 导入一份已选脚本：校验 -> 额度/幂等判定 -> 按结论落盘、暂存或拒绝。
  /// 校验失败返回 rejected 结果而不是抛异常，便于页面直接展示。
  Future<SourceImportResult> import(
    PickedScript picked, {
    SourceImportType importType = SourceImportType.localFile,
  }) async {
    final SourceImportDraft draft;
    try {
      draft = validator.validate(
        bytes: picked.bytes,
        pickedFileName: picked.fileName,
        importType: importType,
      );
    } on SourceException catch (e) {
      return SourceImportResult._(
        status: SourceImportStatus.rejected,
        error: e.error,
      );
    }

    final existing = await recordStore.loadAll();
    final decision = quota.decide(
      existing: existing,
      scriptSha256: draft.scriptSha256,
      displayName: draft.displayName,
    );

    switch (decision.outcome) {
      case SourceImportOutcome.existingSameHash:
        // 幂等：不重复落盘、不占额度。
        return SourceImportResult._(
          status: SourceImportStatus.existingSameHash,
          record: decision.existing,
        );
      case SourceImportOutcome.quotaExceeded:
        return SourceImportResult._(
          status: SourceImportStatus.rejected,
          error: const AppError(
            code: ErrorCodes.sourceQuotaExceeded,
            message: '音源脚本已达 20 条上限',
            kind: AppErrorKind.conflict,
            retryable: false,
          ),
        );
      case SourceImportOutcome.added:
        return _commitNew(draft, picked.bytes);
      case SourceImportOutcome.replaceCandidate:
        return _stageReplacement(draft, picked.bytes, decision.conflict);
    }
  }

  /// 新增路径：生成 ID -> 落盘复核哈希 -> 写记录；记录写入失败时删除
  /// 已落盘的孤儿文件，绝不留下"落盘成功但记录缺失"的脏状态。
  Future<SourceImportResult> _commitNew(
    SourceImportDraft draft,
    Uint8List bytes,
  ) async {
    final id = _newScriptId();
    final String fileName;
    try {
      fileName = await fileStore.write(bytes, draft.scriptSha256);
    } on SourceException catch (e) {
      return SourceImportResult._(
        status: SourceImportStatus.rejected,
        error: e.error,
      );
    }
    final record = draft.toRecord(
      id: id,
      scriptFileName: fileName,
      importedAt: DateTime.now().toUtc(),
    );
    try {
      await recordStore.upsert(record);
    } catch (_) {
      // 记录写入失败：删除孤儿文件，保持一致性。
      await fileStore.delete(fileName);
      rethrow;
    }
    return SourceImportResult._(
      status: SourceImportStatus.imported,
      record: record,
    );
  }

  /// 同名不同哈希：先把新文件落盘并暂存，等用户确认后再提交/清理。
  /// 旧记录与旧文件在确认成功前一律保留。
  Future<SourceImportResult> _stageReplacement(
    SourceImportDraft draft,
    Uint8List bytes,
    SourceRecord? conflict,
  ) async {
    final String fileName;
    try {
      fileName = await fileStore.write(bytes, draft.scriptSha256);
    } on SourceException catch (e) {
      return SourceImportResult._(
        status: SourceImportStatus.rejected,
        error: e.error,
      );
    }
    return SourceImportResult._(
      status: SourceImportStatus.needsConfirmation,
      conflict: conflict,
      pendingFileName: fileName,
      draft: draft,
    );
  }

  /// 用户确认替换：提交新记录并删除旧记录与其文件。
  Future<SourceRecord> confirmReplacement({
    required SourceImportDraft draft,
    required String pendingFileName,
    required SourceRecord conflict,
  }) async {
    final record = draft.toRecord(
      id: _newScriptId(),
      scriptFileName: pendingFileName,
      importedAt: DateTime.now().toUtc(),
    );
    await recordStore.upsert(record);
    await recordStore.delete(conflict.id);
    await fileStore.delete(conflict.scriptFileName);
    return record;
  }

  /// 用户取消替换：删除暂存的新文件，保留旧记录。
  Future<void> cancelReplacement(String pendingFileName) =>
      fileStore.delete(pendingFileName);

  /// 生成 v4 UUID 作为新脚本 ID。
  SourceScriptId _newScriptId() => SourceScriptId(_uuidV4());

  /// 基于注入随机源拼装 v4 UUID；按规范置版本位与变体位。
  String _uuidV4() {
    final b = List<int>.generate(16, (_) => _random.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String hex(int v) => v.toRadixString(16).padLeft(2, '0');
    final s = b.map(hex).join();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-'
        '${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
  }
}
