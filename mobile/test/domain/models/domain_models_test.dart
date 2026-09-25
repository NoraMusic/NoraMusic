import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/dto/provider_payload_dto.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/playback_context.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/shared_track_snapshot.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

void main() {
  final now = DateTime.utc(2026, 9, 25);
  final key = SongKey(sourceCode: SourceCode.kw, remoteSongId: '42');

  Map<String, dynamic> info() => {
    'source': 'kw',
    'songmid': 42,
    'name': 'Track',
    'singer': 'Artist',
    'meta': {
      'songId': 42,
      'qualitys': [
        {'hash': 'safe', 'size': 123},
      ],
    },
  };

  Track track({ProviderPayload? payload}) => Track(
    key: key,
    title: ' Track ',
    artists: const [ArtistRef(name: 'Artist')],
    sourceLabel: 'Kuwo',
    createdAt: now,
    updatedAt: now,
    providerPayload: payload,
  );

  group('SongKey', () {
    test('preserves platform identity and encodes reserved characters', () {
      final special = SongKey(
        sourceCode: SourceCode.kw,
        remoteSongId: 'a:b/c d%中文',
      );
      expect(special.toString(), startsWith('kw:a%3Ab%2Fc%20d%25'));
      expect(SongKey.parse(special.toString()), special);
      expect(
        special,
        isNot(
          SongKey(sourceCode: SourceCode('kg'), remoteSongId: 'a:b/c d%中文'),
        ),
      );
      expect({special: 'one'}[SongKey.parse(special.toString())], 'one');
    });

    test('rejects malformed or unencoded IDs and source codes', () {
      expect(() => SourceCode('KW'), throwsFormatException);
      expect(() => SongKey.parse('kw:a/b'), throwsFormatException);
      expect(() => SongKey.parse('kw:'), throwsFormatException);
      expect(() => SongKey.parse('kw:a%ZZ'), throwsFormatException);
      expect(() => SourceScriptId('script-name'), throwsFormatException);
    });
  });

  group('ProviderPayload', () {
    test('round-trips versioned JSON without losing native numeric IDs', () {
      final payload = ProviderPayload(
        key: key,
        fetchedAt: now,
        completeness: PayloadCompleteness.partial,
        musicInfo: info(),
      );
      final restored = ProviderPayloadDto.fromJson(
        jsonDecode(jsonEncode(ProviderPayloadDto.fromDomain(payload).toJson()))
            as Map<String, dynamic>,
      ).toDomain();
      expect(restored.key, key);
      expect(restored.musicInfo['songmid'], 42);
      expect(restored.musicInfo['meta'], containsPair('songId', 42));
      expect(restored.fetchedAt, now);
      expect(() => restored.musicInfo['source'] = 'kg', throwsUnsupportedError);
      expect(
        () => (restored.musicInfo['meta'] as Map)['songId'] = 1,
        throwsUnsupportedError,
      );
    });

    test(
      'rejects unknown versions, mismatched identity, and sensitive data',
      () {
        final payload = ProviderPayload(
          key: key,
          fetchedAt: now,
          completeness: PayloadCompleteness.complete,
          musicInfo: info(),
        );
        expect(
          () => ProviderPayloadDto.fromJson({
            ...ProviderPayloadDto.fromDomain(payload).toJson(),
            'schemaVersion': 2,
          }).toDomain(),
          throwsFormatException,
        );
        expect(
          () => Track(
            key: SongKey(sourceCode: SourceCode('kg'), remoteSongId: '42'),
            title: 'Other',
            artists: const [ArtistRef(name: 'Artist')],
            sourceLabel: 'Kugou',
            createdAt: now,
            updatedAt: now,
            providerPayload: payload,
          ),
          throwsFormatException,
        );
        for (final forbidden in ['__proto__', 'cookie', 'musicUrl']) {
          final malicious = info();
          (malicious['meta'] as Map<String, dynamic>)['qualitys'] = [
            {forbidden: 'secret'},
          ];
          expect(
            () => ProviderPayload(
              key: key,
              fetchedAt: now,
              completeness: PayloadCompleteness.partial,
              musicInfo: malicious,
            ),
            throwsFormatException,
          );
        }
      },
    );

    test('rejects oversize, deep, and incomplete payloads', () {
      final huge = info()..['name'] = 'x' * 65536;
      expect(
        () => ProviderPayload(
          key: key,
          fetchedAt: now,
          completeness: PayloadCompleteness.partial,
          musicInfo: huge,
        ),
        throwsFormatException,
      );
      final deep = info();
      Object child = 'leaf';
      for (var i = 0; i < 14; i++) {
        child = [child];
      }
      (deep['meta'] as Map<String, dynamic>)['qualitys'] = child;
      expect(
        () => ProviderPayload(
          key: key,
          fetchedAt: now,
          completeness: PayloadCompleteness.partial,
          musicInfo: deep,
        ),
        throwsFormatException,
      );
      expect(
        () => ProviderPayload(
          key: key,
          fetchedAt: now,
          completeness: PayloadCompleteness.partial,
          musicInfo: {'source': 'kw'},
        ),
        throwsFormatException,
      );
      for (final invalid in [true, 42.5, null]) {
        expect(
          () => ProviderPayload(
            key: key,
            fetchedAt: now,
            completeness: PayloadCompleteness.partial,
            musicInfo: info()..['songmid'] = invalid,
          ),
          throwsFormatException,
        );
      }
    });
  });

  group('Sharing and playback', () {
    test('shares only whitelisted metadata, never the provider payload', () {
      final payload = ProviderPayload(
        key: key,
        fetchedAt: now,
        completeness: PayloadCompleteness.partial,
        musicInfo: info(),
      );
      final snapshot = SharedTrackSnapshot.fromTrack(track(payload: payload));
      final json =
          jsonDecode(jsonEncode(snapshot.toJson())) as Map<String, dynamic>;
      expect(json.keys, containsAll(['schemaVersion', 'key', 'title']));
      expect(json, isNot(contains('providerPayload')));
      expect(json, isNot(contains('musicInfo')));
      expect(SharedTrackSnapshot.fromJson(json).key, key);
      expect(
        () => SharedTrackSnapshot.fromJson({...json, 'headers': 'private'}),
        throwsFormatException,
      );
      expect(
        () => SharedTrackSnapshot(
          key: key,
          title: 'Song',
          artistNames: ['Artist'],
          coverUrl: Uri.parse('https://host/image?token=private'),
        ),
        throwsFormatException,
      );
    });

    test('validates context membership, index, and partial queue reason', () {
      QueueEntry entry(String id, {String context = 'search-1'}) => QueueEntry(
        queueEntryId: id,
        trackKey: key,
        titleSnapshot: 'Song',
        artistSnapshot: 'Artist',
        sourceContextId: context,
        insertedAt: now,
      );
      final a = entry('item-1');
      final b = entry('item-2');
      final context = PlaybackContext(
        contextId: 'search-1',
        origin: PlaybackOrigin.search,
        entries: [a, b],
        currentIndex: 1,
        mode: PlaybackMode.sequence,
        createdAt: now,
        isComplete: false,
        incompleteReason: IncompleteReason.limitReached,
      );
      expect(context.entries[context.currentIndex], same(b));
      expect(() => context.entries.add(a), throwsUnsupportedError);
      PlaybackContext create(
        List<QueueEntry> items,
        int index, {
        bool complete = true,
        IncompleteReason? reason,
      }) => PlaybackContext(
        contextId: 'search-1',
        origin: PlaybackOrigin.search,
        entries: items,
        currentIndex: index,
        mode: PlaybackMode.sequence,
        createdAt: now,
        isComplete: complete,
        incompleteReason: reason,
      );
      expect(() => create([a], 1), throwsFormatException);
      expect(
        () => create([a, entry('other', context: 'search-2')], 0),
        throwsFormatException,
      );
      expect(() => create([a, a], 0), throwsFormatException);
      expect(() => create([a], 0, complete: false), throwsFormatException);
      expect(
        () => create([a], 0, reason: IncompleteReason.limitReached),
        throwsFormatException,
      );
    });
  });

  group('Search and errors', () {
    test('normalizes query and validates request page bounds', () {
      final request = SearchRequest(query: '  jazz  ', source: SourceCode.kw);
      expect(request.query, 'jazz');
      expect(request.page, 1);
      expect(
        () => SearchRequest(query: ' \t ', source: SourceCode.kw),
        throwsFormatException,
      );
      expect(
        () =>
            SearchRequest(query: 'jazz', source: SourceCode.kw, pageSize: 101),
        throwsFormatException,
      );
      expect(() => PageRequest(page: 0), throwsFormatException);
      expect(() => PageRequest(pageSize: 101), throwsFormatException);
    });

    test('keeps catalog and source error categories distinct', () {
      final errors = [
        AppError(
          code: ErrorCodes.catalogUnsupported,
          message: 'Not implemented',
          kind: AppErrorKind.unsupported,
          retryable: false,
        ),
        AppError(
          code: ErrorCodes.catalogUnavailable,
          message: 'Temporary failure',
          kind: AppErrorKind.network,
          retryable: true,
        ),
        AppError(
          code: ErrorCodes.sourcePlatformUnsupported,
          message: 'Other platform',
          kind: AppErrorKind.unsupported,
          retryable: false,
        ),
        AppError(
          code: ErrorCodes.metadataIncomplete,
          message: 'Fetch by key',
          kind: AppErrorKind.validation,
          retryable: true,
        ),
      ];
      expect(errors.map((error) => error.code).toSet(), hasLength(4));
      expect(
        const CatalogCapabilities(sourceCode: SourceCode.kw).searchTypes,
        isEmpty,
      );
      expect(
        const SourceCapability(actions: {'musicUrl'}).actions,
        contains('musicUrl'),
      );
    });

    test('cancellation and deadline remain independent of the adapter', () {
      final cancellation = CancellationSignal();
      final scope = RequestScope(
        requestId: 'search-1',
        generation: 1,
        deadline: now.add(const Duration(seconds: 5)),
        cancellation: cancellation,
      );
      expect(scope.remaining(now), const Duration(seconds: 5));
      cancellation.cancel();
      cancellation.cancel();
      expect(scope.isCancelled, isTrue);
      expect(
        scope.remaining(now.add(const Duration(seconds: 6))),
        Duration.zero,
      );
    });
  });
}
