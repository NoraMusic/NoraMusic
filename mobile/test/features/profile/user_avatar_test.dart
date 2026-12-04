import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/features/profile/application/user_avatar_presets.dart';
import 'package:noramusic/features/profile/application/user_avatar_provider.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_picker_sheet.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_widget.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

import '../player/playback_test_support.dart' show FakeCloud, MemorySecrets;

class _AvatarEndpoint implements HttpClientAdapter {
  static const account = {'id': 'alice'};

  bool online = true;
  final uploadTimes = <int?>[];
  int get uploads => uploadTimes.length;
  Map<String, dynamic>? _avatar;

  void setRemotePreset(String presetId, {required int updatedAt}) {
    _avatar = {'kind': 'preset', 'presetId': presetId, 'updatedAt': updatedAt};
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final uploading = options.method == 'PUT';
    expect(
      options.uri.path,
      uploading ? '/api/v1/account/avatar' : '/api/v1/account',
    );
    final header = options.headers['X-Nora-Avatar-Updated-At'];
    final updatedAt = header is String ? int.parse(header) : null;
    if (uploading) uploadTimes.add(updatedAt);
    if (!online) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'Offline',
      );
    }
    if (uploading) {
      final presetId = (options.data as Map)['presetId'] as String;
      if (updatedAt == null ||
          updatedAt > (_avatar?['updatedAt'] as int? ?? 0)) {
        setRemotePreset(
          presetId,
          updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
        );
      }
    }
    final updatedAccount = {...account, 'avatar': _avatar};
    return ResponseBody.fromString(
      jsonEncode({
        'data': uploading
            ? {'avatar': _avatar, 'account': updatedAccount}
            : updatedAccount,
      }),
      200,
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _pickerApp(
  ThemeData theme, {
  double textScale = 1,
  bool disableAnimations = false,
}) => MaterialApp(
  theme: theme,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: disableAnimations,
    ),
    child: child!,
  ),
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => GestureDetector(
          onTap: () => showUserAvatarPickerSheet(context),
          child: const UserAvatarWidget(size: 44),
        ),
      ),
    ),
  ),
);

