import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/repositories/source_record_store.dart';
import 'package:noramusic/domain/services/lx_runtime_gateway.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/features/sources/application/source_manager_notifier.dart';
import 'package:noramusic/gen/lx_runtime_api.dart';
import 'package:noramusic/infrastructure/lx/pigeon_lx_runtime_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PigeonLxRuntimeGateway updateAlert parsing', () {
    test('parses valid HTTPS updateAlert payload', () async {
      final gateway = PigeonLxRuntimeGateway();
      addTearDown(gateway.dispose);

      final nextEvent = gateway.events.first;
      gateway.runtimeEvent(
        LxRuntimeEventDto(
          scriptId: '11111111-1111-4111-8111-111111111111',
          runtimeGeneration: 3,
          eventType: RuntimeProtocol.eventUpdateAlert,
          payloadJson:
              '{"log":"v9.0.2 修复接口异常","updateUrl":"https://source.example.com/api/script?type=lx"}',
        ),
      );

      final event = await nextEvent;
      expect(event, isA<RuntimeUpdateAlertEvent>());
      final alert = event as RuntimeUpdateAlertEvent;
      expect(
        alert.scriptId,
        SourceScriptId('11111111-1111-4111-8111-111111111111'),
      );
      expect(alert.runtimeGeneration, 3);
      expect(alert.log, 'v9.0.2 修复接口异常');
      expect(
        alert.updateUrl,
        'https://source.example.com/api/script?type=lx',
      );
    });

    test('strips non-HTTPS updateUrl while preserving log', () async {
      final gateway = PigeonLxRuntimeGateway();
      addTearDown(gateway.dispose);

      final nextEvent = gateway.events.first;
      gateway.runtimeEvent(
        LxRuntimeEventDto(
          scriptId: '11111111-1111-4111-8111-111111111111',
          runtimeGeneration: 4,
          eventType: RuntimeProtocol.eventUpdateAlert,
          payloadJson:
              '{"updateMsg":"请前往官网更新","updateUrl":"javascript:alert(1)"}',
        ),
      );

      final event = await nextEvent as RuntimeUpdateAlertEvent;
      expect(event.log, '请前往官网更新');
      expect(event.updateUrl, isNull);
    });
  });

  group('SourceManagerNotifier updateAlert handling', () {
    late _FakeRecordStore store;
    late _FakeGateway gateway;
    late _FakeFileStore fileStore;
    late SourceManagerNotifier notifier;
    late SourceRecord record;
    late Map<String, dynamic>? savedSelection;

    setUp(() {
      savedSelection = null;
      record = SourceRecord(
        id: SourceScriptId('22222222-2222-4222-8222-222222222222'),
        displayName: '聆澜音源(赞助版)',
        scriptVersion: 'v9.0.1',
        scriptSha256: 'a' * 64,
        scriptFileName: '${'a' * 64}.js',
        importType: SourceImportType.localFile,
        importedAt: DateTime.utc(2026, 1, 1),
        runtimeStatus: SourceRuntimeStatus.imported,
      );
      store = _FakeRecordStore([record]);
      gateway = _FakeGateway();
      fileStore = _FakeFileStore();
      notifier = SourceManagerNotifier(
        recordStore: store,
        gateway: gateway,
        importer: SourceImporter(
          fileSource: _NoopFileSource(),
          fileStore: fileStore,
          recordStore: store,
        ),
        onlineSource: _FakeOnlineSource(record.displayName),
        fileStore: fileStore,
        saveSelection: (value) async => savedSelection = value,
      );
    });

    tearDown(() {
      notifier.dispose();
      gateway.close();
    });

    test('replaces the enabled source and saves the new selection', () async {
      await notifier.start();
      await notifier.activate(record);
      final generation = notifier.active.runtimeGeneration;

      final staged = await notifier.importFromUrl(
        Uri.parse('https://source.example.com/new.js'),
      );
      expect(staged?.status, SourceImportStatus.needsConfirmation);
      expect(notifier.active.scriptId, record.id);

      final replacement = await notifier.confirmPendingReplacement(staged!);

      expect(replacement?.scriptVersion, 'v9.0.2');
      expect(await store.byId(record.id), isNull);
      expect(notifier.state.records.single.id, replacement!.id);
      expect(notifier.active.isReady, isTrue);
      expect(notifier.active.scriptId, replacement.id);
      expect(notifier.active.runtimeGeneration, greaterThan(generation));
      expect(savedSelection, {
        'id': replacement.id.value,
        'sha': replacement.scriptSha256,
      });
    });

    test(
      'explicit upgrade enables a replacement even if the old source is off',
      () async {
        await notifier.start();
        final staged = await notifier.importFromUrl(
          Uri.parse('https://source.example.com/new.js'),
        );
        expect(staged?.status, SourceImportStatus.needsConfirmation);

        final replacement = await notifier.confirmPendingReplacement(
          staged!,
          activateReplacement: true,
        );

        expect(replacement, isNotNull);
        expect(notifier.active.isReady, isTrue);
        expect(notifier.active.scriptId, replacement!.id);
      },
    );

    test('records active updateAlert, ignores stale generation, and supports dismiss/delete', () async {
      await notifier.start();
      await notifier.activate(record);
      final gen = notifier.state.active.runtimeGeneration;

      // Stale generation should be ignored.
      gateway.emit(
        RuntimeUpdateAlertEvent(
          scriptId: record.id,
          runtimeGeneration: gen - 1,
          log: '旧代次提示',
          updateUrl: 'https://source.example.com/old.js',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.updateNotices, isEmpty);

      // Active generation alert should populate notice and pendingUpdatePrompt.
      gateway.emit(
        RuntimeUpdateAlertEvent(
          scriptId: record.id,
          runtimeGeneration: gen,
          log: '发现新版本 v9.0.2',
          updateUrl: 'https://source.example.com/new.js',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final prompt = notifier.state.pendingUpdatePrompt;
      expect(prompt, isNotNull);
      expect(prompt!.scriptName, '聆澜音源(赞助版)');
      expect(prompt.currentVersion, 'v9.0.1');
      expect(prompt.log, '发现新版本 v9.0.2');
      expect(prompt.updateUrl, 'https://source.example.com/new.js');

      // Dismissing hides pendingUpdatePrompt but keeps card notice.
      notifier.dismissUpdateNotice(record.id);
      expect(notifier.state.pendingUpdatePrompt, isNull);
      expect(notifier.state.updateNotices[record.id], isNotNull);
      expect(notifier.state.updateNotices[record.id]!.dismissed, isTrue);

      // Deleting record clears its update notice.
      await notifier.deleteRecord(record);
      expect(notifier.state.updateNotices, isEmpty);
    });

    test('persists ignored update across restarts and re-prompts on newer update', () async {
      Map<String, dynamic>? persistedDismissed;

      final first = SourceManagerNotifier(
        recordStore: store,
        gateway: gateway,
        importer: SourceImporter(
          fileSource: _NoopFileSource(),
          fileStore: fileStore,
          recordStore: store,
        ),
        fileStore: fileStore,
        loadDismissedUpdates: () async => persistedDismissed,
        saveDismissedUpdates: (value) async => persistedDismissed = value,
      );
      addTearDown(first.dispose);

      await first.start();
      await first.activate(record);
      final gen1 = first.state.active.runtimeGeneration;

      gateway.emit(
        RuntimeUpdateAlertEvent(
          scriptId: record.id,
          runtimeGeneration: gen1,
          log: '发现新版本 v9.0.2',
          updateUrl: 'https://source.example.com/v902.js',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(first.state.pendingUpdatePrompt, isNotNull);

      // User clicks Ignore -> persisted.
      first.dismissUpdateNotice(record.id, persist: true);
      await Future<void>.delayed(Duration.zero);
      expect(first.state.pendingUpdatePrompt, isNull);
      expect(persistedDismissed, isNotNull);
      expect(persistedDismissed![record.id.value], isA<String>());

      // Simulate app restart with a fresh notifier loading persisted dismissals.
      final second = SourceManagerNotifier(
        recordStore: store,
        gateway: gateway,
        importer: SourceImporter(
          fileSource: _NoopFileSource(),
          fileStore: fileStore,
          recordStore: store,
        ),
        fileStore: fileStore,
        loadDismissedUpdates: () async => persistedDismissed,
        saveDismissedUpdates: (value) async => persistedDismissed = value,
      );
      addTearDown(second.dispose);

      await second.start();
      await second.activate(record);
      final gen2 = second.state.active.runtimeGeneration;

      // Same updateAlert on next launch -> no popup, card notice still recorded.
      gateway.emit(
        RuntimeUpdateAlertEvent(
          scriptId: record.id,
          runtimeGeneration: gen2,
          log: '发现新版本 v9.0.2',
          updateUrl: 'https://source.example.com/v902.js',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(second.state.pendingUpdatePrompt, isNull);
      expect(second.state.updateNotices[record.id], isNotNull);

      // Newer updateAlert -> prompts again.
      gateway.emit(
        RuntimeUpdateAlertEvent(
          scriptId: record.id,
          runtimeGeneration: gen2,
          log: '发现新版本 v9.0.3',
          updateUrl: 'https://source.example.com/v903.js',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(second.state.pendingUpdatePrompt, isNotNull);
      expect(second.state.pendingUpdatePrompt!.log, '发现新版本 v9.0.3');
    });
  });
}

final class _FakeRecordStore implements SourceRecordStore {
  _FakeRecordStore(List<SourceRecord> initial)
    : _records = {for (final r in initial) r.id: r};

  final Map<SourceScriptId, SourceRecord> _records;

  @override
  Future<SourceRecord?> byId(SourceScriptId id) async => _records[id];

  @override
  Future<SourceRecord?> bySha256(String scriptSha256) async => _records.values
      .where((r) => r.scriptSha256 == scriptSha256)
      .firstOrNull;

  @override
  Future<int> count() async => _records.length;

  @override
  Future<void> delete(SourceScriptId id) async => _records.remove(id);

  @override
  Future<int> demoteStaleReady() async => 0;

  @override
  Future<List<SourceRecord>> loadAll() async => _records.values.toList();

  @override
  Future<void> upsert(SourceRecord record) async => _records[record.id] = record;
}

final class _FakeGateway implements LxRuntimeGateway {
  final StreamController<RuntimeEvent> _events =
      StreamController<RuntimeEvent>.broadcast();

  void emit(RuntimeEvent event) => _events.add(event);

  void close() => _events.close();

  @override
  Stream<RuntimeEvent> get events => _events.stream;

  @override
  Future<Map<String, Object?>> loadScript(LoadScriptCommand command) async => {
    'status': true,
    'sources': {
      'wy': {
        'name': 'wy',
        'type': 'music',
        'actions': ['musicUrl'],
        'qualitys': ['128k', '320k', 'flac'],
      },
    },
  };

  @override
  Future<ResolvedUrlEnvelope> requestMusicUrl(
    RequestMusicUrlCommand command,
  ) => throw UnimplementedError();

  @override
  Future<void> cancelRequest(CancelRequestCommand command) async {}

  @override
  Future<void> disposeRuntime(DisposeRuntimeCommand command) async {}
}

final class _FakeFileStore implements ScriptFileStore {
  @override
  Future<String> absolutePath(String relativeName) async => '/tmp/$relativeName';

  @override
  Future<void> delete(String relativeName) async {}

  @override
  Future<String> write(Uint8List bytes, String expectedSha256) async =>
      '$expectedSha256.js';
}

final class _NoopFileSource implements ScriptFileSource {
  @override
  Future<PickedScript?> pick() async => null;
}

final class _FakeOnlineSource implements OnlineScriptSource {
  const _FakeOnlineSource(this.name);

  final String name;

  @override
  Future<PickedScript> fetch(
    Uri uri, {
    required CancellationSignal cancellation,
  }) async => PickedScript(
    fileName: 'new.js',
    bytes: Uint8List.fromList(
      utf8.encode('''
/**
 * @name $name
 * @version v9.0.2
 */
const source = {};
'''),
    ),
  );
}
