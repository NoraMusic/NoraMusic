import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/data/theme/remote_theme_access.dart';
import 'package:noramusic/features/theme_store/data/theme_store_repository.dart';
import 'package:noramusic/theme/theme_package.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../cloud/test_support.dart';

class TestPaths extends PathProviderPlatform {
  TestPaths(this.root);
  final String root;
  @override
  Future<String> getTemporaryPath() async => root;
  @override
  Future<String> getApplicationDocumentsPath() async => root;
}

List<int> archiveBytes({Map<String, String> extra = const {}}) {
  final archive = Archive();
  final files = {
    'manifest.json': jsonEncode({
      'schemaVersion': 2,
      'id': 'user-theme',
      'name': 'User theme',
      'description': 'Uploaded by a user',
      'version': '1.0.0',
      'author': {'name': 'User'},
    }),
    'theme.json': jsonEncode({
      'id': 'user-theme',
      'name': 'User theme',
      'colors': {'canvas': '#fafafa', 'accent': '#225533'},
    }),
    ...extra,
  };
  for (final e in files.entries) {
    final bytes = utf8.encode(e.value);
    archive.addFile(ArchiveFile(e.key, bytes.length, bytes));
  }
  return ZipEncoder().encode(archive)!;
}

Map<String, dynamic> caps({
  String access = 'anonymous',
  String offline = 'allow',
}) => {
  'service': 'noramusic',
  'apiVersion': 'v1',
  'serverInstanceId': 'test-instance',
  'themes': {
    'enabled': true,
    'access': access,
    'offlinePolicy': offline,
    'schemaVersions': [2],
  },
};
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late CloudRepository cloud;
  late FakeAdapter adapter;
  late Directory dir;
  late PathProviderPlatform previous;
  Future<void> setup(
    Responder responder, {
    bool configured = true,
    bool loggedIn = false,
  }) async {
    dir = await Directory.systemTemp.createTemp('nora-theme-test-');
    previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = TestPaths(dir.path);
    final secrets = MemorySecrets();
    final base = serviceBase('https://test.example.invalid/nora/');
    if (configured) secrets.values['cloud-config'] = base.toString();
    if (loggedIn)
      secrets.values['session:${stableId(base.toString())}'] = jsonEncode(
        loginData(),
      );
    final http = isolatedDio();
    adapter = FakeAdapter(responder);
    http.httpClientAdapter = adapter;
    cloud = CloudRepository(
      CloudStore(NativeDatabase.memory()),
      secrets,
      http: http,
    );
    await cloud.ready;
    addTearDown(() async {
      cloud.dispose();
      PathProviderPlatform.instance = previous;
      await dir.delete(recursive: true);
    });
  }

  test(
    'unconfigured store makes no request and returns connection state',
    () async {
      await setup(
        (_) => throw StateError('no network expected'),
        configured: false,
      );
      await expectLater(
        BackendThemeStoreRepository(cloud).fetchThemes(),
        throwsA(
          isA<ServiceFailure>().having(
            (e) => e.code,
            'code',
            'CLOUD_NOT_CONFIGURED',
          ),
        ),
      );
      expect(adapter.requests, isEmpty);
    },
  );
  test('login requirement and unsupported backend are explicit', () async {
    await setup((_) => success(caps(access: 'login')));
    await expectLater(
      BackendThemeStoreRepository(cloud).fetchThemes(),
      throwsA(
        isA<ServiceFailure>().having((e) => e.code, 'code', 'NEEDS_LOGIN'),
      ),
    );
    expect(adapter.requests.length, 1);
    adapter = FakeAdapter(
      (_) => success({'service': 'noramusic', 'apiVersion': 'v1'}),
    );
    cloud.http.httpClientAdapter = adapter;
    await expectLater(
      BackendThemeStoreRepository(cloud).fetchThemes(),
      throwsA(
        isA<ServiceFailure>().having(
          (e) => e.code,
          'code',
          'THEMES_UNSUPPORTED',
        ),
      ),
    );
  });
  test('downloads only current backend path, verifies checksum, installs in namespace', () async {
    final raw = archiveBytes();
    final hash = sha256.convert(raw).toString();
    await setup((r) {
      if (r.uri.path.endsWith('/capabilities')) return success(caps());
      if (r.uri.path.endsWith('/themes'))
        return success({
          'items': [
            {
              'id': 'thm_abcdef',
              'packageId': 'user-theme',
              'name': 'My theme',
              'author': 'User',
              'version': '1.0.0',
              'sha256': hash,
              'sizeBytes': raw.length,
              'downloadUrl': 'https://evil.invalid/steal',
              'isPackage': true,
            },
          ],
        });
      expect(
        r.uri.toString(),
        'https://test.example.invalid/nora/api/v1/themes/thm_abcdef/versions/1.0.0/download',
      );
      expect(r.headers.containsKey('Authorization'), isFalse);
      return ResponseBody.fromBytes(raw, 200);
    });
    final repo = BackendThemeStoreRepository(cloud);
    final items = await repo.fetchThemes();
    expect(items.single.id, startsWith('remote_'));
    final downloaded = await repo.downloadTheme(items.single.id);
    final file = File(downloaded.substring(7));
    expect(await file.readAsBytes(), raw);
    final installed = await ThemePackageLoader.extractThemePackage(
      file,
      items.single.id,
    );
    expect(await File('${installed.path}/theme.json').exists(), isTrue);
    expect(
      await Directory('${dir.path}/themes')
          .list()
          .where((x) => x.path.contains('.theme-staging'))
          .isEmpty,
      isTrue,
    );
  });
  test('corrupted download never creates a cached file', () async {
    final raw = archiveBytes();
    await setup((r) {
      if (r.uri.path.endsWith('/capabilities')) return success(caps());
      if (r.uri.path.endsWith('/themes'))
        return success({
          'items': [
            {
              'id': 'thm_abcdef',
              'name': 'Theme',
              'version': '1.0.0',
              'sha256': '0' * 64,
              'sizeBytes': raw.length,
              'downloadUrl': 'ignored',
            },
          ],
        });
      return ResponseBody.fromBytes(raw, 200);
    });
    final repo = BackendThemeStoreRepository(cloud);
    final item = (await repo.fetchThemes()).single;
    await expectLater(
      repo.downloadTheme(item.id),
      throwsA(
        isA<ServiceFailure>().having(
          (e) => e.code,
          'code',
          'THEME_CHECKSUM_MISMATCH',
        ),
      ),
    );
    expect(await dir.list().isEmpty, isTrue);
  });
  test('switching backend invalidates a stale catalog download', () async {
    final raw = archiveBytes();
    await setup(
      (r) => r.uri.path.endsWith('/capabilities')
          ? success(caps())
          : success({
              'items': [
                {
                  'id': 'thm_abcdef',
                  'name': 'Theme',
                  'version': '1.0.0',
                  'sha256': sha256.convert(raw).toString(),
                  'sizeBytes': raw.length,
                  'downloadUrl': 'ignored',
                },
              ],
            }),
    );
    final repo = BackendThemeStoreRepository(cloud);
    final item = (await repo.fetchThemes()).single;
    await cloud.configure('https://other.example.invalid/');
    await expectLater(
      repo.downloadTheme(item.id),
      throwsA(isA<ServiceFailure>().having((e) => e.code, 'code', 'CANCELLED')),
    );
    expect(adapter.requests.length, 2);
  });
  test(
    'offline allowance differs from strict and never ignores withdrawal',
    () async {
      await setup(
        (r) => throw DioException(
          requestOptions: r,
          type: DioExceptionType.connectionError,
        ),
      );
      final access = RemoteThemeAccess(cloud);
      final meta = <String, dynamic>{
        'base': cloud.base.toString(),
        'instanceId': 'test-instance',
        'serverThemeId': 'thm_abcdef',
        'version': '1.0.0',
        'sha256': '0' * 64,
        'offlinePolicy': 'allow',
      };
      await access.validate(meta);
      meta['offlinePolicy'] = 'strict';
      await expectLater(access.validate(meta), throwsA(isA<ServiceFailure>()));
      meta['offlinePolicy'] = 'allow';
      cloud.http.httpClientAdapter = FakeAdapter(
        (r) => r.uri.path.endsWith('/capabilities')
            ? success(caps())
            : failure('THEME_UNAVAILABLE', 410),
      );
      await expectLater(
        access.validate(meta),
        throwsA(
          isA<ServiceFailure>().having(
            (e) => e.code,
            'code',
            'THEME_UNAVAILABLE',
          ),
        ),
      );
    },
  );
  test('archive rejects traversal, duplicate paths, scripts, external assets and expansion bombs', () {
    for (final extra in [
      {'../escape.png': 'x'},
      {'scripts/main.lua': 'x'},
      {
        'theme.json': '{"colors":{"canvas":"#ffffff"},"backgroundImage":"https://evil.invalid/x"}',
      },
      {'THEME.JSON': '{}'},
      {'huge.png': 'a' * 1000000},
    ]) {
      expect(
        () => ThemePackageLoader.validateStaticArchive(
          archiveBytes(extra: extra),
        ),
        throwsA(isA<FormatException>()),
      );
    }
    for (final name in ['../x', '/x', r'a\x', 'a:x', 'a/../x']) {
      expect(ThemePackageLoader.safeRelativePath(name), isFalse);
    }
    expect(
      ThemePackageLoader.safeRelativePath('assets/background0.png'),
      isTrue,
    );
  });
}
