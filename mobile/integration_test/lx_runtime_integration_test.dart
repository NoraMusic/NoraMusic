import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/features/sources/application/source_manager_notifier.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/infrastructure/lx/lx_runtime_providers.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';

/// 设备门禁：走真实 Pigeon 通道与 :lx_runtime 独立进程里的 QuickJS，
/// 不使用任何 fake。脚本内容与 skills 约定的 preload 契约一致。
const _okScript = '''
/*
 * @name   Gate OK KW
 * @version 1.0.0
 */
lx.on('request', function (ctx) {
  if (ctx.action !== 'musicUrl') return Promise.reject(new Error('unsupported action'));
  if (ctx.info.type !== '128k') throw new Error('missing info.type');
  if (ctx.info.musicInfo.songmid !== '100001') throw new Error('missing info.musicInfo.songmid');
  return Promise.resolve('https://gate.example.com/audio/ok.mp3?q=' + encodeURIComponent(JSON.stringify(ctx.info)));
});
lx.send('inited', {
  sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k'] } }
});
''';

const _utilsCryptoScript = '''
/*
 * @name   Gate Utils Crypto
 * @description Metadata compatibility
 * @version 1.0.0
 */
if (lx.currentScriptInfo.name !== 'Gate Utils Crypto' ||
    lx.currentScriptInfo.description !== 'Metadata compatibility' ||
    lx.currentScriptInfo.rawScript !== undefined) {
  throw new Error('lx.currentScriptInfo mismatch');
}
if (lx.utils.crypto.md5('NoraMusic') !== '92aa7895af97c7e830f8ad4e47915778') {
  throw new Error('lx.utils.crypto.md5 mismatch');
}
var bytes = lx.utils.buffer.from('hello');
if (lx.utils.buffer.bufToString(bytes, 'base64') !== 'aGVsbG8=') {
  throw new Error('lx.utils.buffer mismatch');
}
lx.on('request', function () {
  return Promise.resolve('https://gate.example.com/audio/utils.mp3');
});
lx.send('inited', {
  sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] } }
});
''';

const _badHandshakeScript = '''
/*
 * @name   Gate Bad Handshake
 * @version 1.0.0
 */
lx.on('request', function () { return Promise.resolve('https://gate.example.com/x.mp3'); });
lx.send('inited', { sources: {} });
''';

