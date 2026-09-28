import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';

import 'test_support.dart';

void main() {
  late CloudRepository repo;
  late MemorySecrets secrets;
  late FakeAdapter adapter;
  ServiceCall call() {
    final c = ServiceCall();
    addTearDown(c.finish);
    return c;
  }

  Future<void> setup(Responder respond, {bool login = true}) async {
    secrets = MemorySecrets();
    final base = serviceBase('https://cloud.example.invalid/music/');
    secrets.values['cloud-config'] = base.toString();
    if (login) {
      secrets.values['session:${stableId(base.toString())}'] = jsonEncode(
        loginData(),
      );
    }
    final dio = isolatedDio();
    adapter = FakeAdapter(respond);
    dio.httpClientAdapter = adapter;
    repo = CloudRepository(
      CloudStore(NativeDatabase.memory()),
      secrets,
      http: dio,
    );
    await repo.ready;
    addTearDown(repo.dispose);
  }

  test(
    'URLs preserve prefixes and reject credentials and encoded traversal',
    () {
      for (final suffix in ['', '/', '///']) {
        final base = serviceBase('https://example.invalid/nora$suffix');
        expect(
          endpoint(base, ['api', 'v1', 'share', 'id x']).toString(),
          'https://example.invalid/nora/api/v1/share/id%20x',
        );
        expect(serviceBase(base.toString()), base);
      }
      for (final value in [
        'https://u:p@example.invalid/',
        'https://example.invalid/?x=1',
        'https://example.invalid/#x',
        'https://example.invalid/a/../b',
        'https://example.invalid/a/%2e%2e/b',
        'https://example.invalid/a%2fb',
        'https://example.invalid/%252e%252e/',
        'https://example.invalid/a//b',
        'http://example.invalid',
      ]) {
        expect(
          () => serviceBase(value),
          throwsA(isA<ServiceFailure>()),
          reason: value,
        );
      }
    },
  );

  test('debug builds accept plaintext http for LAN and loopback hosts', () {
    // kDebugMode is true under flutter_test, so private-range http is allowed.
    for (final value in [
      'http://127.0.0.1:8090',
      'http://10.103.1.103:8090',
      'http://192.168.1.5/',
      'http://172.16.0.9/music',
      'http://localhost:8090',
    ]) {
      expect(serviceBase(value).scheme, 'http', reason: value);
    }
    // Public hosts stay https-only even in debug.
    expect(
      () => serviceBase('http://example.invalid/'),
      throwsA(isA<ServiceFailure>()),
    );
  });

  test('cloud accepts public HTTP and persists the selected scheme', () async {
    await setup((r) {
      expect(
        r.uri.toString(),
        'http://cloud.example.invalid:8080/nora/api/v1/health',
      );
      return success({'service': 'noramusic', 'apiVersion': 'v1'});
    }, login: false);
    final result = await repo.probe(
      'http://cloud.example.invalid:8080/nora',
      call(),
    );
    expect(result['apiVersion'], 'v1');
    expect(repo.base!.scheme, 'https', reason: 'probe must not save');
    await repo.configure('http://cloud.example.invalid:8080/nora');
    expect(repo.base.toString(), 'http://cloud.example.invalid:8080/nora/');
    expect(secrets.values['cloud-config'], repo.base.toString());
  });

  test(
    'registration sends invite, saves secure session and preserves subpath',
    () async {
      await setup((r) {
        expect(r.uri.path, '/music/api/v1/auth/register');
        expect(r.data['inviteCode'], 'fixture-invite');
        expect(r.headers.containsKey('Authorization'), isFalse);
        return success(loginData(), status: 201);
      }, login: false);
      await repo.authenticate(
        'test@example.invalid',
        'fixture-password',
        call(),
        invite: 'fixture-invite',
      );
      expect(repo.loggedIn, isTrue);
      expect(
        secrets.values.keys.where((k) => k.startsWith('session:')),
        hasLength(1),
      );
    },
  );

  test('missing or incorrect invitation is not a successful account', () async {
    await setup(
      (r) => failure(
        r.data['inviteCode'] == ''
            ? 'INVITE_CODE_REQUIRED'
            : 'INVITE_CODE_INVALID',
        403,
      ),
      login: false,
    );
    for (final invitation in ['', 'incorrect-fixture']) {
      await expectLater(
        repo.authenticate(
          'test@example.invalid',
          'fixture-password',
          call(),
          invite: invitation,
        ),
        throwsA(isA<ServiceFailure>()),
      );
      expect(repo.loggedIn, isFalse);
    }
  });

  test('concurrent unauthorized requests share one refresh', () async {
    var refreshes = 0;
    await setup((r) async {
      if (r.uri.path.endsWith('/auth/refresh')) {
        refreshes++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final data = loginData();
        (data['session'] as Map)['accessToken'] = 'fixture-new-access';
        return success({'session': data['session'], 'accountId': 'user-1'});
      }
      return r.headers['Authorization'] == 'Bearer fixture-new-access'
          ? success({'id': 'user-1'})
          : failure('AUTH_EXPIRED', 401);
    });
    await Future.wait([
      repo.request('GET', ['account'], call()),
      repo.request('GET', ['account'], call()),
    ]);
    expect(refreshes, 1);
    expect(repo.loggedIn, isTrue);
  });

  test(
    'refresh network error preserves stored session; rejection clears it',
    () async {
      var reject = false;
      await setup((r) {
        if (r.uri.path.endsWith('/refresh')) {
          if (reject) return failure('AUTH_EXPIRED', 401);
          throw DioException(
            requestOptions: r,
            type: DioExceptionType.connectionTimeout,
          );
        }
        return failure('AUTH_EXPIRED', 401);
      });
      await expectLater(
        repo.request('GET', ['account'], call()),
        throwsA(isA<ServiceFailure>()),
      );
      expect(repo.loggedIn, isTrue);
      reject = true;
      await expectLater(
        repo.request('GET', ['account'], call()),
        throwsA(isA<ServiceFailure>()),
      );
      expect(repo.loggedIn, isFalse);
      expect(
        secrets.values.keys.where((k) => k.startsWith('session:')),
        isEmpty,
      );
    },
  );

  test(
    'server switch cancels late responses and retains local playlists',
    () async {
      final pending = Completer<ResponseBody>();
      await setup((_) => pending.future);
      await repo.saveLocalPlaylist(playlist());
      final request = repo.request('GET', ['account'], call());
      final expectation = expectLater(request, throwsA(isA<ServiceFailure>()));
      await Future<void>.delayed(Duration.zero);
      await repo.configure('https://other.example.invalid/');
      pending.complete(success({'id': 'old-user'}));
      await expectation;
      expect(repo.loggedIn, isFalse);
      expect(await repo.localPlaylists(), hasLength(1));
    },
  );

  test(
    'retry uses the same outbox operation and applies server ID atomically',
    () async {
      var fails = true;
      final ids = <String>[];
      await setup((r) {
        final ops = r.data['operations'] as List;
        ids.add(ops.single['operationId'] as String);
        if (fails) {
          throw DioException(
            requestOptions: r,
            type: DioExceptionType.connectionError,
          );
        }
        return success({
          'ackedOperationIds': ids.take(1).toList(),
          'entityLinks': [
            {'localId': 'local-1', 'remoteId': 'pl-1'},
          ],
          'changes': [
            {
              'entityId': 'pl-1',
              'operation': 'upsert',
              'payload': playlist(id: 'pl-1', version: 1),
            },
          ],
          'conflicts': [],
          'nextCursor': 1,
        });
      });
      await repo.savePlaylist(playlist());
      await expectLater(
        repo.synchronize(call()),
        throwsA(isA<ServiceFailure>()),
      );
      expect(await repo.playlists(), hasLength(1));
      fails = false;
      await repo.synchronize(call());
      expect(ids[0], ids[1]);
      expect((await repo.playlists()).single['id'], 'pl-1');
      expect(await repo.store.list('outbox:${repo.partition}'), isEmpty);
    },
  );

  test('conflict keeps local draft and remote snapshot, explicit resolution rekeys', () async {
    await setup((r) {
      final op = (r.data['operations'] as List).single as Map;
      return success({
        'ackedOperationIds': [],
        'entityLinks': [],
        'changes': [
          {
            'entityId': 'pl-1',
            'operation': 'upsert',
            'payload': {...playlist(id: 'pl-1', version: 2), 'title': 'Remote'},
          },
        ],
        'conflicts': [
          {
            'operationId': op['operationId'],
            'entityId': 'pl-1',
            'serverVersion': 2,
          },
        ],
        'nextCursor': 2,
      });
    });
    await repo.savePlaylist(playlist(id: 'pl-1', version: 1));
    await repo.synchronize(call());
    expect((await repo.playlists()).single['title'], 'Test playlist');
    final conflict = (await repo.conflicts()).single;
    await repo.resolveConflict(conflict, keepLocal: true);
    final op = (await repo.store.list('outbox:${repo.partition}')).single;
    expect(op['baseVersion'], 2);
    expect(op['operationId'], isNot(conflict['operationId']));
    expect(await repo.conflicts(), isEmpty);
  });

  test(
    'logout offline clears secure session without deleting drafts',
    () async {
      await setup((r) => throw DioException(requestOptions: r));
      final p = repo.partition;
      await repo.savePlaylist(playlist());
      expect(await repo.logout(), isFalse);
      expect(repo.loggedIn, isFalse);
      expect(await repo.store.list('outbox:$p'), hasLength(1));
    },
  );

  test('expired cursor snapshot retains unsent drafts and records deletion conflict', () async {
    await setup((r) {
      expect(r.uri.path, '/music/api/v1/sync/snapshot');
      return success({
        'cursor': 99,
        'playlists': [playlist(id: 'remote-1', version: 3)],
      });
    });
    await repo.savePlaylist(playlist(id: 'new-local'));
    await repo.savePlaylist(playlist(id: 'deleted-remote', version: 1));
    await repo.rebuildMirror(call());
    expect(
      (await repo.playlists()).map((p) => p['id']),
      containsAll(['new-local', 'deleted-remote', 'remote-1']),
    );
    expect((await repo.conflicts()).single['deleted'], isTrue);
    expect((await repo.store.get('cursor', repo.partition!))!['value'], 99);
    expect(await repo.store.list('outbox:${repo.partition}'), hasLength(2));
  });
}
