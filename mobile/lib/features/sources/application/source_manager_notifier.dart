import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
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
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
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
  /// 依赖注入构造：未注入诊断服务或时钟时自建默认实现；
  /// `_ownsDiagnostics` 标记自建实例，dispose 时只释放自有的诊断服务。
  SourceManagerNotifier({
    required this.recordStore,
    required this.gateway,
    required this.importer,
    this.onlineSource,
    required this.fileStore,
    this.loadSelection,
    this.saveSelection,
    this.loadDismissedUpdates,
    this.saveDismissedUpdates,
    this.handshakeParser = const SourceHandshakeParser(),
    this.serializeResolutions = false,
    SourceDiagnosticsService? diagnostics,
    MonotonicClock? clock,
  }) : diagnostics = diagnostics ?? SourceDiagnosticsService(),
       _ownsDiagnostics = diagnostics == null,
       clock = clock ?? StopwatchMonotonicClock(),
       registry = RuntimeRequestRegistry(),
       gate = RuntimeConcurrencyGate();

  final SourceRecordStore recordStore;
  final LxRuntimeGateway gateway;
  final SourceImporter importer;
  final OnlineScriptSource? onlineSource;
  final ScriptFileStore fileStore;
  final Future<Map<String, dynamic>?> Function()? loadSelection;
  final Future<void> Function(Map<String, dynamic>)? saveSelection;
  final Future<Map<String, dynamic>?> Function()? loadDismissedUpdates;
  final Future<void> Function(Map<String, dynamic>)? saveDismissedUpdates;
  final SourceHandshakeParser handshakeParser;
  final bool serializeResolutions;
  final MonotonicClock clock;
  final RuntimeRequestRegistry registry;
  final RuntimeConcurrencyGate gate;
  final SourceDiagnosticsService diagnostics;
  final bool _ownsDiagnostics;

  SourceManagerState _state = const SourceManagerState();
  StreamSubscription<RuntimeEvent>? _events;
  bool _disposed = false;
  CancellationSignal? _onlineCancellation;
  int _requestSeq = 0;
  Future<void>? _starting;
  Future<void>? _handshake;
  Future<void>? _runtimeRecovery;
  Future<void> _resolutionTail = Future<void>.value();
  ActiveSourceState? _recoveryFrom;
  int _sourceIntent = 0;
  int? _recoveryIntent;
  final Map<String, String> _dismissedUpdates = {};

  /// 当前可见状态快照。
  SourceManagerState get state => _state;

  /// [ActiveSourceRuntime] 暴露的当前激活态。
  @override
  ActiveSourceState get active => _state.active;

  /// 由 Riverpod Notifier 转发的状态写入钩子。
  void Function(SourceManagerState)? onState;

  /// 更新内部状态并转发给 [onState]；释放后不再外发，避免销毁后写树。
  void _emit(SourceManagerState next) {
    _state = next;
    if (!_disposed) onState?.call(next);
  }

  /// 订阅原生事件并开始首次加载。幂等：重复调用不会重复订阅。
  Future<void> start() => _starting ??= _start();

  /// 确保运行时已启动；若正处于激活 / 切换 / 恢复的过渡态，
  /// 等待在途的握手或恢复完成后再返回，供解析前调用。
  Future<void> ensureReady() async {
    await start();
    if (_state.active.isTransitioning) {
      await (_runtimeRecovery ?? _handshake);
    }
  }

  /// 首次加载：订阅原生事件、迁移历史选择、把上一代次的 `ready`
  /// 投影降级，然后自动激活上次成功选择的音源。每步 I/O 后都检查
  /// 是否已释放，防止销毁后继续写状态。
  Future<void> _start() async {
    if (_disposed) return;
    _events ??= gateway.events.listen(_onRuntimeEvent);
    _emit(_state.copyWith(loading: true));
    try {
      final saved = await loadSelection?.call().timeout(
        const Duration(seconds: 10),
      );
      if (_disposed) return;
      final savedDismissed = await loadDismissedUpdates?.call().timeout(
        const Duration(seconds: 10),
      );
      if (_disposed) return;
      _dismissedUpdates.clear();
      if (savedDismissed != null) {
        for (final entry in savedDismissed.entries) {
          final value = entry.value;
          if (value is String && value.isNotEmpty) {
            _dismissedUpdates[entry.key] = value;
          }
        }
      }
      final oldRecords = await recordStore.loadAll().timeout(
        const Duration(seconds: 10),
      );
      if (_disposed) return;
      // 只迁移此前成功激活过的选择，首次导入不自动选中。
      final previous = oldRecords.where((r) => r.activatedAt != null).toList()
        ..sort((a, b) => b.activatedAt!.compareTo(a.activatedAt!));
      final selectedId = saved == null
          ? previous.firstOrNull?.id.value
          : saved['id'] as String?;
      if (saved == null && previous.isNotEmpty) {
        await saveSelection?.call({
          'id': previous.first.id.value,
          'sha': previous.first.scriptSha256,
        });
      }
      await recordStore.demoteStaleReady().timeout(const Duration(seconds: 10));
      if (_disposed) return;
      final records = await recordStore.loadAll().timeout(
        const Duration(seconds: 10),
      );
      if (_disposed) return;
      _emit(_state.copyWith(records: records, loading: false));
      if (_state.active.phase != ActiveSourcePhase.idle) return;
      final selected = records
          .where(
            (r) =>
                r.id.value == selectedId &&
                (saved == null || r.scriptSha256 == saved['sha']),
          )
          .firstOrNull;
      if (selected != null) await activate(selected);
    } catch (error) {
      if (!_disposed) {
        _emit(
          _state.copyWith(
            loading: false,
            importError: _toAppError(error, '音源恢复失败，请重试'),
          ),
        );
      }
    }
  }

  /// 释放：取消订阅与在线下载、撤销全部在途请求代次；
  /// 调用后状态不再外发，重复调用无副作用。
  void dispose() {
    _disposed = true;
    _sourceIntent++;
    _onlineCancellation?.cancel();
    _events?.cancel();
    _events = null;
    registry.invalidateAll();
    gate.reset();
    if (_ownsDiagnostics) diagnostics.dispose();
  }

  /// 重新读取记录列表，不清除当前进程已经握手成功的 ready 投影。
  Future<void> refresh() async {
    _emit(_state.copyWith(loading: true, clearImportError: true));
    try {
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
    diagnostics.record('本地导入', '开始选择脚本');
    try {
      final result = await importer.pickAndImport();
      if (result == null) {
        diagnostics.record('本地导入', '已取消选择');
        return null;
      }
      _recordImport(result);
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
    } catch (error) {
      final failure = _toAppError(error, '脚本导入失败');
      diagnostics.record('本地导入', '导入失败', error: failure);
      _emit(_state.copyWith(importError: failure));
      return null;
    } finally {
      if (_state.busy) _emit(_state.copyWith(busy: false));
    }
  }

  /// 从 HTTPS 链接导入脚本：下载 -> 校验 -> 入库，全程分阶段写入诊断
  /// 日志并统计耗时；释放或取消后立即中止，不改变状态。
  Future<SourceImportResult?> importFromUrl(Uri uri) async {
    if (_state.busy || _disposed) return null;
    _emit(_state.copyWith(busy: true, clearImportError: true));
    final cancellation = _onlineCancellation = CancellationSignal();
    final elapsed = Stopwatch()..start();
    var stage = '在线下载';
    diagnostics.record(stage, '开始下载脚本');
    try {
      final picked = await onlineSource!.fetch(uri, cancellation: cancellation);
      if (_disposed || cancellation.isCancelled) return null;
      diagnostics.record(
        stage,
        '下载完成',
        elapsedMs: elapsed.elapsedMilliseconds,
        details: '文件大小：${picked.bytes.length} bytes',
      );
      stage = '脚本校验与导入';
      diagnostics.record(stage, '开始校验并保存脚本');
      final result = await importer.import(
        picked,
        importType: SourceImportType.url,
      );
      if (_disposed) return null;
      _recordImport(result);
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
      diagnostics.record(
        stage,
        '导入失败',
        error: error.error,
        elapsedMs: elapsed.elapsedMilliseconds,
      );
      if (!_disposed) _emit(_state.copyWith(importError: error.error));
      return null;
    } catch (error) {
      diagnostics.record(
        stage,
        '导入失败',
        error: _toAppError(error, '在线导入失败'),
        elapsedMs: elapsed.elapsedMilliseconds,
      );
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

  /// 把导入结果的四种状态统一转写为一条诊断日志。
  void _recordImport(SourceImportResult result) {
    diagnostics.record(
      '脚本校验与导入',
      switch (result.status) {
        SourceImportStatus.imported => '脚本校验通过，已导入',
        SourceImportStatus.existingSameHash => '相同脚本已存在',
        SourceImportStatus.needsConfirmation => '同名脚本待确认替换',
        SourceImportStatus.rejected => '脚本导入被拒绝',
      },
      scriptId: result.record?.id.value ?? result.conflict?.id.value,
      error: result.error,
    );
  }

  /// 提交同名替换。升级或替换当前音源时，接着激活新记录。
  Future<SourceRecord?> confirmPendingReplacement(
    SourceImportResult pending, {
    bool activateReplacement = false,
  }) async {
    if (_disposed || _state.busy || pending != _state.pendingReplacement) {
      return null;
    }
    final draft = pending.draft;
    final conflict = pending.conflict;
    final fileName = pending.pendingFileName;
    if (draft == null || conflict == null || fileName == null) {
      _emit(_state.copyWith(clearPendingReplacement: true));
      return null;
    }
    final shouldActivate =
        activateReplacement || _state.active.scriptId == conflict.id;
    _emit(_state.copyWith(busy: true, clearImportError: true));
    try {
      final replacement = await importer.confirmReplacement(
        draft: draft,
        pendingFileName: fileName,
        conflict: conflict,
      );
      if (_disposed) return null;
      diagnostics.record('脚本替换', '替换完成', scriptId: replacement.id.value);
      final nextNotices = Map<SourceScriptId, SourceUpdateNotice>.of(
        _state.updateNotices,
      )..remove(conflict.id);
      if (_dismissedUpdates.remove(conflict.id.value) != null) {
        unawaited(_persistDismissedUpdates());
      }
      final next = _state.copyWith(
        records: [
          replacement,
          ..._state.records.where((record) => record.id != conflict.id),
        ],
        clearPendingReplacement: true,
        updateNotices: Map.unmodifiable(nextNotices),
      );
      if (shouldActivate) {
        await _activate(replacement, next);
        if (_state.active.scriptId == replacement.id &&
            _state.isTransitioning) {
          await _runtimeRecovery;
        }
      } else {
        _emit(next.copyWith(busy: false));
      }
      return replacement;
    } catch (e) {
      final error = _toAppError(e, '替换音源失败');
      diagnostics.record(
        '脚本替换',
        '替换失败',
        scriptId: conflict.id.value,
        error: error,
      );
      _emit(
        _state.copyWith(
          busy: false,
          clearPendingReplacement: true,
          importError: error,
        ),
      );
      return null;
    }
  }

  /// 用户取消替换：删除暂存文件，保留旧记录。
  Future<void> cancelPendingReplacement(SourceImportResult pending) async {
    if (_disposed || _state.busy || pending != _state.pendingReplacement) {
      return;
    }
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
        _sourceIntent++;
        await saveSelection?.call({'id': null});
        await _disposeRuntime(DisposeReason.scriptRemoved);
        _emit(_state.copyWith(active: _state.active.deactivate()));
      }
      await recordStore.delete(record.id);
      await fileStore.delete(record.scriptFileName);
      final records = await recordStore.loadAll();
      final nextNotices = Map<SourceScriptId, SourceUpdateNotice>.of(
        _state.updateNotices,
      )..remove(record.id);
      if (_dismissedUpdates.remove(record.id.value) != null) {
        unawaited(_persistDismissedUpdates());
      }
      _emit(
        _state.copyWith(
          records: records,
          busy: false,
          updateNotices: Map.unmodifiable(nextNotices),
        ),
      );
    } catch (e) {
      _emit(
        _state.copyWith(busy: false, importError: _toAppError(e, '删除音源失败')),
      );
    }
  }

  // ---- 激活 / 停用 / 重试 ----

  /// 激活一个已导入脚本：加载并握手，成功后把 `ready` 投影写回数据库。
  Future<void> activate(SourceRecord record) async {
    if (_disposed || _state.loading || _state.busy || _state.isTransitioning) {
      return;
    }
    await _activate(record, _state);
  }

  /// 替换流程持有 busy 标记，可直接进入握手，不在两个操作之间解锁。
  Future<void> _activate(SourceRecord record, SourceManagerState next) async {
    _sourceIntent++;
    _runtimeRecovery = null;
    _recoveryFrom = null;
    registry.invalidateAll();
    // 提交替换期间若旧脚本开始自动恢复，新代次会使该恢复失效。
    final active = next.isTransitioning
        ? next.active.deactivate()
        : next.active;
    final pending = active.isReady
        ? active.beginSwitch(
            scriptId: record.id,
            scriptSha256: record.scriptSha256,
          )
        : active.beginActivation(
            scriptId: record.id,
            scriptSha256: record.scriptSha256,
          );
    _emit(
      next.copyWith(
        busy: true,
        active: pending,
        handshakeDiagnostics: const [],
      ),
    );
    await _runTrackedHandshake(pending, record);
  }

  /// 用户显式重试失败的激活：重新握手，自动恢复额度重新计。
  Future<void> retry() async {
    if (_state.busy || _state.active.phase != ActiveSourcePhase.failed) return;
    final original = _state.active;
    final scriptId = _state.active.scriptId;
    if (scriptId == null) return;
    final record = await recordStore.byId(scriptId);
    if (record == null || !_acceptsGeneration(original) || _state.busy) return;
    _sourceIntent++;
    _runtimeRecovery = null;
    _recoveryFrom = null;
    final pending = _state.active.userRetry();
    _emit(
      _state.copyWith(
        busy: true,
        active: pending,
        handshakeDiagnostics: const [],
      ),
    );
    await _runTrackedHandshake(pending, record);
  }

  /// 停用当前激活源：释放运行时并撤销代次。
  Future<void> deactivate() async {
    if (_state.active.phase == ActiveSourcePhase.idle ||
        (_state.busy &&
            !(_state.active.isTransitioning && _runtimeRecovery != null))) {
      return;
    }
    _sourceIntent++;
    final generation = _state.active.runtimeGeneration;
    final scriptId = _state.active.scriptId?.value;
    registry.invalidateGeneration(generation);
    _emit(_state.copyWith(busy: true, active: _state.active.deactivate()));
    try {
      await saveSelection?.call({'id': null});
      await _disposeRuntime(
        DisposeReason.userDeactivated,
        generation: generation,
      );
      _emit(_state.copyWith(busy: false));
      diagnostics.record(
        '停用',
        '音源已停用',
        scriptId: scriptId,
        generation: generation,
      );
    } catch (e) {
      _emit(
        _state.copyWith(busy: false, importError: _toAppError(e, '停用音源失败')),
      );
    }
  }

  /// 启动握手并登记到 [_handshake]，供 [ensureReady] 等待；
  /// 完成后仅在仍指向本次握手时才清空引用，避免误清新握手。
  Future<void> _runTrackedHandshake(
    ActiveSourceState pending,
    SourceRecord record, {
    RuntimeCall? call,
  }) {
    late final Future<void> handshake;
    handshake = _runHandshake(pending, record, call: call).whenComplete(() {
      if (identical(_handshake, handshake)) {
        _handshake = null;
      }
    });
    _handshake = handshake;
    return handshake;
  }

  /// 完整握手流程：加载脚本 -> 等待原生返回来源 -> 解析能力 ->
  /// 置 ready 并写回投影。每个跨进程步骤之后都校验代次，
  /// 迟到的旧代次结果一律丢弃，绝不覆盖新状态。
  Future<void> _runHandshake(
    ActiveSourceState pending,
    SourceRecord record, {
    RuntimeCall? call,
  }) async {
    final generation = pending.runtimeGeneration;
    final elapsed = Stopwatch()..start();
    diagnostics.record(
      '激活',
      '开始加载脚本并等待握手',
      scriptId: record.id.value,
      generation: generation,
      details: '名称：${record.displayName}\n版本：${record.scriptVersion}',
    );
    try {
      final path = fileStore.absolutePath(record.scriptFileName);
      final fileRef = await (call?.wait(path) ?? path);
      if (!_acceptsGeneration(pending) || !_state.active.isTransitioning) {
        return;
      }
      call?.check();
      final load = gateway
          .loadScript(
            LoadScriptCommand(
              runtimeGeneration: generation,
              scriptId: record.id,
              scriptSha256: record.scriptSha256,
              scriptFileReference: fileRef,
            ),
          )
          .timeout(const Duration(seconds: 20));
      final sources = await (call?.wait(load) ?? load);
      // 迟到的旧代次结果不得覆盖新状态。
      if (!_acceptsGeneration(pending) || !_state.active.isTransitioning) {
        return;
      }
      final SourceHandshake handshake;
      try {
        handshake = handshakeParser.parse(sources);
      } on SourceException catch (e) {
        await _failActivation(
          pending,
          e.error,
          record,
          elapsedMs: elapsed.elapsedMilliseconds,
        );
        return;
      }
      final readyAt = DateTime.now().toUtc();
      final ready = pending.handshakeSucceeded(
        capabilities: handshake.capabilities,
        at: readyAt,
      );
      diagnostics.record(
        '握手',
        '音源激活成功',
        scriptId: record.id.value,
        generation: generation,
        elapsedMs: elapsed.elapsedMilliseconds,
        details: [
          for (final entry in handshake.capabilities.entries)
            '${entry.key.value}：${entry.value.qualities.join(', ')}',
        ].join('\n'),
      );
      for (final warning in handshake.diagnostics.take(30)) {
        diagnostics.record(
          '握手',
          warning,
          level: SourceLogLevel.warning,
          scriptId: record.id.value,
          generation: generation,
        );
      }
      _emit(
        _state.copyWith(
          active: ready,
          busy: false,
          handshakeDiagnostics: handshake.diagnostics,
          clearImportError: true,
        ),
      );
      await _persistReady(record, ready, readyAt);
      if (_acceptsGeneration(pending)) {
        await saveSelection?.call({
          'id': record.id.value,
          'sha': record.scriptSha256,
        });
      }
    } on SourceException catch (e) {
      if (_acceptsGeneration(pending)) {
        await _failActivation(
          pending,
          e.error,
          record,
          elapsedMs: elapsed.elapsedMilliseconds,
        );
      }
    } catch (e) {
      if (_acceptsGeneration(pending)) {
        await _failActivation(
          pending,
          _toAppError(e, '激活音源失败'),
          record,
          elapsedMs: elapsed.elapsedMilliseconds,
        );
      }
    }
  }

  /// 激活失败收尾：记录诊断、状态置 failed，并把失败投影写回数据库。
  Future<void> _failActivation(
    ActiveSourceState pending,
    AppError error,
    SourceRecord record, {
    int? elapsedMs,
  }) async {
    diagnostics.record(
      '激活',
      '音源激活失败',
      scriptId: record.id.value,
      generation: pending.runtimeGeneration,
      elapsedMs: elapsedMs,
      error: error,
    );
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

  /// 握手成功后把 `ready` 状态、能力与激活时间投影回数据库。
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

  /// 尽力写入记录投影；失败不打断主流程（投影只是缓存视图）。
  Future<void> _safeUpsert(SourceRecord record) async {
    try {
      await recordStore.upsert(record);
    } catch (_) {
      // 投影写入失败不影响运行时真相；下次 refresh 会重新对齐。
    }
  }

  /// 重新加载记录列表并同步到状态；已释放或读取失败时静默跳过。
  Future<void> _reloadRecords() async {
    try {
      final records = await recordStore.loadAll();
      if (!_disposed) _emit(_state.copyWith(records: records));
    } catch (_) {}
  }

  /// 通知原生释放运行时；释放失败由原生 watchdog 兜底，不阻断状态推进。
  Future<void> _disposeRuntime(DisposeReason reason, {int? generation}) async {
    try {
      await gateway.disposeRuntime(
        DisposeRuntimeCommand(
          runtimeGeneration: generation ?? _state.active.runtimeGeneration,
          reason: reason,
        ),
      );
    } catch (_) {
      // 释放失败由原生 watchdog 兜底，不阻断上层状态推进。
    }
  }

  /// 判定给定快照是否仍是当前有效意图（脚本、哈希、代次三者一致），
  /// 用于丢弃切源或崩溃后迟到的旧结果。
  bool _acceptsGeneration(ActiveSourceState pending) =>
      !_disposed &&
      _state.active.scriptId == pending.scriptId &&
      _state.active.scriptSha256 == pending.scriptSha256 &&
      _state.active.runtimeGeneration == pending.runtimeGeneration;

  static const _staleResult = SourceException(
    AppError(
      code: ErrorCodes.sourceCrashed,
      message: '解析结果已失效（运行时已切换或崩溃）',
      kind: AppErrorKind.conflict,
      retryable: true,
    ),
  );

  /// 判定错误是否值得触发一次自动恢复：运行时不可用，或真正崩溃
  /// （冲突类的 sourceCrashed 说明只是结果过期，不恢复）。
  bool _isRecoverableRuntimeError(AppError error) =>
      error.code == ErrorCodes.sourceRuntimeUnavailable ||
      (error.code == ErrorCodes.sourceCrashed &&
          error.kind != AppErrorKind.conflict);

  /// 为指定代次触发一次自动恢复；同一意图内并发失败共享同一个
  /// 恢复 Future，用户切换音源（意图变化）后不再复用旧恢复。
  Future<void>? _recoverRuntimeOnce(ActiveSourceState expected, int intent) {
    if (_disposed || intent != _sourceIntent) return null;
    if (_recoveryIntent == intent &&
        _recoveryFrom?.runtimeGeneration == expected.runtimeGeneration &&
        _recoveryFrom?.scriptId == expected.scriptId &&
        _recoveryFrom?.scriptSha256 == expected.scriptSha256) {
      return _runtimeRecovery;
    }
    if (!_acceptsGeneration(expected)) return null;
    _handleCrash(expected.runtimeGeneration, 'runtime unavailable');
    return _state.active.isTransitioning ? _runtimeRecovery : null;
  }

  // ---- 解析 musicUrl（05c 的 TrackResolver 建立在此之上）----

  /// 解析一首歌的可播放 URL。带代次登记、取消与预算兜底；
  /// 平台或音质不被激活源支持时立即失败，不发起跨进程请求。
  @override
  Future<ResolvedUrlEnvelope> resolveMusicUrl({
    required SourceCode platform,
    required String quality,
    required Map<String, Object?> musicInfo,
    RuntimeCall? call,
  }) async {
    final operation = call ?? RuntimeCall(clock: clock);
    final elapsed = Stopwatch()..start();
    String? diagnosticScriptId;
    int? diagnosticGeneration;
    Completer<void>? releaseResolution;
    try {
      operation.check();
      // 启动过程可能顺带激活上次选择，因此要等 start 完成后再捕获意图快照。
      await operation.wait(start());
      diagnosticScriptId = _state.active.scriptId?.value;
      diagnosticGeneration = _state.active.runtimeGeneration;
      diagnostics.record(
        '歌曲解析',
        '开始获取播放资源',
        scriptId: diagnosticScriptId,
        generation: diagnosticGeneration,
        details: '平台：${platform.value}\n音质：$quality',
      );
      final startedIntent = _sourceIntent;
      if (serializeResolutions) {
        // iOS 的 QuickJS 宿主一次只结算一条请求，避免并行任务互相抢占。
        final previous = _resolutionTail;
        final released = Completer<void>();
        _resolutionTail = previous.then((_) => released.future);
        releaseResolution = released;
        await operation.wait(previous);
      }
      if (_state.active.isTransitioning && _runtimeRecovery != null) {
        await operation.wait(_runtimeRecovery!);
      }
      for (var attempt = 0; attempt < 2; attempt++) {
        operation.check();
        if (_disposed || startedIntent != _sourceIntent) throw _staleResult;
        final expected = _state.active;
        try {
          final result = await _resolveMusicUrlOnce(
            platform: platform,
            quality: quality,
            musicInfo: musicInfo,
            call: operation,
          );
          diagnostics.record(
            '歌曲解析',
            '播放资源解析成功',
            scriptId: diagnosticScriptId,
            generation: result.runtimeGeneration,
            elapsedMs: elapsed.elapsedMilliseconds,
            details: '平台：${platform.value}\n音质：$quality',
          );
          return result;
        } on SourceException catch (error) {
          operation.check();
          if (!_isRecoverableRuntimeError(error.error) ||
              _disposed ||
              startedIntent != _sourceIntent) {
            rethrow;
          }
          final recovery = _recoverRuntimeOnce(expected, startedIntent);
          if (attempt != 0 || recovery == null) rethrow;
          await operation.wait(recovery);
          if (!_state.active.isReady) {
            throw SourceException(_state.active.error ?? error.error);
          }
        }
      }
      throw _staleResult;
    } catch (error) {
      diagnostics.record(
        '歌曲解析',
        '播放资源解析失败',
        scriptId: diagnosticScriptId,
        generation: diagnosticGeneration,
        elapsedMs: elapsed.elapsedMilliseconds,
        details: '平台：${platform.value}\n音质：$quality',
        error: _toAppError(error, '音源解析失败'),
      );
      rethrow;
    } finally {
      releaseResolution?.complete();
      if (call == null) operation.cancellation.cancel();
    }
  }

  /// 单次跨进程解析：先做本地校验（激活态、平台与音质支持），
  /// 不支持时立即失败、不发起请求；随后登记请求令牌、等待原生
  /// 结果并按 `scriptId + hash + 代次` 结算，代次已变则丢弃。
  Future<ResolvedUrlEnvelope> _resolveMusicUrlOnce({
    required SourceCode platform,
    required String quality,
    required Map<String, Object?> musicInfo,
    required RuntimeCall call,
  }) async {
    if (_disposed) {
      throw SourceException(_state.active.noActiveSourceError());
    }
    final active = _state.active;
    if (!active.isReady) {
      throw SourceException(active.error ?? active.noActiveSourceError());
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
    if (!active.supportsQuality(platform, quality)) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.sourceQualityUnsupported,
          message: '音源不支持所选音质',
          kind: AppErrorKind.unsupported,
          retryable: false,
        ),
      );
    }
    final scriptId = active.scriptId!;
    final sha = active.scriptSha256!;
    final generation = active.runtimeGeneration;
    final requestId = 'host-${++_requestSeq}';

    gate.tryAcquireResolution(requestId);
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
    var settled = false;
    try {
      call.check();
      final envelope = await call.wait(
        gateway.requestMusicUrl(
          RequestMusicUrlCommand(
            runtimeGeneration: generation,
            requestId: requestId,
            platform: platform,
            quality: quality,
            musicInfo: musicInfo,
            remainingBudgetMs: call.deadline.remainingBudgetMs,
          ),
        ),
      );
      final settlement = registry.settle(
        channel: RuntimeRequestChannel.host,
        requestId: requestId,
        scriptId: scriptId,
        scriptSha256: sha,
        runtimeGeneration: generation,
      );
      if (settlement.mustDiscard ||
          !_acceptsGeneration(active) ||
          !_state.active.isReady) {
        // 代次已变（切源或崩溃）：迟到结果无效。
        throw _staleResult;
      }
      settled = true;
      return ResolvedUrlEnvelope(
        source: envelope.source,
        action: envelope.action,
        quality: envelope.quality,
        url: envelope.url,
        runtimeGeneration: generation,
      );
    } finally {
      if (!settled) {
        final cleanup = _cancelNative(requestId, generation);
        if (serializeResolutions) {
          await cleanup;
        } else {
          unawaited(cleanup);
        }
      }
      registry.cancel(requestId, RuntimeRequestChannel.host);
      gate.releaseResolution(requestId);
      if (!_disposed) {
        _emit(_state.copyWith(resolvingCount: registry.pendingHostCount));
      }
    }
  }

  /// 尽力通知原生取消请求；超过 1 秒未确认即放弃。
  Future<void> _cancelNative(String requestId, int generation) async {
    try {
      await gateway
          .cancelRequest(
            CancelRequestCommand(
              runtimeGeneration: generation,
              requestId: requestId,
            ),
          )
          .timeout(const Duration(seconds: 1));
    } catch (_) {
      // 取消失败时由原生侧的截止时间 / watchdog 负责兜底终止。
    }
  }

  /// 将指定音源的升级弹窗标记为已忽略；卡片仍保留「有新版本」入口供随时查看。
  /// [persist] 为 true 时持久化本次更新指纹，下次打开软件不再重复弹窗提醒。
  void dismissUpdateNotice(SourceScriptId scriptId, {bool persist = true}) {
    final existing = _state.updateNotices[scriptId];
    if (existing == null) return;
    if (persist) {
      final fingerprint = _updateFingerprint(
        log: existing.log,
        updateUrl: existing.updateUrl,
      );
      if (_dismissedUpdates[scriptId.value] != fingerprint) {
        _dismissedUpdates[scriptId.value] = fingerprint;
        unawaited(_persistDismissedUpdates());
      }
    }
    if (existing.dismissed) return;
    final nextNotices = Map<SourceScriptId, SourceUpdateNotice>.of(
      _state.updateNotices,
    )..[scriptId] = existing.copyWith(dismissed: true);
    _emit(_state.copyWith(updateNotices: Map.unmodifiable(nextNotices)));
  }

  String _updateFingerprint({required String log, String? updateUrl}) =>
      sha256.convert(utf8.encode('$log\n${updateUrl ?? ''}')).toString();

  Future<void> _persistDismissedUpdates() async {
    try {
      await saveDismissedUpdates?.call(
        Map<String, dynamic>.of(_dismissedUpdates),
      );
    } catch (_) {
      // 忽略持久化失败，不影响当前会话状态。
    }
  }

  // ---- 原生事件 ----

  /// 处理原生事件：崩溃事件触发恢复流程；脚本日志按前缀分级后
  /// 写入诊断；更新提示写入状态供 UI 展示，均只接收当前脚本与代次避免串台。
  void _onRuntimeEvent(RuntimeEvent event) {
    if (_disposed) return;
    switch (event) {
      case RuntimeCrashEvent(
        :final reason,
        :final runtimeGeneration,
        :final scriptId,
      ):
        if (scriptId == _state.active.scriptId) {
          _handleCrash(runtimeGeneration, reason);
        }
      case RuntimeLogEvent(
        :final scriptId,
        :final runtimeGeneration,
        :final message,
      ):
        if (scriptId != _state.active.scriptId ||
            runtimeGeneration != _state.active.runtimeGeneration ||
            _state.active.phase == ActiveSourcePhase.idle) {
          return;
        }
        final level = message.startsWith('error:')
            ? SourceLogLevel.error
            : message.startsWith('warn:')
            ? SourceLogLevel.warning
            : SourceLogLevel.info;
        diagnostics.record(
          '脚本日志',
          message,
          details: message,
          level: level,
          scriptId: scriptId.value,
          generation: runtimeGeneration,
        );
      case RuntimeUpdateAlertEvent(
        :final scriptId,
        :final runtimeGeneration,
        :final log,
        :final updateUrl,
      ):
        if (scriptId != _state.active.scriptId ||
            runtimeGeneration != _state.active.runtimeGeneration ||
            _state.active.phase == ActiveSourcePhase.idle) {
          return;
        }
        final record = _state.records
            .where((item) => item.id == scriptId)
            .firstOrNull;
        final existing = _state.updateNotices[scriptId];
        final fingerprint = _updateFingerprint(log: log, updateUrl: updateUrl);
        final alreadyDismissed =
            _dismissedUpdates[scriptId.value] == fingerprint ||
            (existing != null &&
                existing.dismissed &&
                existing.log == log &&
                existing.updateUrl == updateUrl);
        final notice = SourceUpdateNotice(
          scriptId: scriptId,
          scriptName: record?.displayName ?? '当前音源',
          currentVersion: record?.scriptVersion ?? SourceRecord.unknownScriptVersion,
          log: log,
          updateUrl: updateUrl,
          dismissed: alreadyDismissed,
        );
        final nextNotices = Map<SourceScriptId, SourceUpdateNotice>.of(
          _state.updateNotices,
        )..[scriptId] = notice;
        diagnostics.record(
          '音源更新',
          '检测到音源新版本',
          details: log,
          scriptId: scriptId.value,
          generation: runtimeGeneration,
        );
        _emit(_state.copyWith(updateNotices: Map.unmodifiable(nextNotices)));
      default:
        break;
    }
  }

  /// 崩溃处理：拒绝本代次全部在途请求，尝试进入自动恢复；
  /// 恢复额度用尽时停在 failed，等待用户显式重试，避免崩溃循环。
  void _handleCrash(int crashedGeneration, String reason) {
    final active = _state.active;
    if (active.phase == ActiveSourcePhase.idle) return;
    if (crashedGeneration != active.runtimeGeneration) return;
    diagnostics.record(
      '运行时',
      '音源运行时崩溃',
      level: SourceLogLevel.error,
      details: reason,
      scriptId: active.scriptId?.value,
      generation: crashedGeneration,
    );

    // 拒绝本代次全部在途请求，清计数。
    registry.invalidateGeneration(crashedGeneration);
    gate.reset();
    final crashed = active.runtimeCrashed(reason: reason);
    final recovery = crashed.attemptAutomaticRecovery();
    if (recovery == null) {
      _emit(_state.copyWith(active: crashed, busy: false, resolvingCount: 0));
      unawaited(_persistCrashProjection(crashed));
      return;
    }
    // 先发布过渡态再做任何 I/O；事件与 RPC 失败共享同一次恢复。
    _recoveryFrom = active;
    _recoveryIntent = _sourceIntent;
    diagnostics.record(
      '自动恢复',
      '开始重新加载音源',
      level: SourceLogLevel.warning,
      scriptId: active.scriptId?.value,
      generation: recovery.runtimeGeneration,
    );
    _emit(_state.copyWith(active: recovery, busy: true, resolvingCount: 0));
    _runtimeRecovery = _autoRecover(recovery);
  }

  /// 崩溃后自动恢复：重新读取记录并握手；记录已变化时失败并提示
  /// 用户重新选择音源。
  Future<void> _autoRecover(ActiveSourceState recovery) async {
    final call = RuntimeCall(clock: clock);
    try {
      final record = await call.wait(recordStore.byId(recovery.scriptId!));
      if (!_acceptsGeneration(recovery) || !_state.active.isTransitioning) {
        return;
      }
      if (record == null || record.scriptSha256 != recovery.scriptSha256) {
        throw const SourceException(
          AppError(
            code: ErrorCodes.sourceInitFailed,
            message: '音源记录已变化，请重新选择音源',
            kind: AppErrorKind.conflict,
            retryable: false,
          ),
        );
      }
      await _runTrackedHandshake(recovery, record, call: call);
    } catch (error) {
      if (_acceptsGeneration(recovery) && _state.active.isTransitioning) {
        _emit(
          _state.copyWith(
            active: recovery.handshakeFailed(
              error: _toAppError(error, '音源恢复失败，请重新激活音源'),
            ),
            busy: false,
          ),
        );
      }
    } finally {
      call.cancellation.cancel();
    }
  }

  /// 把崩溃后的 failed 状态写回记录投影，供重启后的列表展示。
  Future<void> _persistCrashProjection(ActiveSourceState crashed) async {
    final scriptId = crashed.scriptId;
    if (scriptId == null) return;
    final record = await recordStore.byId(scriptId);
    if (record == null || !_acceptsGeneration(crashed)) return;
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

  /// 把任意异常归一化为可展示的 [AppError]：超时与未知错误分别
  /// 映射到对应错误码，未知错误保留原始信息作为 cause。
  AppError _toAppError(Object e, String fallbackMessage) {
    if (e is SourceException) return e.error;
    if (e is AppError) return e;
    if (e is TimeoutException) {
      return AppError(
        code: ErrorCodes.sourceTimeout,
        message: fallbackMessage,
        kind: AppErrorKind.timeout,
        retryable: true,
        cause: e.message,
      );
    }
    return AppError(
      code: ErrorCodes.sourceInitFailed,
      message: fallbackMessage,
      kind: AppErrorKind.unknown,
      retryable: true,
      cause: e.toString(),
    );
  }
}