void main() {
  test(
    'built-in avatar presets have unique IDs and deterministic defaults',
    () {
      expect(kBuiltInUserAvatars.length, greaterThanOrEqualTo(12));
      final ids = kBuiltInUserAvatars.map((p) => p.id).toSet();
      expect(ids.length, kBuiltInUserAvatars.length);

      final first = stableDefaultAvatarPreset('usr_demo_001');
      final second = stableDefaultAvatarPreset('usr_demo_001');
      expect(first.id, second.id);

      final next = randomUserAvatarPreset(
        excludeId: first.id,
        rng: math.Random(42),
      );
      expect(next.id, isNot(first.id));
    },
  );

  group('signed-in avatar sync', () {
    late _AvatarEndpoint endpoint;
    late CloudRepository cloud;
    late ProviderContainer container;
    late UserAvatarNotifier notifier;

    setUp(() async {
      endpoint = _AvatarEndpoint();
      cloud = CloudRepository(
        CloudStore(NativeDatabase.memory()),
        MemorySecrets(),
        http: Dio()..httpClientAdapter = endpoint,
      );
      addTearDown(cloud.dispose);
      await cloud.ready;
      cloud
        ..base = Uri.https('avatar.example.test')
        ..account = _AvatarEndpoint.account
        ..session = {'expiresAt': DateTime.utc(2099).toIso8601String()};
      container = ProviderContainer.test(
        overrides: [cloudRepositoryProvider.overrideWithValue(cloud)],
      );
      notifier = container.read(userAvatarProvider.notifier);
      await notifier.retrySync();
    });

    test(
      'an account notification from PUT completes a single upload',
      () async {
        await notifier.selectPreset('moon_indigo');

        expect(
          container.read(userAvatarProvider).syncState,
          UserAvatarSyncState.synced,
        );
        expect(endpoint.uploads, 1);
        final saved = await cloud.store.get('user-avatar', cloud.partition!);
        expect(saved?['presetId'], 'moon_indigo');
        expect(saved?['pendingUpload'], isFalse);
        expect(saved?['updatedAt'], endpoint.uploadTimes.single);
      },
    );

    test('an offline change stays local and syncs when retried', () async {
      endpoint.online = false;
      await notifier.selectPreset('moon_indigo');

      final pending = container.read(userAvatarProvider);
      expect(pending.presetId, 'moon_indigo');
      expect(pending.syncState, UserAvatarSyncState.pendingUpload);
      expect(pending.errorMessage, '云端连接失败，头像已保存在本机');
      expect(pending.busy, isFalse);
      final saved = await cloud.store.get('user-avatar', cloud.partition!);
      expect(saved?['pendingUpload'], isTrue);

      final updatedAt = saved!['updatedAt'] as int;
      await notifier.retrySync();
      expect(endpoint.uploadTimes, [updatedAt]);
      expect(
        container.read(userAvatarProvider).syncState,
        UserAvatarSyncState.pendingUpload,
      );

      endpoint
        ..online = true
        ..setRemotePreset('headphones_sky', updatedAt: updatedAt - 1);
      await notifier.retrySync();

      expect(
        container.read(userAvatarProvider).syncState,
        UserAvatarSyncState.synced,
      );
      expect(endpoint.uploadTimes, [updatedAt, updatedAt]);
      final confirmed = await cloud.store.get('user-avatar', cloud.partition!);
      expect(confirmed?['presetId'], 'moon_indigo');
      expect(confirmed?['updatedAt'], updatedAt);
      expect(confirmed?['pendingUpload'], isFalse);
    });

    test(
      'an older local selection is discarded after refreshing the account',
      () async {
        endpoint.online = false;
        await notifier.selectPreset('moon_indigo');
        final localTime = endpoint.uploadTimes.single!;
        endpoint
          ..online = true
          ..setRemotePreset('headphones_sky', updatedAt: localTime + 1);

        await notifier.retrySync();

        expect(endpoint.uploads, 1);
        final avatar = container.read(userAvatarProvider);
        expect(avatar.presetId, 'headphones_sky');
        expect(avatar.syncState, UserAvatarSyncState.synced);
        final saved = await cloud.store.get('user-avatar', cloud.partition!);
        expect(saved?['updatedAt'], localTime + 1);
        expect(saved?['pendingUpload'], isFalse);
      },
    );

    test(
      'a competing cloud change returned by PUT replaces the local selection',
      () async {
        final remoteTime = DateTime.now().millisecondsSinceEpoch + 60000;
        endpoint.setRemotePreset('headphones_sky', updatedAt: remoteTime);

        await notifier.selectPreset('moon_indigo');

        expect(endpoint.uploadTimes.single, lessThan(remoteTime));
        final avatar = container.read(userAvatarProvider);
        expect(avatar.presetId, 'headphones_sky');
        expect(avatar.syncState, UserAvatarSyncState.synced);
        final saved = await cloud.store.get('user-avatar', cloud.partition!);
        expect(saved?['updatedAt'], remoteTime);
        expect(saved?['pendingUpload'], isFalse);
      },
    );

    test(
      'a pending record without a timestamp still syncs to an empty account',
      () async {
        await cloud.store.put('user-avatar', cloud.partition!, {
          'kind': 'preset',
          'presetId': 'moon_indigo',
          'pendingUpload': true,
        });

        await notifier.retrySync();

        expect(endpoint.uploadTimes, [null]);
        final saved = await cloud.store.get('user-avatar', cloud.partition!);
        expect(saved?['presetId'], 'moon_indigo');
        expect(saved?['pendingUpload'], isFalse);
        expect(saved?['updatedAt'], greaterThan(0));
      },
    );

    test('a stale account reply keeps the latest confirmed avatar', () async {
      await notifier.selectPreset('moon_indigo');
      final updatedAt = endpoint.uploadTimes.single!;
      endpoint.setRemotePreset('headphones_sky', updatedAt: updatedAt - 1);

      await notifier.retrySync();

      expect(container.read(userAvatarProvider).presetId, 'moon_indigo');
      final saved = await cloud.store.get('user-avatar', cloud.partition!);
      expect(saved?['presetId'], 'moon_indigo');
      expect(saved?['updatedAt'], updatedAt);
    });

    test(
      'an external account refresh reconciles the avatar without uploading',
      () async {
        endpoint.setRemotePreset(
          'headphones_sky',
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );
        final reconciled = Completer<void>();
        final subscription = container.listen(userAvatarProvider, (_, avatar) {
          if (avatar.presetId == 'headphones_sky' &&
              avatar.syncState == UserAvatarSyncState.synced &&
              !reconciled.isCompleted) {
            reconciled.complete();
          }
        });
        addTearDown(subscription.close);
        final call = ServiceCall();
        addTearDown(call.finish);

        await cloud.fetchAccount(call);
        await reconciled.future.timeout(const Duration(seconds: 3));

        expect(endpoint.uploads, 0);
      },
    );

    testWidgets(
      'pending sync stays visible with large text in portrait and landscape',
      (tester) async {
        endpoint.online = false;
        await tester.runAsync(() => notifier.selectPreset('moon_indigo'));
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: _pickerApp(
              const NoraDarkTheme().build(),
              textScale: 2,
              disableAnimations: true,
            ),
          ),
        );
        await tester.tap(find.byType(UserAvatarWidget));
        await tester.pumpAndSettle();

        final status = find.text('头像待同步');
        final retry = find.widgetWithText(TextButton, '重试');
        expect(status.hitTestable(), findsOneWidget);
        expect(tester.widget<TextButton>(retry).onPressed, isNotNull);

        tester.view.physicalSize = const Size(812, 375);
        await tester.pumpAndSettle();
        expect(status.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  testWidgets(
    'avatar picker sheet renders and selects built-in presets in light and dark modes',
    (tester) async {
      final cloud = FakeCloud();
      addTearDown(cloud.dispose);
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> verifyTheme(
        ThemeData theme, {
        double textScale = 1.0,
      }) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [cloudRepositoryProvider.overrideWithValue(cloud)],
            child: _pickerApp(theme, textScale: textScale),
          ),
        );
        await tester.pumpAndSettle();

        // Open avatar picker sheet.
        await tester.tap(find.byType(UserAvatarWidget));
        await tester.pumpAndSettle();

        expect(find.text('更换头像'), findsOneWidget);
        expect(find.text('上传头像'), findsOneWidget);
        expect(find.text('随机一个'), findsOneWidget);
        expect(find.text('内置头像'), findsOneWidget);

        // Select a specific built-in preset.
        await tester.tap(
          find.descendant(
            of: find.byType(GridView),
            matching: find.text('晴空耳机'),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(Scaffold).first),
        );
        expect(container.read(userAvatarProvider).presetId, 'headphones_sky');
        expect(container.read(userAvatarProvider).isExplicitPreset, isTrue);

        // Tap randomize button and ensure it switches to another preset.
        await tester.tap(find.text('随机一个'));
        await tester.pumpAndSettle();
        expect(
          container.read(userAvatarProvider).presetId,
          isNot('headphones_sky'),
        );

        // Close sheet before next theme run.
        Navigator.of(tester.element(find.text('更换头像'))).pop();
        await tester.pumpAndSettle();
      }

      await verifyTheme(const NoraLightTheme().build());
      await verifyTheme(const NoraDarkTheme().build(), textScale: 1.3);
    },
  );
}
