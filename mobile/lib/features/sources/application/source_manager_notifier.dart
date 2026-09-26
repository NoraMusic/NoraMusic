import 'dart:async';

import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/source_record_store.dart';
import 'package:noramusic/domain/services/lx_runtime_gateway.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';
import 'package:noramusic/domain/services/runtime_request_registry.dart';
import 'package:noramusic/domain/services/source_handshake_parser.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/sources/application/source_manager_state.dart';

/// 音源导入、激活与解析编排。
///
/// 只依赖 domain 抽象（记录仓库、运行时传输、导入器、握手解析器、单调时钟），
/// 因此可用假实现完整单测，不触碰平台通道或数据库。核心不变量：
///
/// - 激活、导入、停用、替换互斥，重复点击在 [SourceManagerState.busy] 期间被忽略；
/// - 每个跨进程结果都按 `scriptId + hash + 代次` 结算，切源或崩溃后的旧结果一律丢弃；
/// - 崩溃后最多自动恢复一次（[ActiveSourceState.maxAutomaticRecoveries]），
///   再次崩溃进入 `failed` 等用户显式重试，避免崩溃循环；
/// - 数据库 `ready` 只是投影，进程重启由 [SourceRecordStore.demoteStaleReady] 降级。
final class SourceManagerNotifier implements ActiveSourceRuntime {
  SourceManagerNotifier({
    required this.recordStore,
    required this.gateway,
    required this.importer,
    this.onlineSource,
    required this.fileStore,
    this.handshakeParser = const SourceHandshakeParser(),
    MonotonicClock? clock,
  }) : clock = clock ?? StopwatchMonotonicClock(),
       registry = RuntimeRequestRegistry(),
       gate = RuntimeConcurrencyGate();

  final SourceRecordStore recordStore;
  final LxRuntimeGateway gateway;
  final SourceImporter importer;
  final OnlineScriptSource? onlineSource;
  final ScriptFileStore fileStore;
  final SourceHandshakeParser handshakeParser;
  final MonotonicClock clock;
  final RuntimeRequestRegistry registry;
  final RuntimeConcurrencyGate gate;

  SourceManagerState _state = const SourceManagerState();
  StreamSubscription<RuntimeEvent>? _events;
  bool _disposed = false;
  CancellationSignal? _onlineCancellation;
  int _requestSeq = 0;

  SourceManagerState get state => _state;

  /// [ActiveSourceRuntime] 暴露的当前激活态。
  @override
  ActiveSourceState get active => _state.active;

  /// 由 Riverpod Notifier 转发的状态写入钩子。
  void Function(SourceManagerState)? onState;

  void _emit(SourceManagerState next) {
    _state = next;
    if (!_disposed) onState?.call(next);
  }

  /// 订阅原生事件并开始首次加载。幂等：重复调用不会重复订阅。
  Future<void> start() async {
    _events ??= gateway.events.listen(_onRuntimeEvent);
    await refresh();
  }

  void dispose() {
    _disposed = true;
    _onlineCancellation?.cancel();
    _events?.cancel();
    _events = null;
    registry.invalidateAll();
    gate.reset();
  }

  /// 重新读取记录列表。启动时先把上一进程遗留的 `ready` 降级。
  Future<void> refresh() async {
    _emit(_state.copyWith(loading: true, clearImportError: true));
    try {
      await recordStore.demoteStaleReady();
      final records = await recordStore.loadAll();
      _emit(_state.copyWith(records: records, loading: false));
    } catch (_) {
      _emit(_state.copyWith(loading: false));
    }
  }

  // ---- 导入 ----

  /// 选择并导入脚本。用户取消选择返回 null，不改变状态。
  Future<SourceImportResult?> importScript() async {
    if (_state.busy) return null;
    _emit(_state.copyWith(busy: true, clearImportError: true));
    try {
      final result = await importer.pickAndImport();
      if (result == null) return null;
      final records = await recordStore.loadAll();
      _emit(
        _state.copyWith(
          records: records,
          busy: false,
          pendingReplacement:
              result.status == SourceImportStatus.needsConfirmation
              ? result
              : null,
          clearPendingReplacement:
              result.status != SourceImportStatus.needsConfirmation,
          importError: result.isSuccess ? null : result.error,
          clearImportError: result.isSuccess,
        ),
      );
      return result;
    } finally {
      if (_state.busy) _emit(_state.copyWith(busy: false));
    }
  }

