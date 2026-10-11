import 'package:noramusic/domain/models/source_record.dart';

/// 导入额度与幂等判定的四种结论。
enum SourceImportOutcome {
  /// 同哈希脚本已存在，幂等返回原记录，不占额度、不重复执行。
  existingSameHash,

  /// 新脚本，额度足够，直接新建记录。
  added,

  /// 显示名相同但哈希不同：新建 UUID，替换需用户确认，
  /// 旧文件保留到新记录提交成功。
  replaceCandidate,

  /// 已有 20 条且不是同哈希，不再新增。
  quotaExceeded,
}

/// 一次导入判定的完整结论，携带同哈希命中的记录与同名冲突记录。
final class SourceImportDecision {
  /// 创建判定结论；仅由 [SourceImportQuota.decide] 构造。
  const SourceImportDecision._(this.outcome, this.existing, this.conflict);

  final SourceImportOutcome outcome;

  /// 同哈希命中的原记录。
  final SourceRecord? existing;

  /// 同名不同哈希的记录，替换前必须保留其文件。
  final SourceRecord? conflict;

  /// 该结论是否会新增记录并占用额度。
  bool get consumesQuota =>
      outcome == SourceImportOutcome.added ||
      outcome == SourceImportOutcome.replaceCandidate;

  /// 该结论是否需要用户确认替换同名脚本。
  bool get requiresUserConfirmation =>
      outcome == SourceImportOutcome.replaceCandidate;
}

/// 导入额度与幂等判定。
///
/// 同哈希判定必须在额度判定之前：已经存满 20 条时，重新导入已有脚本
/// 仍然幂等成功，不因为额度而被拒绝。
final class SourceImportQuota {
  /// 创建额度判定器（无状态，可复用）。
  const SourceImportQuota();

  /// 音源脚本记录总数上限。
  static const int maxRecords = 20;

  /// 按「同哈希 -> 额度 -> 同名冲突」的顺序判定导入结论；
  /// 同哈希命中优先于额度拒绝，保证满额时重复导入仍幂等成功。
  SourceImportDecision decide({
    required Iterable<SourceRecord> existing,
    required String scriptSha256,
    required String displayName,
  }) {
    final records = existing.toList(growable: false);
    for (final record in records) {
      if (record.scriptSha256 == scriptSha256) {
        return SourceImportDecision._(
          SourceImportOutcome.existingSameHash,
          record,
          null,
        );
      }
    }
    if (records.length >= maxRecords) {
      return const SourceImportDecision._(
        SourceImportOutcome.quotaExceeded,
        null,
        null,
      );
    }
    final SourceRecord? conflict = _findByName(records, displayName);
    return SourceImportDecision._(
      conflict == null
          ? SourceImportOutcome.added
          : SourceImportOutcome.replaceCandidate,
      null,
      conflict,
    );
  }

  /// 19 条时还能再导入一条；20 条时只剩同哈希幂等。
  int remainingSlots(int existingCount) {
    final remaining = maxRecords - existingCount;
    return remaining < 0 ? 0 : remaining;
  }

  static SourceRecord? _findByName(
    List<SourceRecord> records,
    String displayName,
  ) {
    for (final record in records) {
      if (record.displayName == displayName) return record;
    }
    return null;
  }
}