const _deadLoopScript = '''
/*
 * @name   Gate Dead Loop
 * @version 1.0.0
 */
lx.on('request', function () {
  while (true) { /* 死循环：只能靠 watchdog 杀 :lx_runtime 进程回收 */ }
});
lx.send('inited', { sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] } } });
''';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late SourceManagerNotifier manager;

  Future<void> boot() async {
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(
          AppDatabase.forTesting(NativeDatabase.memory()),
        ),
      ],
    );
    addTearDown(container.dispose);
    manager = SourceManagerNotifier(
      recordStore: container.read(sourceRecordStoreProvider),
      gateway: container.read(lxRuntimeGatewayProvider),
      importer: container.read(sourceImporterProvider),
      fileStore: container.read(scriptFileStoreProvider),
    );
    addTearDown(manager.dispose);
    await manager.start();
  }

  Future<void> waitForPhase(
    bool Function(ActiveSourcePhase) done, {
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (!done(manager.state.active.phase)) {
      if (DateTime.now().isAfter(deadline)) {
        fail('phase stuck at ${manager.state.active.phase}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  testWidgets('import -> activate -> resolve against real QuickJS runtime', (
    tester,
  ) async {
    await boot();
    final result = await container
        .read(sourceImporterProvider)
        .import(
          PickedScript(
            fileName: 'ok_kw.js',
            bytes: Uint8List.fromList(utf8.encode(_okScript)),
          ),
        );
    expect(result.status, SourceImportStatus.imported);
    final record = result.record!;
    expect(record.scriptFileName, endsWith('.js'));

    await manager.activate(record);
    await waitForPhase(
      (p) => p == ActiveSourcePhase.ready || p == ActiveSourcePhase.failed,
    );
    expect(
      manager.state.active.phase,
      ActiveSourcePhase.ready,
      reason: manager.state.active.error?.message,
    );
    expect(manager.state.active.platforms.map((c) => c.value), contains('kw'));

    final envelope = await manager.resolveMusicUrl(
      platform: SourceCode.kw,
      quality: '128k',
      musicInfo: const {'name': 'gate', 'songmid': '100001'},
    );
    expect(envelope.url, startsWith('https://gate.example.com/audio/ok.mp3'));
    expect(envelope.quality, '128k');
    expect(jsonDecode(Uri.parse(envelope.url).queryParameters['q']!), {
      'type': '128k',
      'musicInfo': {'name': 'gate', 'songmid': '100001'},
    });
  });

  testWidgets('real LX utils crypto and buffer compatibility', (tester) async {
    await boot();
    final result = await container
        .read(sourceImporterProvider)
        .import(
          PickedScript(
            fileName: 'utils_crypto_kw.js',
            bytes: Uint8List.fromList(utf8.encode(_utilsCryptoScript)),
          ),
        );
    expect(result.status, SourceImportStatus.imported);

    await manager.activate(result.record!);
    await waitForPhase(
      (p) => p == ActiveSourcePhase.ready || p == ActiveSourcePhase.failed,
    );
    expect(
      manager.state.active.phase,
      ActiveSourcePhase.ready,
      reason: manager.state.active.error?.message,
    );
  });

  testWidgets('LX HTTP bridge follows a loopback plaintext redirect', (
    tester,
  ) async {
    final server = await HttpServer.bind(InternetAddress('127.0.0.2'), 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      if (request.uri.path == '/start') {
        request.response
          ..statusCode = HttpStatus.found
          ..headers.set(
            HttpHeaders.locationHeader,
            'http://127.0.0.2:${server.port}/music',
          )
          ..close();
      } else {
        request.response
          ..headers.contentType = ContentType.text
          ..write('https://gate.example.com/audio/local.mp3')
          ..close();
      }
    });
    await boot();
    final script =
        '''
/*
 * @name Gate Local HTTP
 * @version 1.0.0
 */
lx.on('request', function () {
  return new Promise(function (resolve, reject) {
    lx.request('http://127.0.0.2:${server.port}/start', {}, function (err, response, body) {
      if (err) reject(new Error(err.message));
      else resolve(body);
    });
  });
});
lx.send('inited', {
  sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] } }
});
''';
    final result = await container
        .read(sourceImporterProvider)
        .import(
          PickedScript(
            fileName: 'local_http_kw.js',
            bytes: Uint8List.fromList(utf8.encode(script)),
          ),
        );
    expect(result.status, SourceImportStatus.imported);
    await manager.activate(result.record!);
    await waitForPhase(
      (p) => p == ActiveSourcePhase.ready || p == ActiveSourcePhase.failed,
    );
    expect(manager.state.active.phase, ActiveSourcePhase.ready);

    final envelope = await manager.resolveMusicUrl(
      platform: SourceCode.kw,
      quality: '128k',
      musicInfo: const {'name': 'local'},
    );
    expect(envelope.url, 'https://gate.example.com/audio/local.mp3');
  });

  testWidgets('LX request parses JSON responses for source scripts', (
    tester,
  ) async {
    final server = await HttpServer.bind(InternetAddress('127.0.0.2'), 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      request.response
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'code': 0,
            'data': {'url': 'https://gate.example.com/audio/json.mp3'},
          }),
        )
        ..close();
    });
    await boot();
    final script =
        '''
/*
 * @name Gate JSON Response
 * @version 1.0.0
 */
lx.on('request', function () {
  return new Promise(function (resolve, reject) {
    lx.request('http://127.0.0.2:${server.port}/music', {}, function (err, response, body) {
      if (err) return reject(new Error(err.message));
      if (!response || response.statusCode !== 200 || body !== response.body ||
          body.code !== 0 || typeof body.data.url !== 'string') {
        return reject(new Error('LX JSON response mismatch'));
      }
      resolve(body.data.url);
    });
  });
});
lx.send('inited', {
  sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] } }
});
''';
    final result = await container
        .read(sourceImporterProvider)
        .import(
          PickedScript(
            fileName: 'json_response_kw.js',
            bytes: Uint8List.fromList(utf8.encode(script)),
          ),
        );
    expect(result.status, SourceImportStatus.imported);
    await manager.activate(result.record!);
    await waitForPhase(
      (p) => p == ActiveSourcePhase.ready || p == ActiveSourcePhase.failed,
    );
    expect(manager.state.active.phase, ActiveSourcePhase.ready);

    final envelope = await manager.resolveMusicUrl(
      platform: SourceCode.kw,
      quality: '128k',
      musicInfo: const {'name': 'json'},
    );
    expect(envelope.url, 'https://gate.example.com/audio/json.mp3');
  });

  testWidgets('empty sources handshake fails without crashing the runtime', (
    tester,
  ) async {
    await boot();
    final result = await container
        .read(sourceImporterProvider)
        .import(
          PickedScript(
            fileName: 'bad_handshake.js',
            bytes: Uint8List.fromList(utf8.encode(_badHandshakeScript)),
          ),
        );
    expect(result.status, SourceImportStatus.imported);

    await manager.activate(result.record!);
    await waitForPhase(
      (p) => p == ActiveSourcePhase.ready || p == ActiveSourcePhase.failed,
    );
    expect(manager.state.active.phase, ActiveSourcePhase.failed);
    expect(manager.state.active.error, isNotNull);
  });

  testWidgets(
    'dead-loop script is reclaimed by watchdog, late result discarded',
    (tester) async {
      await boot();
      final result = await container
          .read(sourceImporterProvider)
          .import(
            PickedScript(
              fileName: 'dead_loop.js',
              bytes: Uint8List.fromList(utf8.encode(_deadLoopScript)),
            ),
          );
      expect(result.status, SourceImportStatus.imported);

      await manager.activate(result.record!);
      await waitForPhase(
        (p) => p == ActiveSourcePhase.ready || p == ActiveSourcePhase.failed,
      );
      expect(
        manager.state.active.phase,
        ActiveSourcePhase.ready,
        reason: 'handshake should succeed before the dead loop is reached',
      );

      Object? error;
      try {
        await manager.resolveMusicUrl(
          platform: SourceCode.kw,
          quality: '128k',
          musicInfo: const {'name': 'gate'},
        );
      } catch (e) {
        error = e;
      }
      expect(
        error,
        isNotNull,
        reason: 'dead loop must surface as an error, never hang',
      );
      await waitForPhase(
        (p) => p == ActiveSourcePhase.failed || p == ActiveSourcePhase.ready,
        timeout: const Duration(seconds: 35),
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