  Future<SourceImportResult?> importFromUrl(Uri uri) async {
    if (_state.busy || _disposed) return null;
    _emit(_state.copyWith(busy: true, clearImportError: true));
    final cancellation = _onlineCancellation = CancellationSignal();
    try {
      final picked = await onlineSource!.fetch(uri, cancellation: cancellation);
      if (_disposed || cancellation.isCancelled) return null;
      final result = await importer.import(
        picked,
        importType: SourceImportType.url,
      );
      if (_disposed) return null;
      final records = await recordStore.loadAll();
      _emit(
        _state.copyWith(
          records: records,
          pendingReplacement:
              result.status == SourceImportStatus.needsConfirmation
              ? result
              : null,
          clearPendingReplacement:
              result.status != SourceImportStatus.needsConfirmation,
          importError: result.error,
          clearImportError: result.error == null,
        ),
      );
      return result;
    } on SourceException catch (error) {
      if (!_disposed) _emit(_state.copyWith(importError: error.error));
      return null;
    } catch (_) {
      if (!_disposed) {
        _emit(
          _state.copyWith(
            importError: const AppError(
              code: ErrorCodes.sourceImportRejected,
              message: '在线导入失败，请检查网络后重试',
              kind: AppErrorKind.network,
              retryable: true,
            ),
          ),
        );
      }
      return null;
    } finally {
      cancellation.cancel();
      _onlineCancellation = null;
      if (!_disposed) _emit(_state.copyWith(busy: false));
    }
  }

  /// 用户确认同名替换：提交新记录、删除旧记录与旧文件。
  Future<void> confirmPendingReplacement() async {
    final pending = _state.pendingReplacement;
    if (pending == null || _state.busy) return;
    final draft = pending.draft;
    final conflict = pending.conflict;
    final fileName = pending.pendingFileName;
    if (draft == null || conflict == null || fileName == null) {
      _emit(_state.copyWith(clearPendingReplacement: true));
      return;
    }
    _emit(_state.copyWith(busy: true));
    try {
      await importer.confirmReplacement(
        draft: draft,
        pendingFileName: fileName,
        conflict: conflict,
      );
      final records = await recordStore.loadAll();
      _emit(
        _state.copyWith(
          records: records,
          busy: false,
          clearPendingReplacement: true,
        ),
      );
    } catch (e) {
      _emit(
        _state.copyWith(
          busy: false,
          clearPendingReplacement: true,
          importError: _toAppError(e, '替换音源失败'),
        ),
      );
    }
  }

  /// 用户取消替换：删除暂存文件，保留旧记录。
  Future<void> cancelPendingReplacement() async {
    final pending = _state.pendingReplacement;
    if (pending == null || _state.busy) return;
    final fileName = pending.pendingFileName;
    _emit(_state.copyWith(busy: true));
    try {
      if (fileName != null) await importer.cancelReplacement(fileName);
    } finally {
      _emit(_state.copyWith(busy: false, clearPendingReplacement: true));
    }
  }

  /// 删除记录并清理其脚本文件。删除激活中的脚本会先停用运行时。
  Future<void> deleteRecord(SourceRecord record) async {
    if (_state.busy) return;
    _emit(_state.copyWith(busy: true));
    try {
      final isActive = _state.active.scriptId == record.id;
      if (isActive) {
        await _disposeRuntime(DisposeReason.scriptRemoved);
        _emit(_state.copyWith(active: _state.active.deactivate()));
      }
      await recordStore.delete(record.id);
      await fileStore.delete(record.scriptFileName);
      final records = await recordStore.loadAll();
      _emit(_state.copyWith(records: records, busy: false));
    } catch (e) {
      _emit(
        _state.copyWith(busy: false, importError: _toAppError(e, '删除音源失败')),
      );
    }
  }

  // ---- 激活 / 停用 / 重试 ----

  /// 激活一个已导入脚本：加载并握手，成功后把 `ready` 投影写回数据库。
  Future<void> activate(SourceRecord record) async {
    if (_state.busy || _state.isTransitioning) return;
    final pending = _state.active.phase == ActiveSourcePhase.ready
        ? _state.active.beginSwitch(
            scriptId: record.id,
            scriptSha256: record.scriptSha256,
          )
        : _state.active.beginActivation(
            scriptId: record.id,
            scriptSha256: record.scriptSha256,
          );
    _emit(
      _state.copyWith(
        busy: true,
        active: pending,
        handshakeDiagnostics: const [],
      ),
    );
    await _runHandshake(pending, record);
  }

  /// 用户显式重试失败的激活：重新握手，自动恢复额度重新计。
  Future<void> retry() async {
    if (_state.busy || _state.active.phase != ActiveSourcePhase.failed) return;
    final scriptId = _state.active.scriptId;
    if (scriptId == null) return;
    final record = await recordStore.byId(scriptId);
    if (record == null) return;
    final pending = _state.active.userRetry();
    _emit(
      _state.copyWith(
        busy: true,
        active: pending,
        handshakeDiagnostics: const [],
      ),
    );
    await _runHandshake(pending, record);
  }

