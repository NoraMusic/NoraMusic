import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/sync_service.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/features/cloud/presentation/cloud_pages.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/together_notification_service.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

import '../player/playback_test_support.dart';

final class _TestSync extends SyncNotifier {
  @override
  SyncSettings build() => const SyncSettings(
    enabled: true,
    status: SyncStatus.synced,
    pendingOperations: 0,
    pendingEvents: 0,
    lastSyncedAt: null,
  );

  @override
  Future<void> synchronize() async {}
}

final class _NicknameCloud extends FakeCloud {
  String? lastSubmittedNickname;
  bool online = true;
  final uploadTimes = <int>[];
  Map<String, dynamic>? remoteAccount;

  @override
  Future<dynamic> request(
    String method,
    List<String> path,
    ServiceCall call, {
    dynamic body,
    bool authenticated = true,
    Uri? target,
    Uri? rawTarget,
    Map<String, String>? query,
    Map<String, String>? headers,
    String apiVersion = 'v1',
    FutureOr<void> Function(List<int> chunk)? onChunk,
    void Function(int received, int total)? onReceiveProgress,
    ResponseType? responseType,
    String? expectedPartition,
    int maxBytes = 2 * 1024 * 1024,
    Duration? receiveTimeout,
    bool followRedirects = false,
  }) async {
    call.check();
    if (method == 'GET' && path.length == 1 && path.single == 'account') {
      if (!online) throw const ServiceFailure('NETWORK_UNAVAILABLE');
      return remoteAccount ?? account;
    }
    if (method == 'PUT' &&
        path.length == 2 &&
        path[0] == 'account' &&
        path[1] == 'nickname') {
      final map = Map<String, dynamic>.from(body as Map);
      final nickname = map['nickname'] as String;
      final updatedAt = int.parse(headers!['X-Nora-Nickname-Updated-At']!);
      lastSubmittedNickname = nickname;
      uploadTimes.add(updatedAt);
      if (!online) throw const ServiceFailure('NETWORK_UNAVAILABLE');
      final current = remoteAccount ?? account!;
      if (updatedAt > (current['nicknameUpdatedAt'] as int? ?? 0)) {
        remoteAccount = {
          ...current,
          'nickname': nickname,
          'nicknameUpdatedAt': updatedAt,
        };
      }
      return {'account': remoteAccount ?? current};
    }
    throw const ServiceFailure('NOT_STUBBED');
  }
}

