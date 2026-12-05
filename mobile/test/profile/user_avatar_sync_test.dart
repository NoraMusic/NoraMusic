import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/features/profile/application/user_avatar_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a failed paired upload retries both files from the local cache',
    () async {
      final support = await Directory.systemTemp.createTemp(
        'nora-avatar-test-',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
      messenger.setMockMethodCallHandler(
        pathProvider,
        (_) async => support.path,
      );
      addTearDown(() async {
        messenger.setMockMethodCallHandler(pathProvider, null);
        final cache = Directory('${support.path}/user_avatars');
        if (await cache.exists()) {
          await for (final file in cache.list(followLinks: false)) {
            await file.delete();
          }
          await cache.delete();
        }
        await support.delete();
      });

      const origin = 'https://avatar.example.test/';
      final store = CloudStore(NativeDatabase.memory());
      final secrets = _TestSecrets({
        'cloud-config': origin,
        'session:${stableId(origin)}': jsonEncode({
          'account': {'id': 'avatar-user'},
          'session': {
            'expiresAt': DateTime.now()
                .add(const Duration(hours: 1))
                .toIso8601String(),
            'accessToken': 'test-session',
          },
        }),
      });
      final cropped = Uint8List.fromList(utf8.encode('cropped image bytes'));
      final original = Uint8List.fromList(utf8.encode('original image bytes'));
      final server = _AvatarServer(cropped, original);
      final http = isolatedDio()..httpClientAdapter = server;
      final cloud = CloudRepository(store, secrets, http: http);
      addTearDown(cloud.dispose);
      await cloud.ready;
      expect(cloud.loggedIn, isTrue);

      ProviderContainer openProfile() => ProviderContainer(
        overrides: [cloudRepositoryProvider.overrideWithValue(cloud)],
      );
      final first = openProfile();
      try {
        await first
            .read(userAvatarProvider.notifier)
            .uploadAvatarImages(cropped: cropped, original: original);
        final state = first.read(userAvatarProvider);
        expect(state.syncState, UserAvatarSyncState.pendingUpload);
        expect(state.customBytes, cropped);
        expect(state.originalBytes, original);
      } finally {
        first.dispose();
      }

      server.online = true;
      final reopened = openProfile();
      addTearDown(reopened.dispose);
      final synced = Completer<UserAvatarState>();
      final subscription = reopened.listen(userAvatarProvider, (_, next) {
        if (next.syncState == UserAvatarSyncState.synced &&
            !synced.isCompleted) {
          synced.complete(next);
        }
      });
      addTearDown(subscription.close);
      final state = await synced.future.timeout(const Duration(seconds: 5));
      expect(server.uploads, 2);
      expect(state.customBytes, cropped);
      expect(state.originalBytes, original);
    },
  );
}

class _TestSecrets implements SecretStore {
  _TestSecrets(this.values);
  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

class _AvatarServer implements HttpClientAdapter {
  _AvatarServer(this.cropped, this.original);
  final Uint8List cropped;
  final Uint8List original;
  bool online = false;
  int uploads = 0;
  int? _firstTimestamp;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.path == '/api/v1/account') {
      return _json({
        'data': {'id': 'avatar-user'},
      }, 200);
    }
    expect(options.uri.path, '/api/v1/account/avatar/images');
    expect(options.method, 'PUT');
    uploads++;

    final body = await requestStream!.fold(
      BytesBuilder(),
      (bytes, chunk) => bytes..add(chunk),
    );
    final form = latin1.decode(body.takeBytes());
    expect(form, contains('name="file";'));
    expect(form, contains('\r\n\r\n${latin1.decode(cropped)}\r\n'));
    expect(form, contains('name="original";'));
    expect(form, contains('\r\n\r\n${latin1.decode(original)}\r\n'));
    final updatedAt = int.parse(
      options.headers['X-Nora-Avatar-Updated-At'] as String,
    );
    expect(updatedAt, _firstTimestamp ??= updatedAt);
    if (!online) {
      return _json({
        'error': {'code': 'OFFLINE'},
      }, 503);
    }
    final avatar = {
      'kind': 'custom',
      'hash': sha256.convert(cropped).toString(),
      'originalHash': sha256.convert(original).toString(),
      'updatedAt': updatedAt,
    };
    return _json({
      'data': {
        'avatar': avatar,
        'account': {'id': 'avatar-user', 'avatar': avatar},
      },
    }, 200);
  }

  ResponseBody _json(Map<String, Object> data, int status) =>
      ResponseBody.fromString(jsonEncode(data), status);

  @override
  void close({bool force = false}) {}
}