  /// 停用当前激活源：释放运行时并撤销代次。
  Future<void> deactivate() async {
    if (_state.busy || _state.active.phase == ActiveSourcePhase.idle) return;
    _emit(_state.copyWith(busy: true));
    try {
      await _disposeRuntime(DisposeReason.userDeactivated);
      final generation = _state.active.runtimeGeneration;
      registry.invalidateGeneration(generation);
      _emit(_state.copyWith(active: _state.active.deactivate(), busy: false));
    } catch (e) {
      _emit(
        _state.copyWith(busy: false, importError: _toAppError(e, '停用音源失败')),
      );
    }
  }

  Future<void> _runHandshake(
    ActiveSourceState pending,
    SourceRecord record,
  ) async {
    final generation = pending.runtimeGeneration;
    try {
      final fileRef = await fileStore.absolutePath(record.scriptFileName);
      final sources = await gateway.loadScript(
        LoadScriptCommand(
          runtimeGeneration: generation,
          scriptId: record.id,
          scriptSha256: record.scriptSha256,
          scriptFileReference: fileRef,
        ),
      );
      // 迟到的旧代次结果不得覆盖新状态。
      if (!_acceptsGeneration(pending)) {
        return;
      }
      final SourceHandshake handshake;
      try {
        handshake = handshakeParser.parse(sources);
      } on SourceException catch (e) {
        await _failActivation(pending, e.error, record);
        return;
      }
      final readyAt = DateTime.now().toUtc();
      final ready = pending.handshakeSucceeded(
        capabilities: handshake.capabilities,
        at: readyAt,
      );
      _emit(
        _state.copyWith(
          active: ready,
          busy: false,
          handshakeDiagnostics: handshake.diagnostics,
          clearImportError: true,
        ),
      );
      await _persistReady(record, ready, readyAt);
    } on SourceException catch (e) {
      if (_acceptsGeneration(pending)) {
        await _failActivation(pending, e.error, record);
      } else {
        _emit(_state.copyWith(busy: false));
      }
    } catch (e) {
      if (_acceptsGeneration(pending)) {
        await _failActivation(pending, _toAppError(e, '激活音源失败'), record);
      } else {
        _emit(_state.copyWith(busy: false));
      }
    }
  }

  Future<void> _failActivation(
    ActiveSourceState pending,
    AppError error,
    SourceRecord record,
  ) async {
    _emit(
      _state.copyWith(
        active: pending.handshakeFailed(error: error),
        busy: false,
      ),
    );
    final failed = record.copyWith(
      runtimeStatus: SourceRuntimeStatus.failed,
      capabilities: const {},
      runtimeGeneration: pending.runtimeGeneration,
      error: error,
      lastCheckedAt: DateTime.now().toUtc(),
    );
    await _safeUpsert(failed);
    await _reloadRecords();
  }

  Future<void> _persistReady(
    SourceRecord record,
    ActiveSourceState ready,
    DateTime readyAt,
  ) async {
    final projected = record.copyWith(
      runtimeStatus: SourceRuntimeStatus.ready,
      capabilities: ready.capabilities,
      runtimeGeneration: ready.runtimeGeneration,
      activatedAt: readyAt,
      lastCheckedAt: readyAt,
      clearError: true,
    );
    await _safeUpsert(projected);
    await _reloadRecords();
  }

  Future<void> _safeUpsert(SourceRecord record) async {
    try {
      await recordStore.upsert(record);
    } catch (_) {
      // 投影写入失败不影响运行时真相；下次 refresh 会重新对齐。
    }
  }

  Future<void> _reloadRecords() async {
    try {
      final records = await recordStore.loadAll();
      if (!_disposed) _emit(_state.copyWith(records: records));
    } catch (_) {}
  }

  Future<void> _disposeRuntime(DisposeReason reason) async {
    final generation = _state.active.runtimeGeneration;
    try {
      await gateway.disposeRuntime(
        DisposeRuntimeCommand(runtimeGeneration: generation, reason: reason),
      );
    } catch (_) {
      // 释放失败由原生 watchdog 兜底，不阻断上层状态推进。
    }
  }

  bool _acceptsGeneration(ActiveSourceState pending) =>
      !_disposed &&
      _state.active.scriptId == pending.scriptId &&
      _state.active.scriptSha256 == pending.scriptSha256 &&
      _state.active.runtimeGeneration == pending.runtimeGeneration;

  // ---- 解析 musicUrl（05c 的 TrackResolver 建立在此之上）----

