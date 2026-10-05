import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/library/application/download_metadata.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';

import '../support/catalog_test_doubles.dart';
import '../support/download_test_service.dart';
import '../support/source_switch_test_support.dart';

Future<void> waitFor(bool Function() ready) async {
  for (var i = 0; i < 100 && !ready(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ready(), isTrue);
}

void main() {
  test('restoring the download list drops stale local-song tasks', () async {
    final persistence = LibraryPersistence();
    persistence.save(
      LibraryDocument(
        downloads: [
          StoredDownload(
            id: 'stale-local',
            track: fakeTrack(source: SourceCode.local),
            status: 'failed',
            message: '旧本地歌曲',
          ),
        ],
      ),
    );
    await persistence.flush();
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    try {
      final controller = container.read(libraryProvider.notifier);
      expect(controller.downloads, isEmpty);
      await persistence.flush();
      expect(persistence.load().downloads, isEmpty);
    } finally {
      container.dispose();
      persistence.dispose();
    }
  });

  test(
    'download retains original identity and persists the actual tag source',
    () async {
      final original = matchingTrack('qs');
      final resource = matchingTrack('kg');
      final persistence = LibraryPersistence();
      final metadata = FakeMetadataService();
      final container = ProviderContainer(
        overrides: [
          libraryPersistenceProvider.overrideWithValue(persistence),
          trackDownloadServiceProvider.overrideWithValue(
            FakeDownloadService()..resourceTrack = resource,
          ),
          downloadMetadataServiceProvider.overrideWithValue(metadata),
        ],
      );
      try {
        final library = container.read(libraryProvider.notifier);
        library.createDownloadTask(original);
        await waitFor(
          () => library.downloads.single.metadataStatus == 'complete',
        );
        expect(library.downloads.single.track.key, original.key);
        expect(metadata.lastTrack!.key, resource.key);
        await persistence.flush();
        final restored = persistence.load().downloads.single;
        expect(restored.track.key, original.key);
        expect(restored.resourceTrack!.key, resource.key);
        expect(restored.resolvedQuality, '320k');
      } finally {
        container.dispose();
        persistence.dispose();
      }
    },
  );

  test(
    'download failure is visible and retry reaches completed state',
    () async {
      final service = FakeDownloadService()
        ..respond = (_, _, _) async => throw TimeoutException('fixture');
      final metadata = FakeMetadataService();
      final container = ProviderContainer(
        overrides: [
          trackDownloadServiceProvider.overrideWithValue(service),
          downloadMetadataServiceProvider.overrideWithValue(metadata),
        ],
      );
      final controller = container.read(libraryProvider.notifier);
      controller.createDownloadTask(fakeTrack());
      await waitFor(
        () => controller.downloads.single.status == DownloadTaskStatus.failed,
      );
      expect(controller.downloads.single.message, '音源解析超时，请重试');
      service.respond = (_, _, progress) async {
        progress(50, 100);
        return 'completed.mp3';
      };
      controller.retryDownload(controller.downloads.single.id);
      await waitFor(
        () =>
            controller.downloads.single.status ==
                DownloadTaskStatus.completed &&
            controller.downloads.single.metadataStatus == 'complete',
      );
      expect(service.calls, 2);
      expect(controller.downloads.single.path, 'completed.mp3');
      expect(controller.createDownloadTask(fakeTrack()), isFalse);
      container.dispose();
    },
  );

  test(
    'cancel discards late progress and completion, retry is idempotent',
    () async {
      final pending = Completer<String>();
      late ServiceCall firstCall;
      late void Function(int, int) progress;
      final service = FakeDownloadService()
        ..respond = (_, call, callback) {
          firstCall = call;
          progress = callback;
          return pending.future;
        };
      final container = ProviderContainer(
        overrides: [
          trackDownloadServiceProvider.overrideWithValue(service),
          downloadMetadataServiceProvider.overrideWithValue(
            FakeMetadataService(),
          ),
        ],
      );
      final controller = container.read(libraryProvider.notifier);
      controller.createDownloadTask(fakeTrack());
      expect(controller.createDownloadTask(fakeTrack()), isFalse);
      await waitFor(() => service.calls == 1);
      controller.cancelDownload(controller.downloads.single.id);
      expect(firstCall.cancelled, isTrue);
      expect(controller.downloads.single.status, DownloadTaskStatus.cancelled);
      progress(100, 100);
      pending.complete('late.mp3');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(controller.downloads.single.status, DownloadTaskStatus.cancelled);
      service.respond = (_, _, _) async => 'retried.mp3';
      controller.retryDownload(controller.downloads.single.id);
      await waitFor(
        () =>
            controller.downloads.single.status == DownloadTaskStatus.completed,
      );
      expect(controller.downloads.single.path, 'retried.mp3');
      expect(service.calls, 2);
      container.dispose();
    },
  );

  test('metadata retry never starts a second audio download', () async {
    final service = FakeDownloadService();
    final metadata = FakeMetadataService()
      ..outcome = const MetadataOutcome(pendingReason: '逐字歌词');
    final container = ProviderContainer(
      overrides: [
        trackDownloadServiceProvider.overrideWithValue(service),
        downloadMetadataServiceProvider.overrideWithValue(metadata),
      ],
    );
    final controller = container.read(libraryProvider.notifier);
    controller.createDownloadTask(fakeTrack());
    await waitFor(
      () =>
          controller.downloads.single.metadataStatus == 'pending' &&
          controller.downloads.single.status == DownloadTaskStatus.completed,
    );
    metadata.outcome = const MetadataOutcome();
    controller.retryMetadata(controller.downloads.single.id);
    await waitFor(
      () => controller.downloads.single.metadataStatus == 'complete',
    );
    expect(service.calls, 1);
    expect(metadata.calls, 2);
    container.dispose();
  });

  test('task creation and restart retry retain the original rules', () async {
    final persistence = LibraryPersistence();
    final failed = FakeDownloadService()
      ..respond = (_, _, _) async => throw TimeoutException('fixture');
    final first = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        trackDownloadServiceProvider.overrideWithValue(failed),
        downloadMetadataServiceProvider.overrideWithValue(
          FakeMetadataService(),
        ),
      ],
    );
    final original = const DownloadRules(
      namePattern: '%u - %t',
      cover: false,
      lyrics: false,
    );
    first.read(downloadRulesProvider.notifier).update(original);
    final controller = first.read(libraryProvider.notifier);
    controller.createDownloadTask(fakeTrack());
    await waitFor(
      () => controller.downloads.single.status == DownloadTaskStatus.failed,
    );
    final createdAt = controller.downloads.single.createdAt;
    first
        .read(downloadRulesProvider.notifier)
        .update(const DownloadRules(namePattern: '%a - %s'));
    await persistence.flush();
    first.dispose();

    final retried = FakeDownloadService();
    final next = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        trackDownloadServiceProvider.overrideWithValue(retried),
        downloadMetadataServiceProvider.overrideWithValue(
          FakeMetadataService(),
        ),
      ],
    );
    final restored = next.read(libraryProvider.notifier);
    expect(restored.downloads.single.rules.toJson(), original.toJson());
    restored.retryDownload(restored.downloads.single.id);
    await waitFor(
      () => restored.downloads.single.status == DownloadTaskStatus.completed,
    );
    expect(retried.lastRules!.toJson(), original.toJson());
    expect(retried.lastCreatedAt, createdAt);
    next.dispose();
    persistence.dispose();
  });
}
