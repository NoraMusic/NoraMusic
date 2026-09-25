import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/together/application/room_demo.dart';

void main() {
  late ProviderContainer container;
  late RoomDemoNotifier notifier;

  setUp(() {
    container = ProviderContainer();
    notifier = container.read(roomDemoProvider.notifier);
  });

  tearDown(() => container.dispose());

  test('creation and joining use the same stable room identity', () {
    final code = notifier.nextCode();
    final id = notifier.create(
      name: '  我的房间  ',
      code: code,
      isDuo: true,
      needApproval: true,
      allowInvite: false,
    );
    expect(id, isNotNull);
    expect(container.read(roomDemoProvider).room(id!)!.name, '我的房间');
    expect(container.read(roomDemoProvider).room(id)!.needApproval, false);
    expect(container.read(roomDemoProvider).recentIds.first, id);

    notifier.leave(id);
    expect(container.read(roomDemoProvider).current, isNull);
    expect(notifier.join(code), id);
    expect(container.read(roomDemoProvider).currentId, id);
    expect(notifier.join('000000'), isNull);
    expect(container.read(roomDemoProvider).currentId, id);
  });

  test('creation rejects empty name and duplicate code without mutation', () {
    final code = notifier.nextCode();
    final initialCount = container.read(roomDemoProvider).rooms.length;
    expect(
      notifier.create(
        name: '  ',
        code: code,
        isDuo: false,
        needApproval: true,
        allowInvite: true,
      ),
      isNull,
    );
    expect(container.read(roomDemoProvider).rooms.length, initialCount);
    final id = notifier.create(
      name: '多人房',
      code: code,
      isDuo: false,
      needApproval: true,
      allowInvite: true,
    );
    expect(id, isNotNull);
    expect(
      notifier.create(
        name: '重复',
        code: code,
        isDuo: false,
        needApproval: false,
        allowInvite: false,
      ),
      isNull,
    );
    expect(container.read(roomDemoProvider).rooms.length, initialCount + 1);
  });

  test('owner settings, queue and chat remain with their room', () {
    final id = notifier.create(
      name: '周末歌房',
      code: notifier.nextCode(),
      isDuo: false,
      needApproval: true,
      allowInvite: true,
    )!;
    expect(notifier.updateSettings(id, '新名字', false, false), isTrue);
    expect(notifier.requestTrack(id, demoTracks.first), isTrue);
    expect(notifier.requestTrack(id, demoTracks.last), isTrue);
    expect(notifier.togglePlayback(id), isTrue);
    expect(notifier.skip(id, 1), isTrue);
    expect(notifier.sendMessage(id, '你好'), isTrue);
    final room = container.read(roomDemoProvider).room(id)!;
    expect(room.name, '新名字');
    expect(room.needApproval, false);
    expect(room.allowInvite, false);
    expect(room.queue.first.track, demoTracks.last);
    expect(room.playing, isTrue);
    expect(room.messages.last.text, '你好');
    notifier.leave(id);
    expect(container.read(roomDemoProvider).room(id)!.queue.length, 2);
    notifier.enter(id);
    expect(container.read(roomDemoProvider).room(id)!.messages.last.text, '你好');
  });

  test('member cannot change settings or playback, request needs review', () {
    final state = container.read(roomDemoProvider);
    const id = 'demo-room-1';
    final original = state.room(id)!;
    expect(notifier.updateSettings(id, '越权改名', false, false), isFalse);
    expect(notifier.togglePlayback(id), isFalse);
    expect(notifier.skip(id, 1), isFalse);
    expect(notifier.requestTrack(id, demoTracks.last), isTrue);
    final updated = container.read(roomDemoProvider).room(id)!;
    expect(updated.name, original.name);
    expect(updated.queue.length, original.queue.length);
    expect(updated.requests.single.track, demoTracks.last);
    expect(
      notifier.reviewRequest(id, updated.requests.single.id, approve: true),
      isFalse,
    );
  });

  test('recent deletion does not dissolve; owner dissolution removes room', () {
    final id = notifier.create(
      name: '短暂的房间',
      code: notifier.nextCode(),
      isDuo: true,
      needApproval: false,
      allowInvite: true,
    )!;
    notifier.removeRecent(id);
    expect(container.read(roomDemoProvider).recentIds, isNot(contains(id)));
    expect(container.read(roomDemoProvider).room(id), isNotNull);
    notifier.enter(id);
    notifier.leave(id, dissolve: true);
    expect(container.read(roomDemoProvider).room(id), isNull);
    expect(container.read(roomDemoProvider).currentId, isNull);
  });
}
