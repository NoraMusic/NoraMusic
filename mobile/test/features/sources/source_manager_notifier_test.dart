import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/repositories/source_record_store.dart';
import 'package:noramusic/domain/services/lx_runtime_gateway.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';
import 'package:noramusic/domain/services/source_importer.dart';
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
    final gate = musicGate;
    if (gate != null) return gate.future;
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

  setUp(() async {
    gateway = FakeGateway();
    store = FakeStore();
    fileStore = FakeFileStore();
    selection = null;
    notifier = build();
    await notifier.start();
  });

  tearDown(() => notifier.dispose());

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
