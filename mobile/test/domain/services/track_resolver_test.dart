import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/resolved_url_cache.dart';
import 'package:noramusic/domain/services/runtime_budget.dart';
import 'package:noramusic/domain/services/track_resolver.dart';

const _kw = SourceCode.kw;
final _kg = SourceCode('kg');
final _scriptId = SourceScriptId('00000000-0000-4000-8000-000000000001');
const _sha = '0000000000000000000000000000000000000000000000000000000000000001';

final class FakeRuntime implements ActiveSourceRuntime {
  FakeRuntime(this._active);

  ActiveSourceState _active;
  final calls = <({SourceCode platform, String quality})>[];
  ResolvedUrlEnvelope result = ResolvedUrlEnvelope(
    source: _kw,
    action: RuntimeProtocol.actionMusicUrl,
    quality: '320k',
    url: 'https://cdn.example.com/song.mp3',
  );
  SourceException? error;
  ActiveSourceState? activeAfterResolve;

  @override
  ActiveSourceState get active => _active;

  void setActive(ActiveSourceState next) => _active = next;

  @override
  Future<ResolvedUrlEnvelope> resolveMusicUrl({
    required SourceCode platform,
    required String quality,
    required Map<String, Object?> musicInfo,
    RuntimeCall? call,
  }) async {
    calls.add((platform: platform, quality: quality));
    final e = error;
    if (e != null) throw e;
    if (activeAfterResolve case final next?) {
      _active = next;
    }
    return ResolvedUrlEnvelope(
      source: result.source,
      action: result.action,
      quality: result.quality,
      url: result.url,
      runtimeGeneration: result.runtimeGeneration ?? _active.runtimeGeneration,
    );
  }
}

