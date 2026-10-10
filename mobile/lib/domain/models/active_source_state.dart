import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';

/// 激活音源生命周期阶段：空闲、初始化中、切换中、就绪、失败。
enum ActiveSourcePhase { idle, initializing, switching, ready, failed }

/// 当前激活音源的运行时状态。
///
/// 这是运行时真相，不是数据库投影：数据库里的 `ready` 只证明上一代次
/// 握手成功，进程重启或回收后必须重新握手才能再次对外声明能力。
/// 除 [ActiveSourcePhase.ready] 外，[capabilities] 恒为空。
final class ActiveSourceState {
  /// 内部全字段构造，状态迁移方法据此生成下一个不可变实例。
  const ActiveSourceState._({
    required this.phase,
    required this.runtimeGeneration,
    required this.capabilities,
    required this.automaticRecoveryAttempts,
    this.scriptId,
    this.scriptSha256,
    this.error,
    this.readyAt,
  });

  /// 无激活脚本。
  const ActiveSourceState.idle()
    : this._(
        phase: ActiveSourcePhase.idle,
        runtimeGeneration: 0,
        capabilities: const {},
        automaticRecoveryAttempts: 0,
      );

  /// 进程死亡或回收后最多自动恢复一次；再次崩溃进入 failed 等用户重试，
  /// 避免崩溃循环。
  static const int maxAutomaticRecoveries = 1;

  final ActiveSourcePhase phase;
  final SourceScriptId? scriptId;
  final String? scriptSha256;
  final int runtimeGeneration;
  final Map<SourceCode, SourceCapability> capabilities;
  final AppError? error;
  final DateTime? readyAt;

  /// 本代次已用掉的自动恢复次数。
  final int automaticRecoveryAttempts;

  /// 当前音源是否已就绪可对外解析。
  bool get isReady => phase == ActiveSourcePhase.ready;

  /// 切换中对外暴露 initializing/switching，不暴露旧进程的能力。
  bool get isTransitioning =>
      phase == ActiveSourcePhase.initializing ||
      phase == ActiveSourcePhase.switching;

  /// 当前声明支持的平台集合（就绪时非空，其余阶段为空）。
  Set<SourceCode> get platforms => capabilities.keys.toSet();

  /// 就绪且该平台声明支持指定动作时返回 true。
  bool supports(SourceCode platform, String action) =>
      isReady && (capabilities[platform]?.actions.contains(action) ?? false);

  /// 就绪且该平台声明支持指定音质时返回 true。
  bool supportsQuality(SourceCode platform, String quality) =>
      isReady && (capabilities[platform]?.qualities.contains(quality) ?? false);

  /// 无激活脚本时的解析失败。
  AppError noActiveSourceError() => const AppError(
    code: ErrorCodes.noActiveSource,
    message: '没有激活的音源脚本',
    kind: AppErrorKind.unsupported,
    retryable: false,
  );

  /// 首次激活候选脚本：进入 initializing、递增代次并清空旧能力；
  /// 已在初始化/切换中时抛出状态异常，避免并发激活。
  ActiveSourceState beginActivation({
    required SourceScriptId scriptId,
    required String scriptSha256,
  }) {
    if (phase == ActiveSourcePhase.initializing ||
        phase == ActiveSourcePhase.switching) {
      throw StateError('Activation is already in progress');
    }
    return ActiveSourceState._(
      phase: ActiveSourcePhase.initializing,
      scriptId: scriptId,
      scriptSha256: scriptSha256,
      runtimeGeneration: runtimeGeneration + 1,
      capabilities: const {},
      automaticRecoveryAttempts: 0,
      error: null,
      readyAt: null,
    );
  }

  /// 从已就绪状态切到候选脚本。候选成功后才提交激活偏好；
  /// 失败时恢复原源需要重新加载握手。
  ActiveSourceState beginSwitch({
    required SourceScriptId scriptId,
    required String scriptSha256,
  }) {
    if (phase != ActiveSourcePhase.ready) {
      throw StateError('Switching requires a ready source');
    }
    return ActiveSourceState._(
      phase: ActiveSourcePhase.switching,
      scriptId: scriptId,
      scriptSha256: scriptSha256,
      runtimeGeneration: runtimeGeneration + 1,
      capabilities: const {},
      automaticRecoveryAttempts: 0,
      error: null,
      readyAt: null,
    );
  }

  /// 握手成功。只接受与当前代次同一个脚本的结果。
  ActiveSourceState handshakeSucceeded({
    required Map<SourceCode, SourceCapability> capabilities,
    required DateTime at,
  }) {
    _requireTransition('handshakeSucceeded');
    if (capabilities.isEmpty) {
      throw StateError('A ready source must declare capabilities');
    }
    if (!at.isUtc) {
      throw FormatException('readyAt must be UTC');
    }
    return ActiveSourceState._(
      phase: ActiveSourcePhase.ready,
      scriptId: scriptId,
      scriptSha256: scriptSha256,
      runtimeGeneration: runtimeGeneration,
      capabilities: Map.unmodifiable(capabilities),
      automaticRecoveryAttempts: automaticRecoveryAttempts,
      readyAt: at,
    );
  }