void main() {
  test(
    'CloudRepository validates and resolves nickname with email fallback',
    () {
      expect(CloudRepository.validateNicknameInput('   '), '请输入昵称');
      expect(CloudRepository.validateNicknameInput('a\nb'), '昵称不能包含换行或控制字符');
      expect(
        CloudRepository.validateNicknameInput('一二三四五六七八九十一二三四五六七八九十一二三四五'),
        '昵称最多 24 个字符',
      );
      expect(CloudRepository.validateNicknameInput('  小雅  '), isNull);

      expect(
        CloudRepository.resolveAccountDisplayName({
          'email': 'alice@example.com',
          'nickname': '  小雅  ',
        }),
        '小雅',
      );
      expect(
        CloudRepository.resolveAccountDisplayName({
          'email': 'alice@example.com',
          'nickname': '',
        }),
        'alice',
      );
      expect(
        CloudRepository.resolveAccountDisplayName(null, fallback: 'Nora User'),
        'Nora User',
      );
    },
  );

  group('nickname modification time', () {
    late _NicknameCloud cloud;
    late ServiceCall call;

    setUp(() async {
      cloud = _NicknameCloud();
      addTearDown(cloud.dispose);
      await cloud.login();
      cloud.base = serviceBase(cloud.base.toString());
      cloud.account = {...cloud.account!, 'email': 'alice@example.com'};
      call = ServiceCall();
      addTearDown(call.finish);
    });

    test(
      'offline retry uploads the original edit time when it is newer',
      () async {
        cloud.online = false;
        await expectLater(
          cloud.updateNickname('  听歌小能手  ', call),
          throwsA(isA<ServiceFailure>()),
        );
        final updatedAt = cloud.uploadTimes.single;
        expect(cloud.displayName, '听歌小能手');
        final pending = await cloud.store.get(
          'account-nickname',
          cloud.partition!,
        );
        expect(pending, {'nickname': '听歌小能手', 'updatedAt': updatedAt});

        cloud
          ..online = true
          ..remoteAccount = {
            ...cloud.account!,
            'nickname': '较早修改',
            'nicknameUpdatedAt': updatedAt - 1,
          };
        final confirmed = await cloud.updateNickname('听歌小能手', call);

        expect(cloud.uploadTimes, [updatedAt, updatedAt]);
        expect(confirmed['nicknameUpdatedAt'], updatedAt);
        expect(cloud.displayName, '听歌小能手');
        expect(
          await cloud.store.get('account-nickname', cloud.partition!),
          isNull,
        );
      },
    );

    test(
      'a newer cloud nickname clears the older pending edit without uploading',
      () async {
        cloud.online = false;
        await expectLater(
          cloud.updateNickname('旧设备', call),
          throwsA(isA<ServiceFailure>()),
        );
        final updatedAt = cloud.uploadTimes.single;
        cloud
          ..online = true
          ..remoteAccount = {
            ...cloud.account!,
            'nickname': '较晚修改',
            'nicknameUpdatedAt': updatedAt + 1,
          };

        final result = await cloud.updateNickname('旧设备', call);

        expect(cloud.uploadTimes, [updatedAt]);
        expect(result['nickname'], '较晚修改');
        expect(cloud.displayName, '较晚修改');
        expect(
          await cloud.store.get('account-nickname', cloud.partition!),
          isNull,
        );
      },
    );

    test('a PUT response can resolve a competing edit and a stale GET cannot undo it', () async {
      final winningAt = DateTime.now().millisecondsSinceEpoch + 60000;
      cloud.remoteAccount = {
        ...cloud.account!,
        'nickname': '云端昵称',
        'nicknameUpdatedAt': winningAt,
      };

      final result = await cloud.updateNickname('本机昵称', call);
      expect(cloud.uploadTimes.single, lessThan(winningAt));
      expect(result['nickname'], '云端昵称');
      expect(cloud.pendingNickname, isNull);

      cloud.remoteAccount = {
        ...cloud.account!,
        'nickname': '较早的账号回执',
        'nicknameUpdatedAt': winningAt - 1,
      };
      await cloud.fetchAccount(call);

      expect(cloud.displayName, '云端昵称');
      expect(cloud.account?['nicknameUpdatedAt'], winningAt);
    });

    test(
      'restoring an account retries its persisted edit with the same time',
      () async {
        cloud.online = false;
        await expectLater(
          cloud.updateNickname('离线昵称', call),
          throwsA(isA<ServiceFailure>()),
        );
        final updatedAt = cloud.uploadTimes.single;
        final originalPartition = cloud.partition;
        final server = cloud.base.toString();
        await cloud.secrets.write(
          'session:${cloud.serverId}',
          jsonEncode({'account': cloud.account, 'session': cloud.session}),
        );
        cloud.online = true;
        final synced = Completer<void>();
        void onChange() {
          if (cloud.account?['nicknameUpdatedAt'] == updatedAt &&
              !synced.isCompleted) {
            synced.complete();
          }
        }

        cloud.addListener(onChange);
        addTearDown(() => cloud.removeListener(onChange));

        await cloud.configure(server);
        expect(cloud.partition, originalPartition);
        await synced.future.timeout(const Duration(seconds: 3));
        await cloud.updateNickname('离线昵称', call);

        expect(cloud.uploadTimes, [updatedAt, updatedAt]);
        expect(cloud.displayName, '离线昵称');
      },
    );
  });

  testWidgets(
    'Account page edits nickname via sheet and updates identity card',
    (tester) async {
      final cloud = _NicknameCloud();
      addTearDown(cloud.dispose);
      await cloud.login();
      cloud.account = {
        'id': 'u1',
        'email': 'alice@example.com',
        'role': 'user',
        'nickname': '',
      };

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cloudRepositoryProvider.overrideWithValue(cloud),
            syncNotifierProvider.overrideWith(_TestSync.new),
          ],
          child: MaterialApp(
            theme: ThemeData(
              brightness: noraLightTokens.brightness,
              extensions: [noraLightTokens],
            ),
            darkTheme: const NoraDarkTheme().build(),
            home: const CloudPage(section: CloudSection.account),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('alice'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('account-edit-nickname')));
      await tester.pumpAndSettle();

      expect(find.text('修改昵称'), findsOneWidget);

      // 清空输入触发校验错误
      await tester.enterText(
        find.byKey(const ValueKey('nickname-input')),
        '   ',
      );
      await tester.tap(find.byKey(const ValueKey('nickname-save-button')));
      await tester.pump();
      expect(find.text('请输入昵称'), findsOneWidget);

      // 输入新昵称并保存
      await tester.enterText(
        find.byKey(const ValueKey('nickname-input')),
        '听歌小能手',
      );
      await tester.tap(find.byKey(const ValueKey('nickname-save-button')));
      await tester.pumpAndSettle();

      expect(cloud.lastSubmittedNickname, '听歌小能手');
      expect(find.text('听歌小能手'), findsOneWidget);

      cloud.online = false;
      await tester.tap(find.byKey(const ValueKey('account-edit-nickname')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('nickname-input')),
        '离线昵称',
      );
      await tester.tap(find.byKey(const ValueKey('nickname-save-button')));
      await tester.pumpAndSettle();
      final pending = find.text('昵称已保存本机，联网后可重试');
      expect(pending, findsOneWidget);

      final dispatcher = tester.platformDispatcher;
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      dispatcher.textScaleFactorTestValue = 2;
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      addTearDown(dispatcher.clearTextScaleFactorTestValue);
      await tester.binding.setSurfaceSize(const Size(844, 390));
      await tester.pumpAndSettle();
      await tester.ensureVisible(pending);
      expect(pending.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);

      cloud
        ..online = true
        ..remoteAccount = {
          ...cloud.account!,
          'nickname': '另一台设备',
          'nicknameUpdatedAt': cloud.uploadTimes.last + 1,
        };
      final retry = find.byKey(const ValueKey('nickname-save-button'));
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('nickname-input')), findsNothing);
      expect(find.text('另一台设备'), findsOneWidget);
      expect(cloud.uploadTimes, hasLength(2));
    },
  );

  test(
    'Together protocol and notifications prefer nicknames with fallback',
    () {
      final snapshot = RoomSnapshot.fromJson({
        'room': {
          'roomId': 'r1',
          'name': '深夜歌房',
          'type': 'group',
          'ownerId': 'u_owner',
          'ownerNickname': '房主小雅',
          'version': 3,
        },
        'members': [
          {'userId': 'u_owner', 'role': 'owner', 'nickname': '房主小雅'},
          {'userId': 'u_guest', 'role': 'member', 'nickname': '阿杰'},
        ],
        'queue': [
          {
            'roomItemId': 'item_1',
            'position': 0,
            'requestedBy': 'u_guest',
            'requestedByNickname': '阿杰',
            'track': {
              'schemaVersion': 1,
              'key': 'wy:1001',
              'title': '夜曲',
              'artistNames': ['周杰伦'],
            },
          },
        ],
        'messages': [
          {
            'messageId': 'm1',
            'senderId': 'u_guest',
            'senderNickname': '阿杰',
            'text': '这首好听',
          },
        ],
        'requests': const [],
      });

      expect(snapshot.ownerNickname, '房主小雅');
      expect(snapshot.members.last.nickname, '阿杰');
      expect(snapshot.queue.single.requestedByNickname, '阿杰');
      expect(snapshot.messages.single.senderNickname, '阿杰');

      final nicknames = {
        for (final m in snapshot.members)
          if (m.nickname != null) m.userId: m.nickname!,
      };
      expect(
        RoomHubNotifier.displayName('u_guest', 'u_owner', nicknames: nicknames),
        '阿杰',
      );
      expect(
        RoomHubNotifier.displayName('u_owner', 'u_owner', nicknames: const {}),
        '我',
      );

      final notification = notificationForRoomEvent(
        event: const RoomEnvelope(
          type: 'room.chat.send',
          operationId: 'op1',
          roomId: 'r1',
          version: 4,
          payload: {
            'messageId': 'm2',
            'senderId': 'u_guest',
            'senderNickname': '阿杰',
            'text': '大家好',
          },
        ),
        roomName: '深夜歌房',
        currentUserId: 'u_owner',
        currentRole: 'owner',
        enabled: true,
        memberNicknames: nicknames,
      );
      expect(notification?.body, '阿杰：大家好');
    },
  );
}
