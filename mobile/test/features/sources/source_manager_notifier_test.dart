import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/source_record_store.dart';
import 'package:noramusic/domain/services/lx_runtime_gateway.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/features/sources/application/source_manager_notifier.dart';

const _kw = SourceCode.kw;
final _kg = SourceCode('kg');

Map<String, Object?> _validSources() => {
  'sources': {
    'kw': {
      'type': 'music',
      'actions': ['musicUrl'],
      'qualitys': ['128k'],
    },
  },
};

String _uuid(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

String _sha(int seed) => seed.toRadixString(16).padLeft(64, '0');

const _runtimeUnavailable = SourceException(
  AppError(
    code: ErrorCodes.sourceRuntimeUnavailable,
    message: 'runtime not ready for this generation',
    kind: AppErrorKind.conflict,
    retryable: true,
  ),
);

Matcher _throwsCode(String code) =>
    throwsA(isA<SourceException>().having((e) => e.error.code, 'code', code));

SourceRecord _record(int n) => SourceRecord(
  id: SourceScriptId(_uuid(n)),
  displayName: 'src$n',
  scriptVersion: '1.0.0',
  scriptSha256: _sha(n + 1),
  scriptFileName: 'sources/${_sha(n + 1)}.js',
  importType: SourceImportType.localFile,
  importedAt: DateTime.utc(2026, 1, n + 1),
);

final class FakeGateway implements LxRuntimeGateway {
  final _events = StreamController<RuntimeEvent>.broadcast();
  final loadCalls = <LoadScriptCommand>[];
  final musicCalls = <RequestMusicUrlCommand>[];
  final disposeCalls = <DisposeRuntimeCommand>[];
  final cancelCalls = <CancelRequestCommand>[];

  Map<String, Object?> loadResult = _validSources();
  SourceException? loadError;
  Completer<Map<String, Object?>>? loadGate;

  ResolvedUrlEnvelope musicResult = ResolvedUrlEnvelope(
    source: _kw,
    action: RuntimeProtocol.actionMusicUrl,
    quality: '128k',
    url: 'https://cdn.example.com/a.mp3',
  );
  SourceException? musicError;
  Completer<ResolvedUrlEnvelope>? musicGate;
  int runtimeNotReadyFailures = 0;
  Future<ResolvedUrlEnvelope> Function(RequestMusicUrlCommand)? respondMusic;

  @override
  Stream<RuntimeEvent> get events => _events.stream;

  @override
  Future<Map<String, Object?>> loadScript(LoadScriptCommand command) async {
    loadCalls.add(command);
    final gate = loadGate;
    if (gate != null) return gate.future;
    final error = loadError;
    if (error != null) throw error;
    return loadResult;
  }

  @override
  Future<ResolvedUrlEnvelope> requestMusicUrl(
    RequestMusicUrlCommand command,
  ) async {
    musicCalls.add(command);
    if (respondMusic case final respond?) return respond(command);
    final gate = musicGate;
    if (gate != null) return gate.future;
    if (runtimeNotReadyFailures > 0) {
      runtimeNotReadyFailures--;
      throw const SourceException(
        AppError(
          code: ErrorCodes.sourceRuntimeUnavailable,
          message: 'runtime not ready for this generation',
          kind: AppErrorKind.conflict,
          retryable: false,
        ),
      );
    }
    final error = musicError;
    if (error != null) throw error;
    return musicResult;
  }

  @override
  Future<void> cancelRequest(CancelRequestCommand command) async =>
      cancelCalls.add(command);

  @override
  Future<void> disposeRuntime(DisposeRuntimeCommand command) async =>
      disposeCalls.add(command);

  void emitCrash(SourceScriptId id, int generation, [String reason = 'died']) =>
      _events.add(
        RuntimeCrashEvent(
          scriptId: id,
          runtimeGeneration: generation,
          reason: reason,
        ),
      );

  void emitLog(SourceScriptId id, int generation, String message) =>
      _events.add(
        RuntimeLogEvent(
          scriptId: id,
          runtimeGeneration: generation,
          message: message,
        ),
      );
}

final class FakeStore implements SourceRecordStore {
  final List<SourceRecord> records = [];

  @override
  Future<List<SourceRecord>> loadAll() async => List.of(records);

  @override
  Future<SourceRecord?> byId(SourceScriptId id) async {
    for (final r in records) {
      if (r.id == id) return r;
    }
    return null;
  }

  @override
  Future<SourceRecord?> bySha256(String scriptSha256) async {
    for (final r in records) {
      if (r.scriptSha256 == scriptSha256) return r;
    }
    return null;
  }

  @override
  Future<void> upsert(SourceRecord record) async {
    records.removeWhere((r) => r.id == record.id);
    records.add(record);
  }

  @override
  Future<void> delete(SourceScriptId id) async =>
      records.removeWhere((r) => r.id == id);

  @override
  Future<int> count() async => records.length;

  @override
  Future<int> demoteStaleReady() async => 0;
}

final class FakeFileStore implements ScriptFileStore {
  final deleted = <String>[];

  @override
  Future<String> write(Uint8List bytes, String expectedSha256) async =>
      'sources/$expectedSha256.js';

  @override
  Future<void> delete(String relativeName) async => deleted.add(relativeName);

  @override
  Future<String> absolutePath(String relativeName) async =>
      '/data/app/$relativeName';
}

final class FakeFileSource implements ScriptFileSource {
  @override
  Future<PickedScript?> pick() async => null;
}

final class FailingOnlineSource implements OnlineScriptSource {
  @override
  Future<PickedScript> fetch(
    Uri uri, {
    required CancellationSignal cancellation,
  }) async {
    throw const SourceException(
      AppError(
        code: 'SourceImportRejected',
        message: 'HTTP 401',
        kind: AppErrorKind.auth,
        retryable: false,
        fieldErrors: {'httpStatus': '401'},
      ),
    );
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeGateway gateway;
  late FakeStore store;
  late FakeFileStore fileStore;
  late SourceManagerNotifier notifier;
  Map<String, dynamic>? selection;

  SourceManagerNotifier build() => SourceManagerNotifier(
    loadSelection: () async => selection,
    saveSelection: (value) async {
      selection = Map.of(value);
    },
    recordStore: store,
    gateway: gateway,
    // 导入编排由 source_importer_test 覆盖；这里用真实导入器 + 假依赖，
    // 激活/解析路径不会触发它。
    importer: SourceImporter(
      fileSource: FakeFileSource(),
      fileStore: fileStore,
      recordStore: store,
    ),
    fileStore: fileStore,
    clock: ManualMonotonicClock(),
  )..onState = (_) {};

  Future<void> activateFirst() async {
    final record = _record(1);
    await store.upsert(record);
    await notifier.activate(record);
  }

  Future<ResolvedUrlEnvelope> resolve({RuntimeCall? call}) =>
      notifier.resolveMusicUrl(
        platform: _kw,
        quality: '128k',
        musicInfo: const {'songId': '1'},
        call: call,
      );

  setUp(() async {
    gateway = FakeGateway();
    store = FakeStore();
    fileStore = FakeFileStore();
    selection = null;
    notifier = build();
    await notifier.start();
  });

  tearDown(() => notifier.dispose());

  group('diagnostics', () {
    test(
      'failed URL import remains visible without an imported source',
      () async {
        final manager = SourceManagerNotifier(
          recordStore: store,
          gateway: gateway,
          fileStore: fileStore,
          importer: SourceImporter(
            fileSource: FakeFileSource(),
            fileStore: fileStore,
            recordStore: store,
          ),
          onlineSource: FailingOnlineSource(),
        );
        addTearDown(manager.dispose);
        await manager.importFromUrl(
          Uri.parse('https://example.org?key=secret123'),
        );
        expect(store.records, isEmpty);
        expect(manager.diagnostics.entries.last.stage, '在线下载');
        expect(manager.diagnostics.entries.last.scriptId, isNull);
        expect(manager.diagnostics.export(), contains('HTTP 401'));
        expect(manager.diagnostics.export(), isNot(contains('secret123')));
      },
    );

    test(
      'records activation, handshake warnings and resolution failures',
      () async {
        gateway.loadResult = {
          'sources': {
            'kw': {
              'actions': ['musicUrl', 'unsupportedAction'],
              'qualitys': ['128k'],
            },
          },
        };
        await activateFirst();
        expect(
          notifier.diagnostics.entries.any(
            (e) =>
                e.stage == '握手' &&
                e.level == SourceLogLevel.warning &&
                e.message.contains('unsupportedAction'),
          ),
          isTrue,
        );
        gateway.musicError = const SourceException(
          AppError(
            code: 'SourceTimeout',
            message: 'Timed out',
            cause: 'https://example.org?key=secret123',
            kind: AppErrorKind.timeout,
            retryable: true,
          ),
        );
        await expectLater(resolve(), _throwsCode('SourceTimeout'));
        final failed = notifier.diagnostics.entries.last;
        expect(failed.stage, '歌曲解析');
        expect(failed.scriptId, _record(1).id.value);
        expect(failed.elapsedMs, isNotNull);
        expect(failed.details, contains('SourceTimeout'));
        expect(failed.details, isNot(contains('secret123')));
      },
    );

    test(
      'only current script generation logs are retained and sanitized',
      () async {
        await activateFirst();
        final active = notifier.active;
        gateway.emitLog(
          active.scriptId!,
          active.runtimeGeneration,
          'error: key=secret123',
        );
        gateway.emitLog(
          active.scriptId!,
          active.runtimeGeneration - 1,
          'stale log',
        );
        gateway.emitLog(_record(2).id, active.runtimeGeneration, 'other log');
        await _settle();
        final logs = notifier.diagnostics.entries
            .where((e) => e.stage == '脚本日志')
            .toList();
        expect(logs, hasLength(1));
        expect(logs.single.level, SourceLogLevel.error);
        expect(logs.single.message, isNot(contains('secret123')));
        await notifier.deactivate();
        gateway.emitLog(
          active.scriptId!,
          active.runtimeGeneration,
          'inactive log',
        );
        await _settle();
        expect(
          notifier.diagnostics.entries.where((e) => e.stage == '脚本日志'),
          hasLength(1),
        );
      },
    );

    test('resolution success never stores returned playback URL', () async {
      await activateFirst();
      await resolve();
      final log = notifier.diagnostics.entries.last;
      expect(log.message, '播放资源解析成功');
      expect(notifier.diagnostics.export(), isNot(contains('cdn.example.com')));
    });
  });

  group('启动恢复', () {
    test('恢复最后成功选择而不是最新导入，重复启动只握手一次', () async {
      final selected = _record(1);
      await store.upsert(selected);
      await notifier.activate(selected);
      await store.upsert(_record(2));
      notifier.dispose();
      gateway.loadCalls.clear();
      notifier = build();
      await Future.wait([notifier.start(), notifier.start()]);
      expect(gateway.loadCalls.single.scriptId, selected.id);
      expect(notifier.active.isReady, isTrue);
      await notifier.refresh();
      expect(notifier.active.isReady, isTrue);
      expect(
        (await store.byId(selected.id))!.runtimeStatus,
        SourceRuntimeStatus.ready,
      );
    });

    test('显式停用后重启不自动启用', () async {
      final selected = _record(1);
      await store.upsert(selected);
      await notifier.activate(selected);
      await notifier.deactivate();
      notifier.dispose();
      gateway.loadCalls.clear();
      notifier = build();
      await notifier.start();
      expect(gateway.loadCalls, isEmpty);
      expect(notifier.active.phase, ActiveSourcePhase.idle);
    });

    test('恢复失败不会循环激活，允许手动重试', () async {
      final selected = _record(1);
      await store.upsert(selected);
      await notifier.activate(selected);
      notifier.dispose();
      gateway.loadCalls.clear();
      gateway.loadResult = {};
      notifier = build();
      await notifier.start();
      await notifier.start();
      expect(notifier.active.phase, ActiveSourcePhase.failed);
      expect(gateway.loadCalls, hasLength(1));
      gateway.loadResult = _validSources();
      await notifier.retry();
      expect(notifier.active.isReady, isTrue);
      expect(gateway.loadCalls, hasLength(2));
    });

    test('脚本指纹改变后不自动激活', () async {
      final selected = _record(1);
      await store.upsert(selected);
      selection = {'id': selected.id.value, 'sha': _sha(999)};
      notifier.dispose();
      notifier = build();
      await notifier.start();
      expect(gateway.loadCalls, isEmpty);
    });
  });

  group('激活', () {
    test('握手成功进入 ready 并把投影写回数据库', () async {
      final record = _record(1);
      await store.upsert(record);

      await notifier.activate(record);

      expect(notifier.state.active.isReady, isTrue);
      expect(notifier.state.active.runtimeGeneration, 1);
      expect(notifier.state.active.capabilities[_kw]?.actions, {'musicUrl'});
      expect(notifier.state.busy, isFalse);
      expect(gateway.loadCalls.single.runtimeGeneration, 1);
      expect(
        gateway.loadCalls.single.scriptFileReference,
        '/data/app/sources/${_sha(2)}.js',
      );
      final persisted = await store.byId(record.id);
      expect(persisted!.runtimeStatus, SourceRuntimeStatus.ready);
      expect(persisted.activatedAt, isNotNull);
      expect(persisted.capabilities[_kw], isNotNull);
    });

    test('握手载荷无可用平台时进入 failed 并持久化错误', () async {
      gateway.loadResult = {'sources': <String, Object?>{}};
      final record = _record(1);
      await store.upsert(record);

      await notifier.activate(record);

      expect(notifier.state.active.phase, ActiveSourcePhase.failed);
      expect(notifier.state.active.error!.code, ErrorCodes.sourceInitFailed);
      final persisted = await store.byId(record.id);
      expect(persisted!.runtimeStatus, SourceRuntimeStatus.failed);
      expect(persisted.error, isNotNull);
    });

    test('传输超时进入 failed', () async {
      gateway.loadError = const SourceException(
        AppError(
          code: ErrorCodes.sourceTimeout,
          message: 'timeout',
          kind: AppErrorKind.timeout,
          retryable: true,
        ),
      );
      final record = _record(1);
      await store.upsert(record);

      await notifier.activate(record);

      expect(notifier.state.active.phase, ActiveSourcePhase.failed);
      expect(notifier.state.active.error!.code, ErrorCodes.sourceTimeout);
    });

    test('激活进行中重复点击被忽略', () async {
      final gate = Completer<Map<String, Object?>>();
      gateway.loadGate = gate;
      final record = _record(1);
      await store.upsert(record);

      final first = notifier.activate(record);
      await _settle();
      // 第二次激活在 busy 期间应被忽略，不再产生新的 loadScript。
      await notifier.activate(record);
      expect(gateway.loadCalls.length, 1);

      gate.complete(_validSources());
      await first;
      expect(notifier.state.active.isReady, isTrue);
    });
  });

  group('崩溃与自动恢复', () {
    test('崩溃后自动恢复一次并重新握手', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);
      expect(notifier.state.active.runtimeGeneration, 1);

      gateway.emitCrash(record.id, 1);
      await _settle();

      expect(notifier.state.active.isReady, isTrue);
      // gen1 激活 + gen2 崩溃递增 + gen3 自动恢复握手。
      expect(notifier.state.active.runtimeGeneration, 3);
      expect(gateway.loadCalls.length, 2);
      expect(gateway.loadCalls.last.runtimeGeneration, 3);
      expect(notifier.state.active.automaticRecoveryAttempts, 1);
    });

    test('恢复额度用尽后再次崩溃停在 failed 等用户重试', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);
      gateway.emitCrash(record.id, 1);
      await _settle();
      expect(notifier.state.active.runtimeGeneration, 3);

      gateway.emitCrash(record.id, 3);
      await _settle();

      expect(notifier.state.active.phase, ActiveSourcePhase.failed);
      expect(notifier.state.active.runtimeGeneration, 4);
      expect(notifier.state.active.error!.code, ErrorCodes.sourceCrashed);
      // 不再自动重绑。
      expect(gateway.loadCalls.length, 2);
    });

    test('用户显式重试重新握手并重置恢复额度', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);
      gateway.emitCrash(record.id, 1);
      await _settle();
      gateway.emitCrash(record.id, 3);
      await _settle();
      expect(notifier.state.active.phase, ActiveSourcePhase.failed);

      await notifier.retry();

      expect(notifier.state.active.isReady, isTrue);
      expect(notifier.state.active.automaticRecoveryAttempts, 0);
      expect(gateway.loadCalls.length, 3);
    });

    test('旧代次的崩溃事件被忽略', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);
      // 代次不符（陈旧崩溃）不应改变 ready 状态。
      gateway.emitCrash(record.id, 99);
      await _settle();
      expect(notifier.state.active.isReady, isTrue);
      expect(notifier.state.active.runtimeGeneration, 1);
    });
  });

  group('停用', () {
    test('停用释放运行时并回到 idle，代次递增', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);

      await notifier.deactivate();

      expect(notifier.state.active.phase, ActiveSourcePhase.idle);
      expect(notifier.state.active.runtimeGeneration, 2);
      expect(gateway.disposeCalls.single.reason, DisposeReason.userDeactivated);
    });
  });

  group('解析 musicUrl', () {
    test('未激活时抛 noActiveSource', () async {
      await expectLater(
        notifier.resolveMusicUrl(
          platform: _kw,
          quality: '128k',
          musicInfo: const {'songId': '1'},
        ),
        throwsA(
          isA<SourceException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.noActiveSource,
          ),
        ),
      );
      expect(gateway.musicCalls, isEmpty);
    });

    test('激活源不支持的平台被拒绝，不发跨进程请求', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);

      await expectLater(
        notifier.resolveMusicUrl(
          platform: _kg,
          quality: '128k',
          musicInfo: const {'songId': '1'},
        ),
        throwsA(isA<SourceException>()),
      );
      expect(gateway.musicCalls, isEmpty);
    });

    test('成功解析返回信封并清理登记', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);

      final envelope = await notifier.resolveMusicUrl(
        platform: _kw,
        quality: '128k',
        musicInfo: const {'songId': '1'},
      );

      expect(envelope.url, 'https://cdn.example.com/a.mp3');
      expect(gateway.musicCalls.single.platform, _kw);
      expect(gateway.musicCalls.single.runtimeGeneration, 1);
      expect(notifier.state.resolvingCount, 0);
      expect(notifier.registry.isEmpty, isTrue);
    });

    test('runtime 代次失配时自动重握手并只重试一次', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);
      gateway.runtimeNotReadyFailures = 1;

      final envelope = await notifier.resolveMusicUrl(
        platform: _kw,
        quality: '128k',
        musicInfo: const {'songId': '1'},
      );

      expect(envelope.url, gateway.musicResult.url);
      expect(gateway.loadCalls, hasLength(2));
      expect(gateway.loadCalls.last.runtimeGeneration, 3);
      expect(gateway.musicCalls, hasLength(2));
      expect(gateway.musicCalls.last.runtimeGeneration, 3);
      expect(envelope.runtimeGeneration, 3);
      expect(notifier.active.isReady, isTrue);
      expect(notifier.state.resolvingCount, 0);
      expect(notifier.registry.isEmpty, isTrue);
    });

    test('旧解析结果失效不再次重建当前 runtime', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);
      gateway.musicError = const SourceException(
        AppError(
          code: ErrorCodes.sourceCrashed,
          message: '解析结果已失效（运行时已切换或崩溃）',
          kind: AppErrorKind.conflict,
          retryable: true,
        ),
      );

      await expectLater(
        notifier.resolveMusicUrl(
          platform: _kw,
          quality: '128k',
          musicInfo: const {'songId': '1'},
        ),
        throwsA(isA<SourceException>()),
      );

      expect(gateway.loadCalls, hasLength(1));
      expect(gateway.musicCalls, hasLength(1));
    });

    test('连续失效耗尽恢复额度，后续播放不再次重启', () async {
      await activateFirst();
      gateway.runtimeNotReadyFailures = 3;

      await expectLater(
        resolve(),
        _throwsCode(ErrorCodes.sourceRuntimeUnavailable),
      );
      expect(notifier.active.phase, ActiveSourcePhase.failed);
      expect(notifier.active.automaticRecoveryAttempts, 1);
      await expectLater(resolve(), _throwsCode(ErrorCodes.sourceCrashed));

      expect(gateway.loadCalls, hasLength(2));
      expect(gateway.musicCalls, hasLength(2));
      expect(notifier.registry.isEmpty, isTrue);
    });

    for (final code in [
      ErrorCodes.resourceUnavailable,
      ErrorCodes.sourceTimeout,
      ErrorCodes.rateLimited,
    ]) {
      test('$code 不触发运行时恢复，即使错误文案相同', () async {
        await activateFirst();
        gateway.musicError = SourceException(
          AppError(
            code: code,
            message: 'runtime not ready for this generation',
            kind: AppErrorKind.network,
            retryable: true,
          ),
        );
        await expectLater(resolve(), _throwsCode(code));
        expect(gateway.loadCalls, hasLength(1));
        expect(gateway.musicCalls, hasLength(1));
        expect(notifier.active.isReady, isTrue);
      });
    }

    test('同代次并发失效及迟到错误共用一次恢复', () async {
      await activateFirst();
      final firstReply = Completer<ResolvedUrlEnvelope>();
      final lateReply = Completer<ResolvedUrlEnvelope>();
      gateway.respondMusic = (command) {
        if (command.runtimeGeneration != 1) {
          return Future.value(gateway.musicResult);
        }
        return gateway.musicCalls.length == 1
            ? firstReply.future
            : lateReply.future;
      };
      final first = resolve();
      final late = resolve();
      await _settle();
      firstReply.completeError(_runtimeUnavailable);
      expect((await first).runtimeGeneration, 3);
      lateReply.completeError(_runtimeUnavailable);
      expect((await late).runtimeGeneration, 3);
      expect(gateway.loadCalls, hasLength(2));
      expect(gateway.musicCalls, hasLength(4));
      expect(notifier.gate.activeResolutions, 0);
    });

    test('崩溃事件与 RPC 错误共用恢复，期间新请求等待握手', () async {
      await activateFirst();
      final reply = Completer<ResolvedUrlEnvelope>();
      final handshake = Completer<Map<String, Object?>>();
      gateway.loadGate = handshake;
      gateway.respondMusic = (command) => command.runtimeGeneration == 1
          ? reply.future
          : Future.value(gateway.musicResult);
      final first = resolve();
      await _settle();
      gateway.emitCrash(_record(1).id, 1);
      await _settle();
      reply.completeError(_runtimeUnavailable);
      final next = resolve();
      var ready = false;
      final readiness = notifier.ensureReady().then((_) => ready = true);
      await _settle();
      expect(gateway.loadCalls, hasLength(2));
      expect(gateway.musicCalls, hasLength(1));
      expect(ready, isFalse);
      handshake.complete(_validSources());
      final results = await Future.wait([first, next]);
      await readiness;
      expect(results.map((r) => r.runtimeGeneration), [3, 3]);
      expect(gateway.loadCalls, hasLength(2));
      expect(gateway.musicCalls, hasLength(3));
      expect(ready, isTrue);
    });

    test('取消一个恢复等待者不取消共享恢复，也不为它重试', () async {
      await activateFirst();
      final handshake = Completer<Map<String, Object?>>();
      gateway.loadGate = handshake;
      gateway.runtimeNotReadyFailures = 1;
      final cancellation = CancellationSignal();
      final first = expectLater(
        resolve(
          call: RuntimeCall(
            clock: ManualMonotonicClock(),
            cancellation: cancellation,
          ),
        ),
        _throwsCode('Cancelled'),
      );
      await _settle();
      final next = resolve();
      await _settle();
      cancellation.cancel();
      await first;
      handshake.complete(_validSources());
      expect((await next).runtimeGeneration, 3);
      expect(gateway.loadCalls, hasLength(2));
      expect(gateway.musicCalls, hasLength(2));
    });

    test('在途取消发送原生取消并丢弃迟到成功结果', () async {
      await activateFirst();
      final reply = Completer<ResolvedUrlEnvelope>();
      gateway.musicGate = reply;
      final cancellation = CancellationSignal();
      final pending = expectLater(
        resolve(
          call: RuntimeCall(
            clock: ManualMonotonicClock(),
            cancellation: cancellation,
          ),
        ),
        _throwsCode('Cancelled'),
      );
      await _settle();
      cancellation.cancel();
      await pending;
      expect(
        gateway.cancelCalls.single.requestId,
        gateway.musicCalls.single.requestId,
      );
      expect(notifier.registry.isEmpty, isTrue);
      reply.complete(gateway.musicResult);
      await _settle();
      expect(gateway.musicCalls, hasLength(1));
      expect(gateway.loadCalls, hasLength(1));
    });

    test('重试共享原预算，恢复耗时从下一次请求扣除', () async {
      await activateFirst();
      final clock = ManualMonotonicClock();
      final call = RuntimeCall(clock: clock);
      gateway.respondMusic = (command) async {
        if (command.runtimeGeneration == 1) {
          clock.advance(const Duration(seconds: 12));
          throw _runtimeUnavailable;
        }
        return gateway.musicResult;
      };
      try {
        await resolve(call: call);
        expect(gateway.musicCalls.map((c) => c.remainingBudgetMs), [
          20000,
          8000,
        ]);
      } finally {
        call.cancellation.cancel();
      }
    });

    test('恢复等待耗尽原预算后不再解析', () async {
      await activateFirst();
      final clock = ManualMonotonicClock();
      final call = RuntimeCall(clock: clock);
      final handshake = Completer<Map<String, Object?>>();
      gateway.loadGate = handshake;
      gateway.runtimeNotReadyFailures = 1;
      final pending = expectLater(
        resolve(call: call),
        _throwsCode(ErrorCodes.sourceTimeout),
      );
      await _settle();
      clock.advance(const Duration(seconds: 20));
      handshake.complete(_validSources());
      await pending;
      call.cancellation.cancel();
      expect(gateway.musicCalls, hasLength(1));
      expect(notifier.active.isReady, isTrue);
    });

    test('恢复中停用后，迟到握手不重新激活或覆盖新源', () async {
      await activateFirst();
      final handshake = Completer<Map<String, Object?>>();
      gateway.loadGate = handshake;
      gateway.runtimeNotReadyFailures = 1;
      final pending = expectLater(resolve(), throwsA(isA<SourceException>()));
      await _settle();
      await notifier.deactivate();
      expect(selection, {'id': null});
      expect(notifier.active.phase, ActiveSourcePhase.idle);
      gateway.loadGate = null;
      final replacement = _record(2);
      await store.upsert(replacement);
      await notifier.activate(replacement);
      handshake.complete(_validSources());
      await pending;
      expect(notifier.active.scriptId, replacement.id);
      expect(notifier.active.isReady, isTrue);
      expect(selection?['id'], replacement.id.value);
      expect(gateway.loadCalls, hasLength(3));
      expect(gateway.musicCalls, hasLength(1));
    });

    test('手动切源后旧请求的运行时错误不能重启新源', () async {
      await activateFirst();
      final reply = Completer<ResolvedUrlEnvelope>();
      gateway.musicGate = reply;
      final pending = expectLater(
        resolve(),
        _throwsCode(ErrorCodes.sourceRuntimeUnavailable),
      );
      await _settle();
      final replacement = _record(2);
      await store.upsert(replacement);
      await notifier.activate(replacement);
      reply.completeError(_runtimeUnavailable);
      await pending;
      expect(notifier.active.scriptId, replacement.id);
      expect(notifier.active.automaticRecoveryAttempts, 0);
      expect(gateway.loadCalls, hasLength(2));
      expect(gateway.musicCalls, hasLength(1));
    });

    test('恢复后重新校验音质，不发送已不支持的请求', () async {
      await activateFirst();
      gateway.loadResult = {
        'sources': {
          'kw': {
            'type': 'music',
            'actions': ['musicUrl'],
            'qualitys': ['320k'],
          },
        },
      };
      gateway.runtimeNotReadyFailures = 1;
      await expectLater(
        resolve(),
        _throwsCode(ErrorCodes.sourceQualityUnsupported),
      );
      expect(gateway.loadCalls, hasLength(2));
      expect(gateway.musicCalls, hasLength(1));
    });

    test('超过两个解析可同时进行并正确释放登记', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);
      final response = Completer<ResolvedUrlEnvelope>();
      gateway.musicGate = response;
      final pending = [
        for (var i = 0; i < 8; i++)
          notifier.resolveMusicUrl(
            platform: _kw,
            quality: '128k',
            musicInfo: {'songId': '$i'},
          ),
      ];
      await _settle();
      expect(gateway.musicCalls, hasLength(8));
      expect(notifier.state.resolvingCount, 8);
      response.complete(gateway.musicResult);
      await Future.wait(pending);
      expect(notifier.state.resolvingCount, 0);
      expect(notifier.gate.activeResolutions, 0);
    });

    test('停用后迟到的解析结果按失效代次丢弃', () async {
      final record = _record(1);
      await store.upsert(record);
      await notifier.activate(record);

      final gate = Completer<ResolvedUrlEnvelope>();
      gateway.musicGate = gate;
      final pending = notifier.resolveMusicUrl(
        platform: _kw,
        quality: '128k',
        musicInfo: const {'songId': '1'},
      );
      await _settle();
      expect(notifier.state.resolvingCount, 1);

      // 在途期间停用：代次递增并作废 gen1 的登记。
      await notifier.deactivate();
      gate.complete(gateway.musicResult);

      await expectLater(
        pending,
        throwsA(
          isA<SourceException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.sourceCrashed,
          ),
        ),
      );
      expect(notifier.state.resolvingCount, 0);
    });
  });
}