  /// 解析一首歌的可播放 URL。带代次登记、并发闸门与预算兜底；
  /// 平台或音质不被激活源支持时立即失败，不发起跨进程请求。
  @override
  Future<ResolvedUrlEnvelope> resolveMusicUrl({
    required SourceCode platform,
    required String quality,
    required Map<String, Object?> musicInfo,
  }) async {
    final active = _state.active;
    if (!active.isReady) {
      throw SourceException(active.noActiveSourceError());
    }
    if (!active.supports(platform, RuntimeProtocol.actionMusicUrl)) {
      throw SourceException(
        AppError(
          code: ErrorCodes.sourceInitFailed,
          message: '激活音源不支持平台 ${platform.value}',
          kind: AppErrorKind.unsupported,
          retryable: false,
        ),
      );
    }
    final scriptId = active.scriptId!;
    final sha = active.scriptSha256!;
    final generation = active.runtimeGeneration;
    final requestId = 'host-${++_requestSeq}';

    if (!gate.tryAcquireResolution(requestId)) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.rateLimited,
          message: '解析并发已满，请稍后重试',
          kind: AppErrorKind.network,
          retryable: true,
        ),
      );
    }
    registry.register(
      RuntimeRequestToken(
        requestId: requestId,
        channel: RuntimeRequestChannel.host,
        scriptId: scriptId,
        scriptSha256: sha,
        runtimeGeneration: generation,
      ),
    );
    _emit(_state.copyWith(resolvingCount: registry.pendingHostCount));
    final deadline = RuntimeBudget.startMusicUrl(clock);
    try {
      final envelope = await gateway.requestMusicUrl(
        RequestMusicUrlCommand(
          runtimeGeneration: generation,
          requestId: requestId,
          platform: platform,
          quality: quality,
          musicInfo: musicInfo,
          remainingBudgetMs: deadline.remainingBudgetMs,
        ),
      );
      final settlement = registry.settle(
        channel: RuntimeRequestChannel.host,
        requestId: requestId,
        scriptId: scriptId,
        scriptSha256: sha,
        runtimeGeneration: generation,
      );
      if (settlement.mustDiscard) {
        // 代次已变（切源或崩溃）：迟到结果无效。
        throw const SourceException(
          AppError(
            code: ErrorCodes.sourceCrashed,
            message: '解析结果已失效（运行时已切换或崩溃）',
            kind: AppErrorKind.conflict,
            retryable: true,
          ),
        );
      }
      return envelope;
    } finally {
      registry.cancel(requestId, RuntimeRequestChannel.host);
      gate.releaseResolution(requestId);
      if (!_disposed) {
        _emit(_state.copyWith(resolvingCount: registry.pendingHostCount));
      }
    }
  }

  // ---- 原生事件 ----

  void _onRuntimeEvent(RuntimeEvent event) {
    if (_disposed) return;
    switch (event) {
      case RuntimeCrashEvent(:final reason, :final runtimeGeneration):
        _handleCrash(runtimeGeneration, reason);
      case RuntimeLogEvent():
        // 脱敏日志不进状态机；如需诊断可另行接入日志 sink。
        break;
      default:
        break;
    }
  }

  void _handleCrash(int crashedGeneration, String reason) {
    final active = _state.active;
    if (active.phase == ActiveSourcePhase.idle) return;
    if (crashedGeneration != active.runtimeGeneration) return;

    // 拒绝本代次全部在途请求，清计数。
    registry.invalidateGeneration(crashedGeneration);
    gate.reset();
    final crashed = active.runtimeCrashed(reason: reason);
    _emit(_state.copyWith(active: crashed, busy: false, resolvingCount: 0));
    _persistCrashProjection(crashed);

    // 最多自动恢复一次；用尽后停在 failed 等用户重试。
    final recovery = crashed.attemptAutomaticRecovery();
    if (recovery == null) return;
    final scriptId = recovery.scriptId;
    if (scriptId == null) return;
    if (_state.busy) return;
    unawaited(_autoRecover(recovery, scriptId));
  }

  Future<void> _autoRecover(
    ActiveSourceState recovery,
    SourceScriptId scriptId,
  ) async {
    final record = await recordStore.byId(scriptId);
    if (record == null || _disposed) return;
    _emit(_state.copyWith(busy: true, active: recovery));
    await _runHandshake(recovery, record);
  }

  Future<void> _persistCrashProjection(ActiveSourceState crashed) async {
    final scriptId = crashed.scriptId;
    if (scriptId == null) return;
    final record = await recordStore.byId(scriptId);
    if (record == null) return;
    final error = crashed.error;
    if (error == null) return;
    await _safeUpsert(
      record.copyWith(
        runtimeStatus: SourceRuntimeStatus.failed,
        capabilities: const {},
        runtimeGeneration: crashed.runtimeGeneration,
        error: error,
        lastCheckedAt: DateTime.now().toUtc(),
      ),
    );
    await _reloadRecords();
  }

  AppError _toAppError(Object e, String fallbackMessage) {
    if (e is SourceException) return e.error;
    if (e is AppError) return e;
    return AppError(
      code: ErrorCodes.sourceInitFailed,
      message: fallbackMessage,
      kind: AppErrorKind.unknown,
      retryable: true,
      cause: e.toString(),
    );
  }
}
