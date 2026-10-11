import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/services/source_importer.dart';

/// 音源管理页的可见状态。
///
/// [records] 是数据库投影，[active] 是运行时真相。二者刻意分离：数据库里的
/// `ready` 只证明上一代次握手成功，进程重启或回收后必须重新握手，[active]
/// 才代表当前能否解析。除 [ActiveSourcePhase.ready] 外能力恒为空。
final class SourceManagerState {
  /// 初始状态：空记录列表、空闲激活态，供首次加载前展示。
  const SourceManagerState({
    this.records = const [],
    this.active = const ActiveSourceState.idle(),
    this.loading = false,
    this.busy = false,
    this.pendingReplacement,
    this.importError,
    this.handshakeDiagnostics = const [],
    this.resolvingCount = 0,
  });

  /// 数据库中的音源记录投影列表。
  final List<SourceRecord> records;
  /// 当前进程运行时的真实激活状态。
  final ActiveSourceState active;

  /// 首次加载 / 刷新列表。
  final bool loading;

  /// 有激活、导入、停用或替换在途，用于抑制重复点击。
  final bool busy;

  /// 同名不同哈希、等待用户确认替换的暂存结果。
  final SourceImportResult? pendingReplacement;

  /// 最近一次导入 / 替换 / 激活流程产生的可展示错误。
  final AppError? importError;
  /// 最近一次握手的诊断信息（警告、能力说明等）。
  final List<String> handshakeDiagnostics;

  /// 当前在途的宿主解析数量，供 UI 显示忙闲。
  final int resolvingCount;

  /// 当前音源是否已完成握手、可发起解析。
  bool get isReady => active.isReady;
  /// 是否处于激活 / 切换 / 自动恢复等过渡态。
  bool get isTransitioning => active.isTransitioning;

  /// 返回替换指定字段的新状态；`clear*` 标志用于显式清空可空字段。
  SourceManagerState copyWith({
    List<SourceRecord>? records,
    ActiveSourceState? active,
    bool? loading,
    bool? busy,
    SourceImportResult? pendingReplacement,
    bool clearPendingReplacement = false,
    AppError? importError,
    bool clearImportError = false,
    List<String>? handshakeDiagnostics,
    int? resolvingCount,
  }) => SourceManagerState(
    records: records ?? this.records,
    active: active ?? this.active,
    loading: loading ?? this.loading,
    busy: busy ?? this.busy,
    pendingReplacement: clearPendingReplacement
        ? null
        : (pendingReplacement ?? this.pendingReplacement),
    importError: clearImportError ? null : (importError ?? this.importError),
    handshakeDiagnostics:
        handshakeDiagnostics ?? this.handshakeDiagnostics,
    resolvingCount: resolvingCount ?? this.resolvingCount,
  );
}