  /// 握手失败：保留脚本引用与错误，不丢弃导入记录。
  ActiveSourceState handshakeFailed({required AppError error}) {
    _requireTransition('handshakeFailed');
    return ActiveSourceState._(
      phase: ActiveSourcePhase.failed,
      scriptId: scriptId,
      scriptSha256: scriptSha256,
      runtimeGeneration: runtimeGeneration,
      capabilities: const {},
      automaticRecoveryAttempts: automaticRecoveryAttempts,
      error: error,
    );
  }

  /// Binder death / 进程回收：标 `SourceCrashed`、清能力并递增代次。
  /// 递增代次后，旧进程的结果不能再复活旧源。
  ActiveSourceState runtimeCrashed({required String reason}) {
    if (phase == ActiveSourcePhase.idle) {
      throw StateError('No runtime to crash');
    }
    return ActiveSourceState._(
      phase: ActiveSourcePhase.failed,
      scriptId: scriptId,
      scriptSha256: scriptSha256,
      runtimeGeneration: runtimeGeneration + 1,
      capabilities: const {},
      automaticRecoveryAttempts: automaticRecoveryAttempts,
      error: AppError(
        code: ErrorCodes.sourceCrashed,
        message: '音源运行时进程已终止',
        kind: AppErrorKind.player,
        retryable: true,
        cause: reason,
        fieldErrors: {'generation': '$runtimeGeneration'},
      ),
    );
  }

  /// 崩溃后的自动恢复。返回 null 表示已用尽自动恢复次数，
  /// 必须等用户显式重试，不能循环重绑。
  ActiveSourceState? attemptAutomaticRecovery() {
    if (phase != ActiveSourcePhase.failed) return null;
    if (automaticRecoveryAttempts >= maxAutomaticRecoveries) return null;
    final currentScript = scriptId;
    final currentHash = scriptSha256;
    if (currentScript == null || currentHash == null) return null;
    return ActiveSourceState._(
      phase: ActiveSourcePhase.initializing,
      scriptId: currentScript,
      scriptSha256: currentHash,
      runtimeGeneration: runtimeGeneration + 1,
      capabilities: const {},
      automaticRecoveryAttempts: automaticRecoveryAttempts + 1,
      error: null,
    );
  }

  /// 用户显式重试：重新握手，自动恢复额度重新开始计。
  ActiveSourceState userRetry() {
    if (phase != ActiveSourcePhase.failed) {
      throw StateError('Only a failed source can be retried by the user');
    }
    final currentScript = scriptId;
    final currentHash = scriptSha256;
    if (currentScript == null || currentHash == null) {
      throw StateError('A failed source without a script cannot be retried');
    }
    return ActiveSourceState._(
      phase: ActiveSourcePhase.initializing,
      scriptId: currentScript,
      scriptSha256: currentHash,
      runtimeGeneration: runtimeGeneration + 1,
      capabilities: const {},
      automaticRecoveryAttempts: 0,
      error: null,
    );
  }

  /// 停用/删除脚本：撤销代次，回到无激活脚本。代次继续递增，
  /// 保证已发出的旧请求全部失效。
  ActiveSourceState deactivate() {
    if (phase == ActiveSourcePhase.idle) return this;
    return ActiveSourceState._(
      phase: ActiveSourcePhase.idle,
      runtimeGeneration: runtimeGeneration + 1,
      capabilities: const {},
      automaticRecoveryAttempts: 0,
      error: null,
    );
  }

  /// 进程重启后从数据库恢复：不把旧 READY 当当前能力。
  ActiveSourceState demotedForProcessRestart() {
    if (phase == ActiveSourcePhase.idle) return this;
    return ActiveSourceState._(
      phase: ActiveSourcePhase.failed,
      scriptId: scriptId,
      scriptSha256: scriptSha256,
      runtimeGeneration: runtimeGeneration + 1,
      capabilities: const {},
      automaticRecoveryAttempts: 0,
      error: const AppError(
        code: ErrorCodes.sourceInitFailed,
        message: '进程重启后需要重新握手',
        kind: AppErrorKind.unknown,
        retryable: true,
      ),
    );
  }

  /// 结果是否属于当前代次与当前脚本。旧请求即使成功也不能覆盖新状态。
  bool acceptsResultFrom({
    required SourceScriptId resultScriptId,
    required String resultScriptSha256,
    required int resultGeneration,
  }) =>
      scriptId == resultScriptId &&
      scriptSha256 == resultScriptSha256 &&
      runtimeGeneration == resultGeneration;

  /// 断言当前处于迁移阶段（initializing/switching），否则按 [operation] 抛出状态异常。
  void _requireTransition(String operation) {
    if (!isTransitioning) {
      throw StateError(
        '$operation requires an initializing or switching source '
        '(current phase: ${phase.name})',
      );
    }
  }

  /// 输出含阶段、代次、脚本 ID 与支持平台数的简要文本。
  @override
  String toString() =>
      'ActiveSourceState(${phase.name}, gen=$runtimeGeneration, '
      'script=${scriptId?.value}, platforms=${platforms.length})';
}