Track _track({
  SourceCode platform = _kw,
  String songId = '123',
  List<AudioQuality> hints = const [AudioQuality.high, AudioQuality.standard],
  bool withPayload = true,
}) {
  final key = SongKey(sourceCode: platform, remoteSongId: songId);
  return Track(
    key: key,
    title: 'Song',
    artists: const [ArtistRef.unknown],
    sourceLabel: platform.value,
    qualityHints: hints,
    providerPayload: withPayload
        ? ProviderPayload(
            key: key,
            fetchedAt: DateTime.utc(2026),
            completeness: PayloadCompleteness.complete,
            musicInfo: <String, dynamic>{
              'source': platform.value,
              'songmid': songId,
              'name': 'Song',
              'singer': 'Artist',
              'meta': <String, dynamic>{'songId': songId},
            },
          )
        : null,
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
}

void main() {
  // handshakeSucceeded 需要 UTC 时间；用一个固定时刻构造 ready 态。
  ActiveSourceState ready(Set<String> qualities, {SourceCode platform = _kw}) =>
      const ActiveSourceState.idle()
          .beginActivation(scriptId: _scriptId, scriptSha256: _sha)
          .handshakeSucceeded(
            capabilities: {
              platform: SourceCapability(
                actions: {'musicUrl'},
                qualities: qualities,
              ),
            },
            at: DateTime.utc(2026),
          );

  group('TrackResolver 解析', () {
    test('启动未完成时先等待恢复，不提前报音源未激活', () async {
      final started = Completer<void>();
      final runtime = FakeRuntime(const ActiveSourceState.idle());
      final resolver = TrackResolver(
        runtime: runtime,
        ensureStarted: () => started.future,
      );
      final pending = resolver.resolve(_track());
      await Future<void>.delayed(Duration.zero);
      expect(runtime.calls, isEmpty);
      runtime.setActive(ready({'320k'}));
      started.complete();
      expect((await pending).url, runtime.result.url);
      expect(runtime.calls, hasLength(1));
    });
    test('成功解析选交集中最高音质并写缓存', () async {
      final runtime = FakeRuntime(ready({'128k', '320k'}));
      final resolver = TrackResolver(runtime: runtime);
      final track = _track();

      final resolved = await resolver.resolve(track);

      expect(resolved.url, 'https://cdn.example.com/song.mp3');
      expect(resolved.quality, '320k');
      expect(resolved.fromCache, isFalse);
      expect(runtime.calls.single.quality, '320k');
      expect(runtime.calls.single.platform, _kw);
      expect(resolver.cache.length, 1);
    });

    test('二次解析命中缓存，不再发起请求', () async {
      final runtime = FakeRuntime(ready({'320k'}));
      final resolver = TrackResolver(runtime: runtime);
      final track = _track(hints: const [AudioQuality.high]);

      await resolver.resolve(track);
      final second = await resolver.resolve(track);

      expect(second.fromCache, isTrue);
      expect(runtime.calls.length, 1);
    });

    test('运行时恢复后 URL 缓存归属最新 generation', () async {
      final runtime = FakeRuntime(ready({'320k'}));
      runtime.activeAfterResolve = runtime.active
          .beginSwitch(scriptId: _scriptId, scriptSha256: _sha)
          .handshakeSucceeded(
            capabilities: {
              _kw: const SourceCapability(
                actions: {'musicUrl'},
                qualities: {'320k'},
              ),
            },
            at: DateTime.utc(2026),
          );
      final resolver = TrackResolver(runtime: runtime);
      final track = _track(hints: const [AudioQuality.high]);

      final resolved = await resolver.resolve(track);

      expect(resolved.runtimeGeneration, 2);
      expect(resolver.cache.get(track.key, '320k')!.runtimeGeneration, 2);
    });

    test('旧代次响应不能按新代次重新标记或写入缓存', () async {
      final first = ready({'320k'});
      final runtime = FakeRuntime(first)
        ..activeAfterResolve = first
            .beginSwitch(scriptId: _scriptId, scriptSha256: _sha)
            .handshakeSucceeded(
              capabilities: first.capabilities,
              at: DateTime.utc(2026),
            )
        ..result = ResolvedUrlEnvelope(
          source: _kw,
          action: RuntimeProtocol.actionMusicUrl,
          quality: '320k',
          url: 'https://cdn.example.com/old.mp3',
          runtimeGeneration: 1,
        );
      final resolver = TrackResolver(runtime: runtime);
      await expectLater(
        resolver.resolve(_track()),
        throwsA(isA<SourceException>()),
      );
      expect(resolver.cache.length, 0);
    });

    test('切换运行时代次后不复用旧音源解析的 URL', () async {
      final first = ready({'320k'});
      final runtime = FakeRuntime(first);
      final resolver = TrackResolver(runtime: runtime);
      final track = _track(hints: const [AudioQuality.high]);
      await resolver.resolve(track);
      runtime.setActive(
        first
            .deactivate()
            .beginActivation(scriptId: _scriptId, scriptSha256: _sha)
            .handshakeSucceeded(
              capabilities: {
                _kw: const SourceCapability(
                  actions: {'musicUrl'},
                  qualities: {'320k'},
                ),
              },
              at: DateTime.utc(2026),
            ),
      );
      expect((await resolver.resolve(track)).fromCache, isFalse);
      expect(runtime.calls, hasLength(2));
    });

    test('preferred 优先于曲目提示', () async {
      final runtime = FakeRuntime(ready({'128k', '320k', 'flac'}));
      final resolver = TrackResolver(runtime: runtime);

      final resolved = await resolver.resolve(
        _track(hints: const [AudioQuality.standard]),
        preferred: AudioQuality.lossless,
      );

      expect(resolved.quality, 'flac');
    });

    test('无提示时退回声明中的最高档', () async {
      final runtime = FakeRuntime(ready({'128k', 'flac'}));
      final resolver = TrackResolver(runtime: runtime);

      final resolved = await resolver.resolve(_track(hints: const []));

      expect(resolved.quality, 'flac');
    });

    test('流畅偏好不会被曲目无损提示升级', () async {
      final resolver = TrackResolver(
        runtime: FakeRuntime(ready({'128k', '320k', 'flac'})),
      );
      final result = await resolver.resolve(
        _track(hints: const [AudioQuality.lossless]),
        preferred: AudioQuality.standard,
      );
      expect(result.quality, '128k');
    });

    test('音质偏好是上限，允许降级但不升级', () {
      final resolver = TrackResolver(runtime: FakeRuntime(ready({'320k'})));
      expect(
        resolver.selectQuality(
          declared: {'320k'},
          hints: const [AudioQuality.high],
          preferred: AudioQuality.lossless,
        ),
        '320k',
      );
      expect(
        resolver.selectQuality(
          declared: {'320k'},
          hints: const [AudioQuality.high],
          preferred: AudioQuality.standard,
        ),
        isNull,
      );
    });

    test('最高音质解析无资源时逐档尝试较低音质', () async {
      final runtime = FakeRuntime(ready({'128k', '320k', 'flac'}))
        ..error = const SourceException(
          AppError(
            code: ErrorCodes.resourceUnavailable,
            message: 'Unavailable',
            kind: AppErrorKind.notFound,
            retryable: true,
          ),
        );
      final resolver = TrackResolver(runtime: runtime);
      await expectLater(
        resolver.resolve(_track(), preferred: AudioQuality.lossless),
        throwsA(isA<SourceException>()),
      );
      expect(runtime.calls.map((call) => call.quality), [
        'flac',
        '320k',
        '128k',
      ]);
    });

    test('缓存超过 TTL 后重新解析', () async {
      final clock = ManualMonotonicClock();
      final runtime = FakeRuntime(ready({'320k'}));
      final resolver = TrackResolver(runtime: runtime, clock: clock);
      final track = _track(hints: const [AudioQuality.high]);

      await resolver.resolve(track);
      clock.advance(const Duration(minutes: 9));
      expect((await resolver.resolve(track)).fromCache, isTrue);

      clock.advance(const Duration(minutes: 2)); // 累计 11 分钟 > 10
      final after = await resolver.resolve(track);
      expect(after.fromCache, isFalse);
      expect(runtime.calls.length, 2);
    });

    test('reResolve 失效缓存并只重解析一次', () async {
      final runtime = FakeRuntime(ready({'320k'}));
      final resolver = TrackResolver(runtime: runtime);
      final track = _track(hints: const [AudioQuality.high]);

      await resolver.resolve(track);
      final fresh = await resolver.reResolve(track);

      expect(fresh.fromCache, isFalse);
      expect(runtime.calls.length, 2);
      expect(resolver.cache.length, 1);
    });
  });

  group('TrackResolver 校验失败', () {
    test('未激活抛 noActiveSource', () async {
      final runtime = FakeRuntime(const ActiveSourceState.idle());
      final resolver = TrackResolver(runtime: runtime);

      await expectLater(
        resolver.resolve(_track()),
        throwsA(
          isA<SourceException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.noActiveSource,
          ),
        ),
      );
      expect(runtime.calls, isEmpty);
    });

    test('平台不支持抛 sourcePlatformUnsupported', () async {
      final runtime = FakeRuntime(ready({'320k'}));
      final resolver = TrackResolver(runtime: runtime);

      await expectLater(
        resolver.resolve(_track(platform: _kg, songId: '9')),
        throwsA(
          isA<SourceException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.sourcePlatformUnsupported,
          ),
        ),
      );
      expect(runtime.calls, isEmpty);
    });

    test('音源所有档位高于上限时抛 sourceQualityUnsupported', () async {
      final runtime = FakeRuntime(ready({'flac'}));
      final resolver = TrackResolver(runtime: runtime);

      await expectLater(
        resolver.resolve(
          _track(hints: const [AudioQuality.standard]),
          preferred: AudioQuality.high,
        ),
        throwsA(
          isA<SourceException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.sourceQualityUnsupported,
          ),
        ),
      );
      expect(runtime.calls, isEmpty);
    });

    test('缺少 providerPayload 抛 metadataIncomplete', () async {
      final runtime = FakeRuntime(ready({'320k'}));
      final resolver = TrackResolver(runtime: runtime);

      await expectLater(
        resolver.resolve(_track(withPayload: false)),
        throwsA(
          isA<SourceException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.metadataIncomplete,
          ),
        ),
      );
    });
  });

  group('ResolvedUrlCache', () {
    test('按曲目+音质命中，invalidate 清除', () {
      final clock = ManualMonotonicClock();
      final cache = ResolvedUrlCache(clock: clock);
      final key = SongKey(sourceCode: _kw, remoteSongId: '1');
      cache.put(
        key,
        ResolvedUrlCacheEntry(
          url: 'https://a',
          quality: '320k',
          platform: _kw,
          resolvedAt: clock.now(),
          runtimeGeneration: 1,
        ),
      );
      expect(cache.get(key, '320k'), isNotNull);
      expect(cache.get(key, '128k'), isNull);

      cache.invalidate(key, quality: '320k');
      expect(cache.get(key, '320k'), isNull);
      expect(cache.length, 0);
    });

    test('非正 TTL 被拒绝', () {
      expect(
        () => ResolvedUrlCache(
          clock: ManualMonotonicClock(),
          maxTtl: Duration.zero,
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
