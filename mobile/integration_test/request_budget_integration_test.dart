import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/features/sources/application/source_manager_notifier.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/infrastructure/lx/lx_runtime_providers.dart';
import 'package:noramusic/infrastructure/network/pigeon_request_scheduler.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';

RequestScope _scope(
  String id, {
  Duration budget = const Duration(seconds: 10),
}) => RequestScope(
  requestId: id,
  generation: 1,
  deadline: DateTime.now().toUtc().add(budget),
  cancellation: CancellationSignal(),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'native admits requests without client caps; honours cancellation',
    (tester) async {
      final scheduler = PigeonRequestScheduler();
      final held = <RequestTicket>[];
      try {
        for (var i = 0; i < 12; i++) {
          held.add(
            await scheduler.acquire(
              platform: 'media$i',
              uri: Uri.parse('https://media$i.example'),
              scope: _scope('m$i'),
              lane: RequestBudgetLane.media,
            ),
          );
        }
        final waiting = _scope('cancel-media');
        waiting.cancellation.cancel();
        final queued = scheduler.acquire(
          platform: 'media3',
          uri: Uri.parse('https://media3.example'),
          scope: waiting,
          lane: RequestBudgetLane.media,
        );
        final rejected = expectLater(queued, throwsA(isA<CatalogException>()));
        await rejected;
        for (var i = 0; i < 2; i++) {
          held.add(
            await scheduler.acquire(
              platform: 'catalog$i',
              uri: Uri.parse('https://catalog$i.example'),
              scope: _scope('c$i'),
            ),
          );
        }
        await expectLater(
          scheduler.acquire(
            platform: 'overflow',
            uri: Uri.parse('https://overflow.example'),
            scope: _scope('timeout', budget: Duration.zero),
          ),
          throwsA(isA<CatalogException>()),
        );
      } finally {
        for (final ticket in held) {
          await ticket.release();
          await ticket.release();
        }
      }
      final next = await scheduler.acquire(
        platform: 'after-release',
        uri: Uri.parse('https://after-release.example'),
        scope: _scope('after'),
      );
      await next.release();
    },
  );

  testWidgets('Dart and LX HTTP retain shared request ownership', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    final manager = SourceManagerNotifier(
      recordStore: container.read(sourceRecordStoreProvider),
      gateway: container.read(lxRuntimeGatewayProvider),
      importer: container.read(sourceImporterProvider),
      fileStore: container.read(scriptFileStoreProvider),
    );
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final started = Stopwatch()..start();
    final received = <int>[];
    final serverSubscription = server.listen((request) async {
      received.add(started.elapsedMilliseconds);
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"ok":true}');
      await request.response.close();
    });
    final http = HttpClient();
    try {
      await manager.start();
      final script =
          '''
/*
 * @name Budget Gate
 * @version 1.0.0
 */
lx.on('request', function() {
  return new Promise(function(resolve, reject) {
    lx.request('http://127.0.0.1:${server.port}/script', {}, function(err, response) {
      if (err) return reject(new Error(err.code || 'http error'));
      if (!response || response.status !== 200) return reject(new Error('bad response'));
      resolve('https://gate.example/audio.mp3');
    });
  });
});
lx.send('inited', {sources:{kw:{type:'music',actions:['musicUrl'],qualitys:['128k']}}});
''';
      final imported = await container
          .read(sourceImporterProvider)
          .import(
            PickedScript(
              fileName: 'budget-gate.js',
              bytes: Uint8List.fromList(utf8.encode(script)),
            ),
          );
      expect(imported.status, SourceImportStatus.imported);
      await manager.activate(imported.record!);
      expect(
        manager.state.active.phase,
        ActiveSourcePhase.ready,
        reason: manager.state.active.error?.message,
      );
      final uri = Uri.parse('http://127.0.0.1:${server.port}/dart');
      final ticket = await PigeonRequestScheduler().acquire(
        platform: 'kw',
        uri: uri,
        scope: _scope('dart'),
      );
      try {
        final request = await http.getUrl(uri);
        await (await request.close()).drain<void>();
      } finally {
        await ticket.release();
      }
      final envelope = await manager.resolveMusicUrl(
        platform: SourceCode.kw,
        quality: '128k',
        musicInfo: const {'name': 'fixture'},
      );
      expect(envelope.url, 'https://gate.example/audio.mp3');
      expect(received, hasLength(2));
      expect(received[1], greaterThanOrEqualTo(received[0]));
      await manager.deleteRecord(imported.record!);
    } finally {
      http.close(force: true);
      await serverSubscription.cancel();
      await server.close(force: true);
      manager.dispose();
      container.dispose();
      await db.close();
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
